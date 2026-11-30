-- AI Editing Pro Max : core schema (Supabase / PostgreSQL)
create extension if not exists "pgcrypto";

-- ---------- Users ----------
create table profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default 'Creator',
  avatar_url text,
  trial_exports_remaining int not null default 2 check (trial_exports_remaining >= 0),
  reward_credits int not null default 0 check (reward_credits >= 0),
  created_at timestamptz not null default now()
);

create function handle_new_user() returns trigger language plpgsql security definer as $$
begin
  insert into profiles (id, display_name)
  values (new.id, coalesce(new.raw_user_meta_data->>'name', 'Creator'));
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function handle_new_user();

-- ---------- Subscriptions (written only by RevenueCat webhook) ----------
create table subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references profiles(id) on delete cascade,
  plan text not null check (plan in ('vip_monthly','vip_yearly')),
  store text not null check (store in ('app_store','play_store')),
  status text not null check (status in ('active','grace','expired','cancelled')),
  current_period_end timestamptz not null,
  store_transaction_id text unique,
  updated_at timestamptz not null default now()
);
create index on subscriptions (user_id, status, current_period_end);

create view active_vip as
  select distinct user_id from subscriptions
  where status in ('active','grace') and current_period_end > now();

-- ---------- Projects ----------
create table projects (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references profiles(id) on delete cascade,
  title text not null default 'Untitled',
  timeline jsonb not null default '{}',   -- tracks, clips, keyframes, effects
  cover_url text,
  source_template_id uuid,
  duration_ms int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index on projects (owner_id, updated_at desc);

-- ---------- Templates ----------
create table templates (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references profiles(id) on delete cascade,
  title text not null,
  description text,
  timeline jsonb not null,                 -- same schema as projects.timeline, media slots instead of files
  slot_count int not null,
  duration_ms int not null,
  preview_url text not null,
  thumb_url text not null,
  tags text[] not null default '{}',
  status text not null default 'pending' check (status in ('pending','published','rejected','removed')),
  use_count int not null default 0,
  like_count int not null default 0,
  published_at timestamptz,
  search_vector tsvector generated always as (
    to_tsvector('english', coalesce(title,'') || ' ' || coalesce(description,'') || ' ' || array_to_string(tags,' '))
  ) stored
);
create index on templates using gin (search_vector);
create index on templates using gin (tags);
create index on templates (status, published_at desc);

create table template_reports (
  id uuid primary key default gen_random_uuid(),
  template_id uuid not null references templates(id) on delete cascade,
  reporter_id uuid not null references profiles(id) on delete cascade,
  reason text not null,
  created_at timestamptz not null default now(),
  unique (template_id, reporter_id)
);

create view template_feed_view as
  select t.id, t.title, p.display_name as author_name, t.preview_url, t.thumb_url,
         t.slot_count, t.duration_ms, t.use_count, t.tags, t.search_vector, t.published_at,
         (t.use_count * 1.0 + t.like_count * 2.0)
           / power(extract(epoch from (now() - t.published_at)) / 3600 + 2, 1.3) as trending_score
  from templates t join profiles p on p.id = t.author_id
  where t.status = 'published';

-- ---------- Exports / AI generations (the quota ledger) ----------
create table exports (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references profiles(id) on delete cascade,
  project_id uuid references projects(id) on delete set null,
  kind text not null default 'export' check (kind in ('export','ai_generation')),
  source text not null check (source in ('vip','trial','reward')),
  watermarked boolean not null,
  status text not null default 'pending' check (status in ('pending','done','refunded')),
  output_path text,
  created_at timestamptz not null default now()
);
create index on exports (user_id, created_at desc);

-- ---------- Rewarded ads (idempotent credit grants) ----------
create table ad_rewards (
  transaction_id text primary key,         -- AdMob SSV transaction_id
  user_id uuid not null references profiles(id) on delete cascade,
  reward_type text not null default 'export_credit',
  created_at timestamptz not null default now()
);

-- ---------- Row Level Security ----------
alter table profiles enable row level security;
alter table subscriptions enable row level security;
alter table projects enable row level security;
alter table templates enable row level security;
alter table exports enable row level security;
alter table ad_rewards enable row level security;
alter table template_reports enable row level security;

create policy "own profile read" on profiles for select using (id = auth.uid());
-- NOTE: no update policy on quota columns. Only the functions below change them.
create policy "own subs read" on subscriptions for select using (user_id = auth.uid());
create policy "own projects" on projects for all using (owner_id = auth.uid()) with check (owner_id = auth.uid());
create policy "published templates readable" on templates for select using (status = 'published' or author_id = auth.uid());
create policy "authors insert templates" on templates for insert with check (author_id = auth.uid() and status = 'pending');
create policy "authors edit own templates" on templates for update using (author_id = auth.uid()) with check (author_id = auth.uid() and status in ('pending','removed'));
create policy "own exports read" on exports for select using (user_id = auth.uid());
create policy "report once" on template_reports for insert with check (reporter_id = auth.uid());

-- ---------- Quota functions ----------
create function get_quota_state() returns jsonb language sql security definer stable as $$
  select jsonb_build_object(
    'is_vip', exists (select 1 from active_vip v where v.user_id = auth.uid()),
    'trial_remaining', p.trial_exports_remaining,
    'reward_credits', p.reward_credits)
  from profiles p where p.id = auth.uid();
$$;

-- Priority: VIP (no watermark) > free trial (watermark) > reward credit (watermark).
create function consume_export(p_project_id uuid, p_kind text default 'export')
returns jsonb language plpgsql security definer as $$
declare
  uid uuid := auth.uid();
  prof profiles%rowtype;
  vip boolean;
  src text;
  wm boolean := true;
  eid uuid;
begin
  select * into prof from profiles where id = uid for update;   -- serialises concurrent taps
  select exists (select 1 from active_vip where user_id = uid) into vip;

  if vip then src := 'vip'; wm := false;
  elsif prof.trial_exports_remaining > 0 then
    src := 'trial';
    update profiles set trial_exports_remaining = trial_exports_remaining - 1 where id = uid;
  elsif prof.reward_credits > 0 then
    src := 'reward';
    update profiles set reward_credits = reward_credits - 1 where id = uid;
  else
    return jsonb_build_object('allowed', false, 'watermark', true, 'reason', 'denied',
      'trial_remaining', 0, 'reward_credits', 0, 'export_id', null);
  end if;

  insert into exports (user_id, project_id, kind, source, watermarked)
  values (uid, p_project_id, p_kind, src, wm) returning id into eid;

  select * into prof from profiles where id = uid;
  return jsonb_build_object('allowed', true, 'watermark', wm,
    'reason', case src when 'vip' then 'vip' when 'trial' then 'trial' else 'rewarded' end,
    'trial_remaining', prof.trial_exports_remaining, 'reward_credits', prof.reward_credits,
    'export_id', eid);
end $$;

create function refund_export(p_export_id uuid) returns void language plpgsql security definer as $$
declare e exports%rowtype;
begin
  select * into e from exports where id = p_export_id and user_id = auth.uid() and status = 'pending' for update;
  if not found then return; end if;
  if e.source = 'trial' then update profiles set trial_exports_remaining = trial_exports_remaining + 1 where id = e.user_id;
  elsif e.source = 'reward' then update profiles set reward_credits = reward_credits + 1 where id = e.user_id;
  end if;
  update exports set status = 'refunded' where id = e.id;
end $$;

create function complete_export(p_export_id uuid, p_output_path text) returns void
language sql security definer as $$
  update exports set status = 'done', output_path = p_output_path
  where id = p_export_id and user_id = auth.uid() and status = 'pending';
$$;

create function increment_template_use(p_template_id uuid) returns void
language sql security definer as $$
  update templates set use_count = use_count + 1 where id = p_template_id and status = 'published';
$$;

-- Added for the ad-reward flow (service role only)
alter table ad_rewards add column redeemed boolean not null default false;
create function grant_reward_credit(p_user uuid) returns void language sql security definer as $$
  update profiles set reward_credits = reward_credits + 1 where id = p_user;
$$;
revoke execute on function grant_reward_credit(uuid) from public, anon, authenticated;
