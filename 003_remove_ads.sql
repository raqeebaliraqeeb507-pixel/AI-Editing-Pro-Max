-- Optional cleanup after removing AdMob from the app. Safe to run once.
drop function if exists redeem_ad_reward(text, uuid);
drop function if exists grant_reward_credit(uuid);
drop table if exists ad_rewards;
-- profiles.reward_credits stays (always 0 now); consume_export still honours it.
