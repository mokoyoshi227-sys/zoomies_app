// Zoomies "turn" Edge Function: a relay for calls between phones that cannot reach each other directly (often on mobile data).
// The app asks for it when a call starts; without this function (or its secrets) calls still work wherever a direct way exists.
// Uses Cloudflare Realtime TURN. Secrets (Edge Functions → Secrets): TURN_KEY_ID, TURN_KEY_API_TOKEN.
// Deploy with "Verify JWT" ON, so only people signed in to Zoomies can ask.
import { createClient } from 'npm:@supabase/supabase-js@2.45.4';

const cors = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type', 'Access-Control-Allow-Methods': 'POST, OPTIONS' };
const env = (k: string) => Deno.env.get(k) ?? '';
const reply = (o: unknown, status = 200) => new Response(JSON.stringify(o), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { headers: cors });
  if (!env('TURN_KEY_ID') || !env('TURN_KEY_API_TOKEN')) return reply({ error: 'not set up' }, 404);

  // the app's public key alone is not enough: the caller must be a person, and in a call right now (the relay costs money)
  const sb = createClient(env('SUPABASE_URL'), env('SUPABASE_ANON_KEY'), { global: { headers: { Authorization: req.headers.get('Authorization') ?? '' } }, auth: { persistSession: false } });
  const { data, error } = await sb.from('chat_calls').select('id').eq('state', 'live').gt('created_at', new Date(Date.now() - 5 * 60_000).toISOString()).limit(1);
  if (error || !data?.length) return reply({ error: 'no call' }, 403);

  const r = await fetch(`https://rtc.live.cloudflare.com/v1/turn/keys/${env('TURN_KEY_ID')}/credentials/generate-ice-servers`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${env('TURN_KEY_API_TOKEN')}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ ttl: 4 * 60 * 60 }),
  });
  if (!r.ok) return reply({ error: 'relay' }, 502);
  const { iceServers } = await r.json();
  // browsers refuse port 53, and wait a long time before they give up on it
  const clean = ([iceServers].flat() as { urls: string | string[] }[]).map((s) => ({ ...s, urls: [s.urls].flat().filter((u) => !/:53(\?|$)/.test(u)) })).filter((s) => s.urls.length);
  return reply({ iceServers: clean });
});
