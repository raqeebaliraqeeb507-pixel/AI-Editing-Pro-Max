// Speech-to-text for Auto Captions. The app uploads a small mono m4a to the
// private `ai-input` bucket, then calls this function with the object path.
// Needs the secret OPENAI_API_KEY  (supabase secrets set OPENAI_API_KEY=sk-...)
// Deploy:  supabase functions deploy transcribe
// Returns: { segments: [{ start_ms, end_ms, text }] }  (times relative to the audio start)
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const json = (b: unknown, status = 200) =>
  new Response(JSON.stringify(b), { status, headers: { "content-type": "application/json" } });

Deno.serve(async (req) => {
  const url = Deno.env.get("SUPABASE_URL")!;
  const authed = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } },
  });
  const { data: { user } } = await authed.auth.getUser();
  if (!user) return json({ error: "unauthorized" }, 401);

  const apiKey = Deno.env.get("OPENAI_API_KEY");
  if (!apiKey) return json({ error: "not_configured" }, 501);

  const { input_path, export_id, language } = await req.json();
  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

  // The caller must hold a pending AI grant (created by consume_export).
  const { data: grant } = await admin.from("exports").select("id")
    .eq("id", export_id).eq("user_id", user.id).eq("kind", "ai_generation").eq("status", "pending")
    .maybeSingle();
  if (!grant) return json({ error: "no_grant" }, 402);
  if (!input_path || !String(input_path).startsWith(`${user.id}/`)) return json({ error: "forbidden" }, 403);

  const { data: file, error: dlErr } = await admin.storage.from("ai-input").download(input_path);
  if (dlErr || !file) return json({ error: "audio_not_found" }, 400);

  const form = new FormData();
  form.append("file", file, "audio.m4a");
  form.append("model", "whisper-1");
  form.append("response_format", "verbose_json");
  form.append("timestamp_granularities[]", "segment");
  if (language && language !== "auto") form.append("language", language);

  const resp = await fetch("https://api.openai.com/v1/audio/transcriptions", {
    method: "POST",
    headers: { Authorization: `Bearer ${apiKey}` },
    body: form,
  });
  // Privacy: the audio is not kept once transcription has been attempted.
  await admin.storage.from("ai-input").remove([input_path]);
  if (!resp.ok) return json({ error: "transcription_failed", status: resp.status }, 502);

  const result = await resp.json();
  const segments = (result.segments ?? []).map((s: { start: number; end: number; text: string }) => ({
    start_ms: Math.round(s.start * 1000),
    end_ms: Math.round(s.end * 1000),
    text: String(s.text).trim(),
  })).filter((s: { text: string }) => s.text.length > 0);
  return json({ segments });
});
