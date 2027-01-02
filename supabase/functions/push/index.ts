// Zoomies "push" Edge Function: sends one notification to every phone of one person: the web app gets it through Web Push,
// the installed Android app through Firebase Cloud Messaging (its rows in push_subscriptions start with "fcm:").
// Called by the database (private.push in features.sql), which sends the shared HOOK_SECRET header, and by a phone that turns a call down
// from its notification, with a signature made here for that one call (notices.sql).
// Secrets (Edge Functions → Secrets): VAPID_PUBLIC_KEY, VAPID_PRIVATE_KEY, VAPID_SUBJECT, HOOK_SECRET, and for the Android app
// FCM_SERVICE_ACCOUNT: the whole JSON file of the Firebase service account. Without it only the web app is told.
// SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are provided by Supabase automatically.
// Deploy with "Verify JWT" OFF (the secret header is the check).
import webpush from 'npm:web-push@3.6.7';
import { createClient } from 'npm:@supabase/supabase-js@2.45.4';

const env = (k: string) => Deno.env.get(k) ?? '';
webpush.setVapidDetails(env('VAPID_SUBJECT') || 'mailto:admin@example.com', env('VAPID_PUBLIC_KEY'), env('VAPID_PRIVATE_KEY'));
const sb = createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false } });

/* ---------- Firebase Cloud Messaging (HTTP v1) ---------- */
type Account = { project_id: string; client_email: string; private_key: string };
type Note = { title: string; body: string; url: string; tag?: string };

function account(): Account | null {
  try {
    const a = JSON.parse(env('FCM_SERVICE_ACCOUNT'));
    return a.project_id && a.client_email && a.private_key ? a : null;
  } catch { return null; }
}

const b64 = (x: string | ArrayBuffer) => {
  const bytes = typeof x === 'string' ? new TextEncoder().encode(x) : new Uint8Array(x);
  return btoa(Array.from(bytes, (b) => String.fromCharCode(b)).join('')).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
};

let pass = { token: '', until: 0 }; // Google's pass lasts an hour; kept while this function stays awake
async function googlePass(a: Account): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (pass.until > now + 60) return pass.token;
  const der = Uint8Array.from(atob(a.private_key.replace(/-----[^-]+-----|\s/g, '')), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey('pkcs8', der, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign']);
  const aud = 'https://oauth2.googleapis.com/token';
  const head = b64(JSON.stringify({ alg: 'RS256', typ: 'JWT' })) + '.' +
    b64(JSON.stringify({ iss: a.client_email, scope: 'https://www.googleapis.com/auth/firebase.messaging', aud, iat: now, exp: now + 3600 }));
  const jwt = head + '.' + b64(await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(head)));
  const r = await fetch(aud, { method: 'POST', body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: jwt }) });
  const d = await r.json().catch(() => ({}));
  if (!r.ok || !d.access_token) throw new Error(`google pass ${r.status} ${d.error ?? ''}`);
  pass = { token: d.access_token, until: now + (Number(d.expires_in) || 3600) };
  return pass.token;
}

/// the group a notification belongs to on an Android phone; the app's Push.kt makes the same four
const channel = (n: Note) =>
  n.url.includes('#call=') ? 'calls' : /^(chat|call)-/.test(n.tag ?? '') ? 'chats' : /^care-/.test(n.tag ?? '') ? 'care' : 'news';

/* ---------- turning a call down from the notification, without opening the app ---------- */
const hookKey = () => crypto.subtle.importKey('raw', new TextEncoder().encode(env('HOOK_SECRET')), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign', 'verify']);
const callWords = (call: string, user: string) => new TextEncoder().encode(`decline:${call}:${user}`);
const signCall = async (call: string, user: string) => b64(await crypto.subtle.sign('HMAC', await hookKey(), callWords(call, user)));

async function decline(d: { decline?: unknown; user?: unknown; sig?: unknown }): Promise<Response> {
  const call = String(d.decline), user = String(d.user), no = new Response('forbidden', { status: 403 });
  try {
    const sig = Uint8Array.from(atob(String(d.sig).replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0));
    if (!env('HOOK_SECRET') || !await crypto.subtle.verify('HMAC', await hookKey(), sig, callWords(call, user))) return no;
  } catch { return no; }
  const { error } = await sb.rpc('decline_call', { p_id: call, p_user: user }); // notices.sql
  return error ? new Response('failed', { status: 500 }) : new Response('ok');
}

/* ---------- whose photo and name go on it (Android) ---------- */
type Pet = { id: string; name: string; photo_path: string | null };
const face = (p?: Pet) => p ? { who: p.name, ...(p.photo_path ? { pic: `${env('SUPABASE_URL')}/storage/v1/object/public/pet-photos/${p.photo_path}` } : {}) } : {};
const petsOf = async (ids: string[]) => ((await sb.from('pets').select('id, name, photo_path').in('id', ids)).data ?? []) as Pet[];

/// a notification without a photo is better than none: whatever goes wrong here is left out
async function about(n: Note, user: string): Promise<Record<string, string>> {
  const m = /#(chat|call|pet)=([0-9a-f-]{36})$/i.exec(n.url);
  if (!m) return {};
  try {
    const id = m[2];
    if (m[1] === 'pet') return face((await petsOf([id]))[0]);
    if (m[1] === 'call') {
      const { data: c } = await sb.from('chat_calls').select('thread, from_pet').eq('id', id).maybeSingle();
      return { call: id, sig: await signCall(id, user), at: `${env('SUPABASE_URL')}/functions/v1/push`, ...(c ? { chat: c.thread, ...face((await petsOf([c.from_pet]))[0]) } : {}) };
    }
    // the chat's last few messages: the one this is about was written by the pet named in the title, or in a group at the start of the text
    const { data } = await sb.from('pet_messages').select('from_pet, grp').or(`thread.eq.${id},grp.eq.${id}`).order('created_at', { ascending: false }).limit(8);
    const rows = (data ?? []) as { from_pet: string; grp: string | null }[], group = rows.some((r) => r.grp);
    const all = await petsOf([...new Set(rows.map((r) => r.from_pet))]);
    const pet = rows.map((r) => all.find((p) => p.id === r.from_pet)).find((p) => p && (group ? n.body.startsWith(p.name + ': ') : p.name === n.title));
    return { ...face(pet), ...(group ? { group: '1' } : {}) };
  } catch { return {}; }
}

/// 'sent', 'gone' (the app was removed from that phone) or what went wrong.
/// Only data goes: Push.kt in the app draws the notification itself, with the photo and the buttons. Google allows 4 kB, all of it text
async function toAndroid(a: Account, fid: string, n: Note, ringing: boolean, more: Record<string, string>): Promise<string> {
  const message = {
    fid,
    data: { title: n.title, body: n.body, url: n.url, tag: n.tag ?? '', channel: channel(n), ...more },
    android: { priority: 'HIGH', ttl: ringing ? '45s' : '86400s' },
  };
  for (let round = 0; ; round++) {
    const r = await fetch(`https://fcm.googleapis.com/v1/projects/${a.project_id}/messages:send`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${await googlePass(a)}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ message }),
    });
    if (r.ok) return 'sent';
    const text = await r.text();
    if (r.status === 404 && text.includes('UNREGISTERED')) return 'gone';
    if (r.status >= 500 && round === 0) { await new Promise((f) => setTimeout(f, 1000)); continue; } // busy: once more
    return `fcm ${r.status} ${text.slice(0, 300)}`;
  }
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return new Response('method', { status: 405 });
  const hook = !!env('HOOK_SECRET') && req.headers.get('x-zoomies-hook') === env('HOOK_SECRET');
  let msg: { user_id?: string; title?: string; body?: string; url?: string; tag?: string | null; decline?: string; user?: string; sig?: string };
  try { msg = await req.json(); } catch { return new Response(hook ? 'bad json' : 'forbidden', { status: hook ? 400 : 403 }); }
  if (msg?.decline) return decline(msg); // from a phone: it has its own signature
  if (!hook) return new Response('forbidden', { status: 403 });
  if (!msg.user_id || !msg.title) return new Response('missing', { status: 400 });

  const { data: subs, error } = await sb.from('push_subscriptions').select('endpoint, p256dh, auth').eq('user_id', msg.user_id);
  if (error) return new Response(error.message, { status: 500 });

  const note: Note = { title: String(msg.title).slice(0, 120), body: String(msg.body ?? '').slice(0, 300), url: msg.url || './', tag: msg.tag || undefined };
  const payload = JSON.stringify(note);
  // a ringing call is only worth hearing about right away; anything else waits for the phone for a day
  const ringing = note.url.includes('#call=');
  const options = ringing ? { TTL: 45, urgency: 'high' as const } : { TTL: 60 * 60 * 24 };
  const google = account();
  const more = google && (subs ?? []).some((s) => s.endpoint.startsWith('fcm:')) ? { user: msg.user_id, ...await about(note, msg.user_id) } : {};
  let sent = 0;
  const failed: string[] = []; // read it with: select content from net._http_response order by created desc limit 3
  const gone = (endpoint: string) => sb.from('push_subscriptions').delete().eq('endpoint', endpoint);
  await Promise.all((subs ?? []).map(async (s) => {
    try {
      if (s.endpoint.startsWith('fcm:')) {
        if (!google) { failed.push('no FCM_SERVICE_ACCOUNT'); return; }
        const said = await toAndroid(google, s.endpoint.slice(4), note, ringing, more);
        if (said === 'sent') sent++;
        else if (said === 'gone') await gone(s.endpoint);
        else failed.push(said);
        return;
      }
      await webpush.sendNotification({ endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } }, payload, options);
      sent++;
    } catch (e) {
      const code = (e as { statusCode?: number }).statusCode;
      if (code === 404 || code === 410) await gone(s.endpoint); // phone unsubscribed
      else failed.push(code ? `web ${code}` : String((e as Error).message ?? e).slice(0, 200));
    }
  }));
  return new Response(JSON.stringify({ sent, ...(failed.length ? { failed } : {}) }), { headers: { 'Content-Type': 'application/json' } });
});
