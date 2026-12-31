-- Zoomies: the full messenger. Photos, videos, voice messages, files and stickers; groups; pinned and muted chats;
-- "typing…" and "online"; statuses that last 24 hours; audio and video calls.
-- Run AFTER chat.sql: Supabase → SQL Editor → paste this whole file → Run.
-- Safe to run more than once. Nothing already stored is changed. (If chat.sql is ever run again, run this one again after it.)
--
-- How it works
--   * A "convo" is a friendship (friend_requests.id) or a group (chat_groups.id). Only its people can read it.
--   * Files live in the private bucket "chat" at <person>/<convo>/<file>; the people of that convo can open them.
--     When a message, a chat or a status goes, its files are listed in chat_trash and the owner's app deletes them.
--     A file that is part of a report stays until the admin deletes the report.
--   * Calls go straight from phone to phone. The server only rings the other phone and passes on the two phones'
--     connection details (call_signals), which are deleted when the call ends. Nothing is recorded.
--   * Someone I blocked cannot call me, and what they write in a group we share is hidden from me.

-- ═════════════════════════ 1. groups ═════════════════════════
create table if not exists public.chat_groups (
  id         uuid primary key default gen_random_uuid(),
  name       text not null check (char_length(name) between 1 and 60),
  created_at timestamptz not null default now()
);
create table if not exists public.chat_group_members (
  grp       uuid not null references public.chat_groups (id) on delete cascade,
  user_id   uuid not null references auth.users (id) on delete cascade,
  pet       uuid not null references public.pets (id) on delete cascade,      -- the pet they take part as
  admin     boolean not null default false,
  joined_at timestamptz not null default now(),
  read_at   timestamptz not null default now(),
  primary key (grp, user_id)
);
create index if not exists chat_group_members_user_idx on public.chat_group_members (user_id);
create index if not exists chat_group_members_pet_idx  on public.chat_group_members (pet);
alter table public.chat_groups enable row level security;
alter table public.chat_group_members enable row level security;
revoke all on public.chat_groups, public.chat_group_members from anon, authenticated;

-- a group always has an admin: when the last one goes, the longest-standing member takes over; an empty group is deleted
create or replace function private.on_member_gone() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.chat_groups where id = old.grp) then return null; end if;
  if not exists (select 1 from public.chat_group_members where grp = old.grp) then
    delete from public.chat_groups where id = old.grp;
  elsif not exists (select 1 from public.chat_group_members where grp = old.grp and admin) then
    update public.chat_group_members set admin = true
     where grp = old.grp and user_id = (select user_id from public.chat_group_members where grp = old.grp order by joined_at, user_id limit 1);
  end if;
  return null;
end $$;
drop trigger if exists chat_member_gone on public.chat_group_members;
create trigger chat_member_gone after delete on public.chat_group_members for each row execute function private.on_member_gone();

-- ═════════════════════════ 2. messages: kinds, files, groups ═════════════════════════
alter table public.pet_messages alter column thread drop not null;
alter table public.pet_messages add column if not exists grp   uuid references public.chat_groups (id) on delete cascade;
alter table public.pet_messages add column if not exists kind  text not null default 'text';
alter table public.pet_messages add column if not exists media jsonb;
alter table public.pet_messages drop constraint if exists pet_messages_check;
alter table public.pet_messages drop constraint if exists pet_messages_one;
alter table public.pet_messages drop constraint if exists pet_messages_kind;
alter table public.pet_messages drop constraint if exists pet_messages_full;
alter table public.pet_messages add constraint pet_messages_one  check ((thread is null) <> (grp is null));
alter table public.pet_messages add constraint pet_messages_kind check (kind in ('text', 'sticker', 'image', 'video', 'voice', 'file', 'call', 'note'));
alter table public.pet_messages add constraint pet_messages_full check (deleted or (kind in ('text', 'sticker', 'note') and char_length(body) > 0) or (kind not in ('text', 'sticker', 'note') and media is not null));
create index if not exists pet_messages_grp_idx on public.pet_messages (grp, created_at desc);

-- may I read this message of a group? (from the moment I joined, and not from people I blocked)
create or replace function public.my_group(p_grp uuid, p_from uuid, p_at timestamptz) returns boolean
language sql stable security definer set search_path = '' as $$
  select p_grp is not null
     and exists (select 1 from public.chat_group_members m where m.grp = p_grp and m.user_id = auth.uid() and p_at >= m.joined_at)
     and not exists (select 1 from public.user_blocks b join public.pets p on p.owner_id = b.blocked_id where b.user_id = auth.uid() and p.id = p_from)
$$;
grant select (grp, kind, media) on public.pet_messages to authenticated;
drop policy if exists "chat: group members read" on public.pet_messages;
create policy "chat: group members read" on public.pet_messages for select to authenticated using (public.my_group(grp, from_pet, created_at));

-- the people of a convo: who, as which pet
create or replace function private.convo_people(p_convo uuid) returns table (user_id uuid, pet uuid)
language sql stable security definer set search_path = '' as $$
  select p.owner_id, p.id from public.friend_requests r join public.pets p on p.id in (r.from_pet, r.to_pet) where r.id = p_convo and r.status = 'accepted'
  union all
  select m.user_id, m.pet from public.chat_group_members m where m.grp = p_convo
$$;
create or replace function private.in_convo(p_convo uuid, p_user uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from private.convo_people(p_convo) x where x.user_id = p_user)
$$;
-- everyone whose pet is a friend of one of this person's pets
create or replace function private.friends_of(p_user uuid) returns table (user_id uuid)
language sql stable security definer set search_path = '' as $$
  select distinct o.owner_id
    from public.pets mine
    join public.friend_requests r on mine.id in (r.from_pet, r.to_pet) and r.status = 'accepted'
    join public.pets o on o.id in (r.from_pet, r.to_pet) and o.id <> mine.id
   where mine.owner_id = p_user and o.owner_id <> p_user
$$;

-- a small live signal to one person's open app (never stored in a table of ours, never a reason for a change to fail)
create or replace function private.signal(p_user uuid, p_event text, p_data jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform realtime.send(p_data, p_event, 'inbox:' || p_user, true);
exception when others then null;
end $$;

-- ═════════════════════════ 3. pinned and muted chats; when someone was last here ═════════════════════════
create table if not exists public.chat_prefs (
  user_id uuid not null references auth.users (id) on delete cascade,
  convo   uuid not null,
  pinned  timestamptz,
  muted   boolean not null default false,
  primary key (user_id, convo)
);
create table if not exists public.chat_seen (
  user_id uuid primary key references auth.users (id) on delete cascade,
  at      timestamptz not null default now()
);
alter table public.chat_prefs enable row level security;
alter table public.chat_seen  enable row level security;
revoke all on public.chat_prefs, public.chat_seen from anon, authenticated;

create or replace function public.chat_pref(p_convo uuid, p_pinned boolean, p_muted boolean) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  if not private.in_convo(p_convo, auth.uid()) then return false; end if;
  insert into public.chat_prefs as c (user_id, convo, pinned, muted) values (auth.uid(), p_convo, case when p_pinned then now() end, p_muted)
    on conflict (user_id, convo) do update set pinned = case when p_pinned then coalesce(c.pinned, now()) end, muted = p_muted;
  return true;
end $$;

-- the open app says "I am here" about once a minute, and "I left" when it goes to the background
create or replace function public.chat_ping(p_here boolean) returns void
language sql security definer set search_path = '' as $$
  insert into public.chat_seen (user_id, at) select auth.uid(), now() - case when p_here then interval '0' else interval '2 minutes' end where auth.uid() is not null
    on conflict (user_id) do update set at = excluded.at
$$;

create or replace function public.chat_typing(p_convo uuid, p_pet uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare x record;
begin
  if not exists (select 1 from private.convo_people(p_convo) c where c.user_id = auth.uid() and c.pet = p_pet) then return; end if;
  for x in select distinct c.user_id from private.convo_people(p_convo) c where c.user_id <> auth.uid()
              and not exists (select 1 from public.user_blocks b where b.user_id = c.user_id and b.blocked_id = auth.uid()) loop
    perform private.signal(x.user_id, 'typing', jsonb_build_object('convo', p_convo, 'pet', p_pet));
  end loop;
end $$;

-- one row per friendship and per group, also those without a message yet
create or replace function public.my_convos()
returns table (convo uuid, is_group boolean, unread integer, last_pet uuid, last_kind text, last_body text, last_media jsonb, last_deleted boolean, last_at timestamptz,
               pinned boolean, muted boolean, seen timestamptz)
language sql stable security definer set search_path = '' as $$
  select r.id, false,
         (select count(*)::integer from public.pet_messages u where u.thread = r.id and u.sender <> auth.uid() and u.read_at is null and not u.deleted),
         m.from_pet, m.kind, m.body, m.media - 'thumb', m.deleted, m.created_at, c.pinned is not null, coalesce(c.muted, false),
         (select s.at from public.chat_seen s join public.pets o on o.owner_id = s.user_id where o.id in (r.from_pet, r.to_pet) and o.owner_id <> auth.uid() limit 1)
    from public.friend_requests r
    left join lateral (select x.from_pet, x.kind, x.body, x.media, x.deleted, x.created_at from public.pet_messages x where x.thread = r.id order by x.created_at desc limit 1) m on true
    left join public.chat_prefs c on c.convo = r.id and c.user_id = auth.uid()
   where r.status = 'accepted' and exists (select 1 from public.pets p where p.id in (r.from_pet, r.to_pet) and p.owner_id = auth.uid())
  union all
  select g.grp, true,
         (select count(*)::integer from public.pet_messages u where u.grp = g.grp and u.sender <> auth.uid() and u.created_at > g.read_at and not u.deleted and u.kind <> 'note' and public.my_group(u.grp, u.from_pet, u.created_at)),
         m.from_pet, m.kind, m.body, m.media - 'thumb', m.deleted, m.created_at, c.pinned is not null, coalesce(c.muted, false), null::timestamptz
    from public.chat_group_members g
    left join lateral (select x.from_pet, x.kind, x.body, x.media, x.deleted, x.created_at from public.pet_messages x
                        where x.grp = g.grp and public.my_group(x.grp, x.from_pet, x.created_at) order by x.created_at desc limit 1) m on true
    left join public.chat_prefs c on c.convo = g.grp and c.user_id = auth.uid()
   where g.user_id = auth.uid()
$$;

-- ═════════════════════════ 4. files ═════════════════════════
insert into storage.buckets (id, name, public, file_size_limit) values ('chat', 'chat', false, 52428800)
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit;

create table if not exists public.chat_trash (
  path       text primary key,
  created_at timestamptz not null default now()
);
alter table public.chat_trash enable row level security;
revoke all on public.chat_trash from anon, authenticated;

-- (statuses: see part 5)
create table if not exists public.chat_statuses (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users (id) on delete cascade,
  pet        uuid not null references public.pets (id) on delete cascade,
  kind       text not null check (kind in ('text', 'image', 'video')),
  body       text not null default '' check (char_length(body) <= 300),
  media      jsonb,
  created_at timestamptz not null default now(),
  check ((kind = 'text' and char_length(body) > 0) or (kind <> 'text' and media is not null))
);
create index if not exists chat_statuses_user_idx on public.chat_statuses (user_id, created_at desc);

create or replace function private.reported_file(p_path text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.chat_reports r where r.messages @> jsonb_build_array(jsonb_build_object('media', jsonb_build_object('path', p_path))))
$$;
create or replace function private.as_uuid(t text) returns uuid
language plpgsql immutable set search_path = '' as $$
begin return t::uuid; exception when others then return null; end $$;

-- may I open this file? mine, or of a convo I am in, or a friend's status; the admin: only files in a report
create or replace function public.chat_file(p_name text) returns boolean
language sql stable security definer set search_path = '' as $$
  select split_part(p_name, '/', 1) = auth.uid()::text
      or case when split_part(p_name, '/', 2) = 'status'
              then exists (select 1 from private.friends_of(auth.uid()) f where f.user_id = private.as_uuid(split_part(p_name, '/', 1)))
                   and exists (select 1 from public.chat_statuses s where s.media->>'path' = p_name and s.created_at > now() - interval '24 hours')
              else exists (select 1 from public.pet_messages m where m.media->>'path' = p_name
                              and ((m.thread is not null and public.my_chat(m.thread)) or public.my_group(m.grp, m.from_pet, m.created_at))) end
      or (public.is_admin() and (private.reported_file(p_name) or exists (select 1 from public.chat_trash t where t.path = p_name)))
$$;
create or replace function public.chat_file_mine(p_name text, p_drop boolean) returns boolean
language sql stable security definer set search_path = '' as $$
  select case when p_drop
    then (split_part(p_name, '/', 1) = auth.uid()::text and not private.reported_file(p_name))
      or (public.is_admin() and exists (select 1 from public.chat_trash t where t.path = p_name) and not private.reported_file(p_name))
    else split_part(p_name, '/', 1) = auth.uid()::text and p_name ~ '^[0-9a-f-]{36}/([0-9a-f-]{36}|status)/[0-9a-f-]{36}\.[a-z0-9]{1,8}$'
     and (split_part(p_name, '/', 2) = 'status' or private.in_convo(private.as_uuid(split_part(p_name, '/', 2)), auth.uid()))
     and not exists (select 1 from public.chat_bans b where b.user_id = auth.uid()) end
$$;
create index if not exists pet_messages_path_idx on public.pet_messages ((media->>'path')) where media is not null;

-- what the phone says about a file, cleaned: the path must be the sender's own and the file must be there; size and type come from storage
create or replace function private.clean_media(m jsonb, p_folder text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare o record; p text := m->>'path';
begin
  if p is null or p not like auth.uid()::text || '/' || p_folder || '/%' then return null; end if;
  select x.metadata into o from storage.objects x where x.bucket_id = 'chat' and x.name = p;
  if not found then return null; end if;
  return jsonb_strip_nulls(jsonb_build_object(
    'path', p,
    'size', o.metadata->'size',
    'mime', left(o.metadata->>'mimetype', 100),
    'name', nullif(left(btrim(m->>'name'), 120), ''),
    'dur',  case when jsonb_typeof(m->'dur') = 'number' then least(greatest(round((m->>'dur')::numeric, 1), 0), 86400) end,
    'w',    case when jsonb_typeof(m->'w') = 'number' then least(greatest(round((m->>'w')::numeric), 1), 20000) end,
    'h',    case when jsonb_typeof(m->'h') = 'number' then least(greatest(round((m->>'h')::numeric), 1), 20000) end,
    'wave', case when m->>'wave' ~ '^[0-9a-f]{1,64}$' then m->>'wave' end,
    'thumb', case when char_length(m->>'thumb') <= 30000 and m->>'thumb' ~ '^[A-Za-z0-9+/=]+$' then m->>'thumb' end));
end $$;

-- a message or status that held a file is gone: remember the file until it is deleted too
create or replace function private.on_file_gone() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if old.media->>'path' is not null and (tg_op = 'DELETE' or new.media is null) then
    insert into public.chat_trash (path) values (old.media->>'path') on conflict do nothing;
  end if;
  return null;
end $$;
drop trigger if exists chat_file_gone on public.pet_messages;
create trigger chat_file_gone after delete or update of media on public.pet_messages for each row execute function private.on_file_gone();

-- ═════════════════════════ 5. statuses (24 hours) ═════════════════════════
create index if not exists chat_statuses_path_idx on public.chat_statuses ((media->>'path')) where media is not null;
create table if not exists public.chat_status_views (
  status  uuid not null references public.chat_statuses (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  at      timestamptz not null default now(),
  primary key (status, user_id)
);
alter table public.chat_statuses enable row level security;
alter table public.chat_status_views enable row level security;
revoke all on public.chat_statuses, public.chat_status_views from anon, authenticated;
drop trigger if exists chat_file_gone on public.chat_statuses;
create trigger chat_file_gone after delete on public.chat_statuses for each row execute function private.on_file_gone();

-- words placed on the picture: where, how big, turned how much, which colour and font (numbers only; the app knows what they mean)
alter table public.chat_statuses add column if not exists look jsonb;
create or replace function private.num_in(j jsonb, lo numeric, hi numeric, dflt numeric) returns numeric
language sql immutable set search_path = '' as $$
  select case when jsonb_typeof(j) = 'number' then least(greatest(round(j::text::numeric, 4), lo), hi) else dflt end
$$;
create or replace function private.clean_look(l jsonb) returns jsonb
language plpgsql immutable set search_path = '' as $$
declare t jsonb; n int;
begin
  if jsonb_typeof(l) is distinct from 'object' or jsonb_typeof(l->'t') is distinct from 'array' or jsonb_array_length(l->'t') > 10 then return null; end if;
  select jsonb_agg(jsonb_build_object('s', x.v->>'s', 'x', private.num_in(x.v->'x', 0, 1, .5), 'y', private.num_in(x.v->'y', 0, 1, .5), 'z', private.num_in(x.v->'z', 6, 110, 30),
           'r', private.num_in(x.v->'r', -7, 7, 0), 'c', private.num_in(x.v->'c', 0, 50, 0), 'b', private.num_in(x.v->'b', 0, 9, 0), 'a', private.num_in(x.v->'a', 0, 2, 1), 'f', private.num_in(x.v->'f', 0, 50, 0)) order by x.i),
         sum(char_length(x.v->>'s') + 1) - 1
    into t, n from jsonb_array_elements(l->'t') with ordinality x(v, i) where btrim(coalesce(x.v->>'s', ''), E' \t\r\n') <> '';
  if t is null or n > 300 then return null; end if;
  return jsonb_build_object('g', private.num_in(l->'g', 0, 50, 0), 't', t);
end $$;

-- returns: 'sent' | 'closed' (not my pet) | 'banned' | 'busy' (30 in a day) | 'empty' | 'nofile'
-- with placed words (p_look) the plain text is made from them here, so a report always shows what was really written
drop function if exists public.post_status(uuid, uuid, text, text, jsonb);
create or replace function public.post_status(p_id uuid, p_pet uuid, p_kind text, p_body text, p_media jsonb, p_look jsonb default null) returns text
language plpgsql security definer set search_path = '' as $$
declare md jsonb; lk jsonb := private.clean_look(p_look); txt text; x record;
begin
  txt := left(btrim(coalesce((select string_agg(e.v->>'s', E'\n' order by e.i) from jsonb_array_elements(lk->'t') with ordinality e(v, i)), p_body, ''), E' \t\r\n'), 300);
  if auth.uid() is null then raise exception 'sign in first'; end if;
  if not exists (select 1 from public.pets where id = p_pet and owner_id = auth.uid()) then return 'closed'; end if;
  if exists (select 1 from public.chat_bans where user_id = auth.uid()) then return 'banned'; end if;
  if exists (select 1 from public.chat_statuses where id = p_id and user_id = auth.uid()) then return 'sent'; end if;
  if (select count(*) from public.chat_statuses where user_id = auth.uid() and created_at > now() - interval '1 day') >= 30 then return 'busy'; end if;
  if p_kind = 'text' then
    if txt = '' then return 'empty'; end if;
  elsif p_kind in ('image', 'video') then
    md := private.clean_media(p_media, 'status');
    if md is null then return 'nofile'; end if;
  else return 'empty';
  end if;
  insert into public.chat_statuses (id, user_id, pet, kind, body, media, look) values (p_id, auth.uid(), p_pet, p_kind, txt, md, lk);
  for x in select f.user_id from private.friends_of(auth.uid()) f loop perform private.signal(x.user_id, 'status', '{}'); end loop;
  return 'sent';
end $$;

-- mine and my friends', oldest first; who has seen them is told only for mine
drop function if exists public.my_statuses();
create or replace function public.my_statuses()
returns table (id uuid, mine boolean, who text, pet uuid, pet_name text, pet_kind text, photo_path text, owner_name text, kind text, body text, media jsonb,
               created_at timestamptz, seen boolean, views text[], look jsonb)
language sql stable security definer set search_path = '' as $$
  select s.id, s.user_id = auth.uid(), md5(s.user_id::text || auth.uid()::text), p.id, p.name, p.kind, p.photo_path, split_part(pr.name, ' ', 1), s.kind, s.body, s.media, s.created_at,
         s.user_id = auth.uid() or exists (select 1 from public.chat_status_views v where v.status = s.id and v.user_id = auth.uid()),
         case when s.user_id = auth.uid() then array(select split_part(q.name, ' ', 1) from public.chat_status_views v join public.profiles q on q.id = v.user_id where v.status = s.id order by v.at) end, s.look
    from public.chat_statuses s
    join public.pets p on p.id = s.pet
    join public.profiles pr on pr.id = s.user_id
   where s.created_at > now() - interval '24 hours'
     and (s.user_id = auth.uid() or s.user_id in (select f.user_id from private.friends_of(auth.uid()) f))
   order by s.created_at
$$;
create or replace function public.see_status(p_id uuid) returns void
language sql security definer set search_path = '' as $$
  insert into public.chat_status_views (status, user_id)
  select s.id, auth.uid() from public.chat_statuses s
   where s.id = p_id and s.user_id <> auth.uid() and s.created_at > now() - interval '24 hours' and s.user_id in (select f.user_id from private.friends_of(auth.uid()) f)
  on conflict do nothing
$$;
create or replace function public.delete_status(p_id uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.chat_statuses where id = p_id and user_id = auth.uid();
  return found;
end $$;

-- files of mine to delete now (the app removes them from storage); statuses past their day are deleted here first
create or replace function public.my_chat_trash() returns setof text
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.chat_statuses where user_id = auth.uid() and created_at < now() - interval '24 hours';
  delete from public.chat_trash t where split_part(t.path, '/', 1) = auth.uid()::text and not exists (select 1 from storage.objects o where o.bucket_id = 'chat' and o.name = t.path);
  return query select t.path from public.chat_trash t where split_part(t.path, '/', 1) = auth.uid()::text and not private.reported_file(t.path) limit 100;
end $$;

drop policy if exists "chat files: open"   on storage.objects;
drop policy if exists "chat files: add"    on storage.objects;
drop policy if exists "chat files: delete" on storage.objects;
create policy "chat files: open"   on storage.objects for select to authenticated using (bucket_id = 'chat' and public.chat_file(name));
create policy "chat files: add"    on storage.objects for insert to authenticated with check (bucket_id = 'chat' and public.chat_file_mine(name, false));
create policy "chat files: delete" on storage.objects for delete to authenticated using (bucket_id = 'chat' and public.chat_file_mine(name, true));

-- ═════════════════════════ 6. sending, reading, taking back ═════════════════════════
-- returns: 'sent' | 'closed' | 'banned' | 'slow' | 'empty' | 'nofile' (the file did not arrive)
create or replace function public.send_chat(p_id uuid, p_convo uuid, p_pet uuid, p_kind text, p_body text, p_media jsonb) returns text
language plpgsql security definer set search_path = '' as $$
declare txt text := left(btrim(coalesce(p_body, ''), E' \t\r\n'), 1000); md jsonb; g boolean;
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  if p_id is null then return 'empty'; end if;
  if not exists (select 1 from private.convo_people(p_convo) c where c.user_id = auth.uid() and c.pet = p_pet) then return 'closed'; end if;
  if exists (select 1 from public.chat_bans where user_id = auth.uid()) then return 'banned'; end if;
  if exists (select 1 from public.pet_messages where id = p_id and sender = auth.uid()) then return 'sent'; end if;
  if (select count(*) from public.pet_messages where sender = auth.uid() and created_at > now() - interval '30 seconds') >= 20 then return 'slow'; end if;
  if p_kind in ('text', 'sticker') then
    if txt = '' or (p_kind = 'sticker' and char_length(txt) > 16) then return 'empty'; end if;
  elsif p_kind in ('image', 'video', 'voice', 'file') then
    md := private.clean_media(p_media, p_convo::text);
    if md is null then return 'nofile'; end if;
  else return 'empty';
  end if;
  g := exists (select 1 from public.chat_groups where id = p_convo);
  insert into public.pet_messages (id, thread, grp, from_pet, sender, kind, body, media)
  values (p_id, case when not g then p_convo end, case when g then p_convo end, p_pet, auth.uid(), p_kind, txt, md);
  if g then update public.chat_group_members set read_at = now() where grp = p_convo and user_id = auth.uid(); end if;
  return 'sent';
end $$;

create or replace function public.read_convo(p_convo uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.in_convo(p_convo, auth.uid()) then return; end if;
  update public.chat_group_members set read_at = now() where grp = p_convo and user_id = auth.uid();
  update public.pet_messages set read_at = now() where thread = p_convo and sender <> auth.uid() and read_at is null;
end $$;

create or replace function public.delete_pet_message(p_id uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  update public.pet_messages set body = '', media = null, deleted = true where id = p_id and sender = auth.uid() and kind not in ('call', 'note');
  return found;
end $$;

-- ═════════════════════════ 7. making and changing groups ═════════════════════════
create or replace function private.group_note(p_grp uuid, p_pet uuid, p_text text) returns void
language plpgsql security definer set search_path = '' as $$
declare x record;
begin
  insert into public.pet_messages (grp, from_pet, sender, kind, body) values (p_grp, p_pet, auth.uid(), 'note', left(p_text, 1000));
  for x in select m.user_id from public.chat_group_members m where m.grp = p_grp loop perform private.signal(x.user_id, 'groups', '{}'); end loop;
end $$;

-- p_friends: friendships of mine; the friend's pet joins
create or replace function private.group_join(p_grp uuid, p_friends uuid[]) returns text
language plpgsql security definer set search_path = '' as $$
declare names text;
begin
  with new_people as (
    select distinct on (o.owner_id) o.owner_id, o.id, o.name
      from public.friend_requests r
      join public.pets mine on mine.id in (r.from_pet, r.to_pet) and mine.owner_id = auth.uid()
      join public.pets o on o.id in (r.from_pet, r.to_pet) and o.id <> mine.id and o.owner_id <> auth.uid()
     where r.id = any (p_friends) and r.status = 'accepted'
     limit greatest(0, 50 - (select count(*) from public.chat_group_members where grp = p_grp))
  ), added as (
    insert into public.chat_group_members (grp, user_id, pet) select p_grp, n.owner_id, n.id from new_people n on conflict (grp, user_id) do nothing returning pet
  )
  select string_agg(p.name, ', ' order by p.name) into names from added a join public.pets p on p.id = a.pet;
  return names;
end $$;

-- returns: 'ok' | 'closed' | 'banned' | 'busy' (20 groups made in a day) | 'empty'
create or replace function public.make_group(p_id uuid, p_name text, p_pet uuid, p_friends uuid[]) returns text
language plpgsql security definer set search_path = '' as $$
declare nm text := left(btrim(coalesce(p_name, '')), 60);
begin
  if nm = '' or coalesce(cardinality(p_friends), 0) = 0 then return 'empty'; end if;
  if not exists (select 1 from public.pets where id = p_pet and owner_id = auth.uid()) then return 'closed'; end if;
  if exists (select 1 from public.chat_bans where user_id = auth.uid()) then return 'banned'; end if;
  if (select count(*) from public.pet_messages where sender = auth.uid() and kind = 'note' and created_at > now() - interval '1 day') >= 40 then return 'busy'; end if;
  insert into public.chat_groups (id, name) values (p_id, nm);
  insert into public.chat_group_members (grp, user_id, pet, admin) values (p_id, auth.uid(), p_pet, true);
  if private.group_join(p_id, p_friends) is null then delete from public.chat_groups where id = p_id; return 'empty'; end if;
  perform private.group_note(p_id, p_pet, 'бүлэг үүсгэлээ');
  return 'ok';
end $$;

-- p_action: 'add' (p_friends) | 'rename' (p_name) | 'remove' (p_pet) | 'leave' | 'delete'. All but leaving are the group admin's.
create or replace function public.change_group(p_grp uuid, p_action text, p_name text default null, p_pet uuid default null, p_friends uuid[] default null) returns boolean
language plpgsql security definer set search_path = '' as $$
declare me public.chat_group_members; nm text; x record; t text;
begin
  select * into me from public.chat_group_members where grp = p_grp and user_id = auth.uid();
  if me.grp is null then return false; end if;
  if p_action = 'leave' then
    perform private.group_note(p_grp, me.pet, 'бүлгээс гарлаа');
    delete from public.chat_group_members where grp = p_grp and user_id = auth.uid();
    return true;
  end if;
  if not me.admin or exists (select 1 from public.chat_bans where user_id = auth.uid()) then return false; end if;
  if p_action = 'add' then
    t := private.group_join(p_grp, p_friends);
    if t is null then return false; end if;
    perform private.group_note(p_grp, me.pet, t || '-г нэмлээ');
  elsif p_action = 'rename' then
    nm := left(btrim(coalesce(p_name, '')), 60);
    if nm = '' then return false; end if;
    update public.chat_groups set name = nm where id = p_grp;
    perform private.group_note(p_grp, me.pet, 'бүлгийн нэрийг «' || nm || '» болголоо');
  elsif p_action = 'remove' then
    select m.user_id, p.name into x from public.chat_group_members m join public.pets p on p.id = m.pet where m.grp = p_grp and m.pet = p_pet and m.user_id <> auth.uid();
    if x.user_id is null then return false; end if;
    delete from public.chat_group_members where grp = p_grp and user_id = x.user_id;
    perform private.signal(x.user_id, 'groups', '{}');
    perform private.group_note(p_grp, me.pet, x.name || '-г хаслаа');
  elsif p_action = 'delete' then
    for x in select m.user_id from public.chat_group_members m where m.grp = p_grp loop perform private.signal(x.user_id, 'groups', '{}'); end loop;
    delete from public.chat_groups where id = p_grp;
  else return false;
  end if;
  return true;
end $$;

-- my groups with their pets; "gone" pets wrote here and have left
create or replace function public.my_groups() returns table (id uuid, name text, my_pet uuid, admin boolean, people jsonb)
language sql stable security definer set search_path = '' as $$
  select g.id, g.name, me.pet, me.admin,
         (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'kind', p.kind, 'name', p.name, 'photo_path', p.photo_path, 'owner_name', split_part(pr.name, ' ', 1),
                                                       'admin', x.admin, 'gone', x.gone, 'me', p.owner_id = auth.uid()) order by x.gone, x.admin desc, p.name), '[]')
            from (select m.pet, m.admin, false as gone from public.chat_group_members m where m.grp = g.id
                  union all
                  select distinct w.from_pet, false, true from public.pet_messages w where w.grp = g.id and w.created_at >= me.joined_at
                     and not exists (select 1 from public.chat_group_members m where m.grp = g.id and m.pet = w.from_pet)) x
            join public.pets p on p.id = x.pet join public.profiles pr on pr.id = p.owner_id)
    from public.chat_group_members me join public.chat_groups g on g.id = me.grp
   where me.user_id = auth.uid()
$$;

-- ═════════════════════════ 8. block and report, now also in groups ═════════════════════════
create or replace function private.person_in(p_convo uuid, p_pet uuid) returns table (my_pet_name text, my_name text, pet_name text, user_id uuid, name text)
language sql stable security definer set search_path = '' as $$
  select mp.name, split_part(coalesce(mr.name, ''), ' ', 1), op.name, o.user_id, split_part(coalesce(oo.name, ''), ' ', 1)
    from private.convo_people(p_convo) me
    join private.convo_people(p_convo) o on o.user_id <> me.user_id and (p_pet is null or o.pet = p_pet)
    join public.pets mp on mp.id = me.pet join public.pets op on op.id = o.pet
    left join public.profiles mr on mr.id = me.user_id left join public.profiles oo on oo.id = o.user_id
   where me.user_id = auth.uid() and (p_pet is not null or exists (select 1 from public.friend_requests r where r.id = p_convo))
   limit 1
$$;

create or replace function public.block_in(p_convo uuid, p_pet uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
declare s record;
begin
  select * into s from private.person_in(p_convo, p_pet);
  if s.user_id is null then return false; end if;
  perform private.block_user(s.user_id, s.pet_name, s.name);
  return true;
end $$;

-- returns: 'sent' | 'closed' | 'busy'. The admin gets the last 30 messages I can see there, and the person's statuses of the day.
create or replace function public.report_in(p_convo uuid, p_pet uuid, p_reason text, p_note text, p_block boolean) returns text
language plpgsql security definer set search_path = '' as $$
declare s record; msgs jsonb; sts jsonb;
begin
  select * into s from private.person_in(p_convo, p_pet);
  if s.user_id is null then return 'closed'; end if;
  if (select count(*) from public.chat_reports where reporter = auth.uid() and created_at > now() - interval '1 day') >= 10 then return 'busy'; end if;
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('me', m.sender = auth.uid(), 'by', case when m.sender not in (auth.uid(), s.user_id) then p.name end,
                    'kind', m.kind, 'text', m.body, 'media', m.media - 'thumb' - 'wave', 'deleted', m.deleted, 'at', m.created_at)) order by m.created_at), '[]')
    into msgs
    from (select * from public.pet_messages x where x.thread = p_convo or (x.grp = p_convo and public.my_group(x.grp, x.from_pet, x.created_at)) order by x.created_at desc limit 30) m
    join public.pets p on p.id = m.from_pet;
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('me', false, 'status', true, 'kind', c.kind, 'text', c.body, 'media', c.media - 'thumb', 'deleted', false, 'at', c.created_at)) order by c.created_at), '[]')
    into sts
    from public.chat_statuses c where c.user_id = s.user_id and c.created_at > now() - interval '24 hours' and s.user_id in (select f.user_id from private.friends_of(auth.uid()) f);
  insert into public.chat_reports (reporter, reported, reporter_pet, reporter_name, reported_pet, reported_name, reason, note, messages)
  values (auth.uid(), s.user_id, s.my_pet_name, s.my_name, s.pet_name, s.name,
          case when p_reason in ('rude', 'spam', 'fraud', 'sexual') then p_reason else 'other' end, left(btrim(coalesce(p_note, '')), 500), msgs || sts);
  if p_block then perform private.block_user(s.user_id, s.pet_name, s.name); end if;
  return 'sent';
end $$;
-- phones that still have the older app
create or replace function public.report_friend(p_thread uuid, p_reason text, p_note text, p_block boolean) returns text
language sql security definer set search_path = '' as $$ select public.report_in(p_thread, null, p_reason, p_note, p_block) $$;

-- a report is deleted: its files may go too, unless the message is still in a chat
create or replace function private.on_report_gone() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.chat_trash (path)
  select distinct x->'media'->>'path' from jsonb_array_elements(old.messages) x
   where x->'media'->>'path' is not null
     and not exists (select 1 from public.pet_messages m where m.media->>'path' = x->'media'->>'path')
     and not exists (select 1 from public.chat_statuses c where c.media->>'path' = x->'media'->>'path')
  on conflict do nothing;
  return null;
end $$;
drop trigger if exists chat_report_gone on public.chat_reports;
create trigger chat_report_gone after delete on public.chat_reports for each row execute function private.on_report_gone();

-- files whose owner has no account any more: the admin panel deletes them
create or replace function public.admin_chat_trash() returns setof text
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'admins only'; end if;
  delete from public.chat_trash t where not exists (select 1 from storage.objects o where o.bucket_id = 'chat' and o.name = t.path);
  return query select t.path from public.chat_trash t
    where not exists (select 1 from auth.users u where u.id = private.as_uuid(split_part(t.path, '/', 1))) and not private.reported_file(t.path) limit 100;
end $$;

-- ═════════════════════════ 9. calls (between two friends) ═════════════════════════
create table if not exists public.chat_calls (
  id          uuid primary key,
  thread      uuid not null references public.friend_requests (id) on delete cascade,
  from_pet    uuid not null references public.pets (id) on delete cascade,
  caller      uuid not null references auth.users (id) on delete cascade,     -- never sent to the app
  callee      uuid not null references auth.users (id) on delete cascade,     -- never sent to the app
  video       boolean not null default false,
  state       text not null default 'ringing' check (state in ('ringing', 'live', 'ended')),
  outcome     text not null default '',                                       -- done | declined | cancelled | missed | busy
  created_at  timestamptz not null default now(),
  answered_at timestamptz,
  beat        timestamptz not null default now()                              -- the phones say every 15 s that they are still in the call
);
create index if not exists chat_calls_caller_idx on public.chat_calls (caller, created_at desc);
create index if not exists chat_calls_callee_idx on public.chat_calls (callee, created_at desc);
create table if not exists public.call_signals (
  id     bigint generated always as identity primary key,
  call   uuid not null references public.chat_calls (id) on delete cascade,
  sender uuid not null references auth.users (id) on delete cascade,          -- never sent to the app
  data   jsonb not null check (pg_column_size(data) < 60000)
);
create index if not exists call_signals_call_idx on public.call_signals (call, id);

create or replace function public.my_call(p_call uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.chat_calls c where c.id = p_call and auth.uid() in (c.caller, c.callee))
$$;
alter table public.chat_calls enable row level security;
alter table public.call_signals enable row level security;
revoke all on public.chat_calls, public.call_signals from anon, authenticated;
grant select (id, thread, from_pet, video, state, outcome, created_at, answered_at) on public.chat_calls to authenticated;
grant select (id, call, data) on public.call_signals to authenticated;
drop policy if exists "calls: the two people" on public.chat_calls;
drop policy if exists "call signals: the two people" on public.call_signals;
create policy "calls: the two people" on public.chat_calls for select to authenticated using (public.my_call(id));
create policy "call signals: the two people" on public.call_signals for select to authenticated using (public.my_call(call));

-- returns: 'ringing' | 'busy' (they are in another call) | 'closed' | 'banned' | 'slow'
create or replace function public.start_call(p_id uuid, p_thread uuid, p_pet uuid, p_video boolean) returns text
language plpgsql security definer set search_path = '' as $$
declare other uuid; nm text;
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  select o.owner_id, me.name into other, nm
    from public.friend_requests r
    join public.pets me on me.id = p_pet and me.id in (r.from_pet, r.to_pet) and me.owner_id = auth.uid()
    join public.pets o on o.id in (r.from_pet, r.to_pet) and o.id <> me.id
   where r.id = p_thread and r.status = 'accepted';
  if other is null or other = auth.uid() then return 'closed'; end if;
  if exists (select 1 from public.chat_bans where user_id = auth.uid()) then return 'banned'; end if;
  if (select count(*) from public.chat_calls where caller = auth.uid() and created_at > now() - interval '1 minute') >= 6 then return 'slow'; end if;
  if exists (select 1 from public.chat_calls c where c.state <> 'ended' and c.beat > now() - interval '45 seconds' and other in (c.caller, c.callee)) then return 'busy'; end if;
  update public.chat_calls set state = 'ended', outcome = 'cancelled' where state <> 'ended' and caller = auth.uid();
  insert into public.chat_calls (id, thread, from_pet, caller, callee, video) values (p_id, p_thread, p_pet, auth.uid(), other, p_video);
  perform private.push(other, nm, case when p_video then '📹 Видео дуудлага ирж байна' else '📞 Дуудлага ирж байна' end, './#call=' || p_id, 'call-' || p_id);
  return 'ringing';
end $$;

-- true for the phone that picked up; false when it was too late
create or replace function public.answer_call(p_id uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  update public.chat_calls set state = 'live', answered_at = now(), beat = now()
   where id = p_id and callee = auth.uid() and state = 'ringing' and beat > now() - interval '45 seconds';
  return found;
end $$;
create or replace function public.call_beat(p_id uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  update public.chat_calls set beat = now() where id = p_id and state <> 'ended' and auth.uid() in (caller, callee);
  return found;
end $$;
create or replace function public.call_signal(p_id uuid, p_data jsonb) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.chat_calls where id = p_id and state <> 'ended' and auth.uid() in (caller, callee)) then return false; end if;
  if (select count(*) from public.call_signals where call = p_id) >= 600 then return false; end if;
  insert into public.call_signals (call, sender, data) values (p_id, auth.uid(), p_data);
  return true;
end $$;

-- ends it for both, and leaves one line in the chat (a missed one counts as unread)
create or replace function public.end_call(p_id uuid, p_why text) returns void
language plpgsql security definer set search_path = '' as $$
declare c public.chat_calls; res text;
begin
  select * into c from public.chat_calls where id = p_id and auth.uid() in (caller, callee) for update;
  if c.id is null or c.state = 'ended' then return; end if;
  res := case when c.state = 'live' then 'done' when p_why = 'missed' then 'missed' when c.caller = auth.uid() then 'cancelled' when p_why = 'busy' then 'busy' else 'declined' end;
  update public.chat_calls set state = 'ended', outcome = res where id = p_id;
  delete from public.call_signals where call = p_id;
  insert into public.pet_messages (id, thread, from_pet, sender, kind, body, media, read_at)
  values (p_id, c.thread, c.from_pet, c.caller, 'call', '', jsonb_build_object('video', c.video, 'out', res,
            'dur', case when res = 'done' then round(extract(epoch from now() - c.answered_at)) else 0 end),
          case when res in ('done', 'declined') then now() end)
  on conflict (id) do nothing;
end $$;

-- ═════════════════════════ 10. notifications ═════════════════════════
create or replace function private.on_pet_message() returns trigger
language plpgsql security definer set search_path = '' as $$
declare me public.pets; x record; cid uuid := coalesce(new.thread, new.grp); txt text; ttl text; gname text;
begin
  if new.kind = 'note' then return null; end if;
  if new.kind = 'call' and new.media->>'out' in ('done', 'declined') then return null; end if;
  select * into me from public.pets where id = new.from_pet;
  txt := case new.kind when 'image' then '📷 Зураг' when 'video' then '🎬 Бичлэг' when 'voice' then '🎤 Дуут мессеж' when 'file' then '📎 ' || coalesce(new.media->>'name', 'Файл')
                       when 'call' then '📞 Аваагүй дуудлага' else '' end;
  if new.kind in ('text', 'sticker') then txt := left(new.body, 140); elsif new.body <> '' then txt := txt || ' · ' || left(new.body, 100); end if;
  if new.grp is not null then select g.name into gname from public.chat_groups g where g.id = new.grp; end if;
  ttl := coalesce(gname, me.name);
  if gname is not null then txt := me.name || ': ' || txt; end if;
  for x in select distinct c.user_id from private.convo_people(cid) c
            where c.user_id <> new.sender
              and not exists (select 1 from public.chat_prefs p where p.user_id = c.user_id and p.convo = cid and p.muted)
              and not exists (select 1 from public.user_blocks b where b.user_id = c.user_id and b.blocked_id = new.sender) loop
    perform private.push(x.user_id, ttl, txt, './#chat=' || cid, case when new.kind = 'call' then 'call-' || new.id else 'chat-' || cid end);
  end loop;
  return null;
end $$;

-- ═════════════════════════ 11. who may call what; live updates ═════════════════════════
do $$
declare f record;
begin
  -- nothing in "private" is for the app; the app's functions are for people who are signed in
  for f in select p.oid::regprocedure as sig, n.nspname, p.prorettype = 'trigger'::regtype as trig from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where (n.nspname = 'private' and p.proname in ('on_member_gone', 'convo_people', 'in_convo', 'friends_of', 'signal', 'reported_file', 'as_uuid', 'clean_media', 'num_in', 'clean_look', 'on_file_gone', 'group_note', 'group_join', 'person_in', 'on_report_gone', 'on_pet_message'))
               or (n.nspname = 'public' and p.proname in ('my_group', 'chat_pref', 'chat_ping', 'chat_typing', 'my_convos', 'chat_file', 'chat_file_mine', 'post_status', 'my_statuses', 'see_status', 'delete_status', 'my_chat_trash',
                   'send_chat', 'read_convo', 'delete_pet_message', 'make_group', 'change_group', 'my_groups', 'block_in', 'report_in', 'report_friend', 'admin_chat_trash', 'my_call', 'start_call', 'answer_call', 'call_beat', 'call_signal', 'end_call')) loop
    execute format('revoke execute on function %s from public, anon, authenticated', f.sig);
    if f.nspname = 'public' then execute format('grant execute on function %s to authenticated', f.sig); end if;
  end loop;

  for f in select unnest(array['pet_messages', 'chat_reports', 'chat_calls', 'call_signals']) as t loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = f.t) then
      execute format('alter publication supabase_realtime add table public.%I', f.t);
    end if;
  end loop;
end $$;

-- each person hears only their own "inbox" (typing…, a new status, a changed group)
do $$
begin
  drop policy if exists "zoomies inbox: own" on realtime.messages;
  create policy "zoomies inbox: own" on realtime.messages for select to authenticated
    using (realtime.messages.extension = 'broadcast' and (select realtime.topic()) = 'inbox:' || (select auth.uid())::text);
exception when others then raise notice 'realtime inbox was not set up: %', sqlerrm;
end $$;
notify pgrst, 'reload schema';
