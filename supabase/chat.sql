-- Zoomies: pets that are friends can write to each other; blocking and reporting for people's safety.
-- Run AFTER schema.sql, admin.sql and features.sql: Supabase → SQL Editor → paste this whole file → Run.
-- Safe to run more than once. Nothing already stored is changed. (After running it again, run chat_plus.sql again too.)
--
-- How it works
--   * A chat belongs to a friendship (one accepted row of friend_requests). Only the two owners can read it.
--     Ending the friendship, or deleting the pet or the account, deletes the chat for both sides.
--   * Messages are written only through functions, so the rules (friends only, not closed by the admin,
--     not too many at once) cannot be skipped.
--   * Blocking someone ends every friendship between the two people's pets and stops new friend requests.
--     The blocked person is not told.
--   * Reporting sends the admin the chat's last 30 messages. The admin cannot read any other chat.
--   * The admin can close chatting for a person (they still read, but cannot write) and open it again.

-- ═════════════════════════ 1. messages ═════════════════════════
create table if not exists public.pet_messages (
  id         uuid primary key default gen_random_uuid(),
  thread     uuid not null references public.friend_requests (id) on delete cascade,
  from_pet   uuid not null references public.pets (id) on delete cascade,
  sender     uuid not null references auth.users (id) on delete cascade,      -- never sent to the app
  body       text not null check (char_length(body) <= 1000),
  deleted    boolean not null default false,                                  -- taken back by its writer: the text is erased
  created_at timestamptz not null default now(),
  read_at    timestamptz,
  check (deleted or char_length(body) > 0)
);
create index if not exists pet_messages_thread_idx on public.pet_messages (thread, created_at desc);
create index if not exists pet_messages_sender_idx on public.pet_messages (sender, created_at desc);

-- is this the chat of one of my pets, and are they still friends?
create or replace function public.my_chat(p_thread uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.friend_requests r join public.pets p on p.id in (r.from_pet, r.to_pet)
     where r.id = p_thread and r.status = 'accepted' and p.owner_id = auth.uid())
$$;
revoke execute on function public.my_chat(uuid) from public, anon;
grant  execute on function public.my_chat(uuid) to authenticated;

alter table public.pet_messages enable row level security;
revoke all on public.pet_messages from anon, authenticated;
grant select (id, thread, from_pet, body, deleted, created_at, read_at) on public.pet_messages to authenticated;
drop policy if exists "chat: friends read" on public.pet_messages;
create policy "chat: friends read" on public.pet_messages for select to authenticated using (public.my_chat(thread));

-- ═════════════════════════ 2. blocks, reports, and people the admin has closed chatting for ═════════════════════════
-- none of these can be read directly; the functions below are the only way in
create table if not exists public.user_blocks (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users (id) on delete cascade,
  blocked_id uuid not null references auth.users (id) on delete cascade,
  pet_name   text not null default '',                                        -- so the person can tell who it was
  owner_name text not null default '',
  created_at timestamptz not null default now(),
  unique (user_id, blocked_id),
  check (user_id <> blocked_id)
);
create index if not exists user_blocks_blocked_idx on public.user_blocks (blocked_id);
alter table public.user_blocks enable row level security;
revoke all on public.user_blocks from anon, authenticated;

create table if not exists public.chat_bans (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.chat_bans enable row level security;
revoke all on public.chat_bans from anon, authenticated;

create table if not exists public.chat_reports (
  id            uuid primary key default gen_random_uuid(),
  reporter      uuid references auth.users (id) on delete set null,
  reported      uuid not null references auth.users (id) on delete cascade,
  reporter_pet  text not null default '',
  reporter_name text not null default '',
  reported_pet  text not null default '',
  reported_name text not null default '',
  reason        text not null check (reason in ('rude', 'spam', 'fraud', 'sexual', 'other')),
  note          text not null default '' check (char_length(note) <= 500),
  messages      jsonb not null default '[]',                                  -- the last 30: [{me, text, at}], me = the reporter's
  status        text not null default 'new' check (status in ('new', 'done')),
  created_at    timestamptz not null default now(),
  decided_at    timestamptz
);
create index if not exists chat_reports_reported_idx on public.chat_reports (reported);
create index if not exists chat_reports_reporter_idx on public.chat_reports (reporter, created_at desc);
alter table public.chat_reports enable row level security;
revoke all on public.chat_reports from anon, authenticated;
grant select (id, reason, status, created_at) on public.chat_reports to authenticated;
drop policy if exists "chat reports: admin reads" on public.chat_reports;
create policy "chat reports: admin reads" on public.chat_reports for select to authenticated using (public.is_admin());

-- ═════════════════════════ 3. writing, reading, taking back ═════════════════════════
-- returns: 'sent' | 'closed' (no longer friends) | 'banned' (closed by the admin) | 'slow' (too many at once) | 'empty'
-- p_id is made by the phone, so sending the same message again after a lost connection never doubles it
create or replace function public.send_pet_message(p_id uuid, p_thread uuid, p_pet uuid, p_body text) returns text
language plpgsql security definer set search_path = '' as $$
declare txt text := left(btrim(coalesce(p_body, ''), E' \t\r\n'), 1000);
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  if p_id is null or txt = '' then return 'empty'; end if;
  if not exists (
    select 1 from public.friend_requests r join public.pets p on p.id = p_pet and p.owner_id = auth.uid()
     where r.id = p_thread and r.status = 'accepted' and p_pet in (r.from_pet, r.to_pet)) then
    return 'closed';
  end if;
  if exists (select 1 from public.chat_bans where user_id = auth.uid()) then return 'banned'; end if;
  if exists (select 1 from public.pet_messages where id = p_id and sender = auth.uid()) then return 'sent'; end if;
  if (select count(*) from public.pet_messages where sender = auth.uid() and created_at > now() - interval '30 seconds') >= 20 then return 'slow'; end if;
  insert into public.pet_messages (id, thread, from_pet, sender, body) values (p_id, p_thread, p_pet, auth.uid(), txt);
  return 'sent';
end $$;

create or replace function public.read_pet_messages(p_thread uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.my_chat(p_thread) then return; end if;
  update public.pet_messages set read_at = now() where thread = p_thread and sender <> auth.uid() and read_at is null;
end $$;

-- take my own message back: the text is erased for both sides
create or replace function public.delete_pet_message(p_id uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  update public.pet_messages set body = '', deleted = true where id = p_id and sender = auth.uid();
  return found;
end $$;

-- one row per chat that has messages: how many are unread, and the last one
create or replace function public.my_chats()
returns table (thread uuid, unread integer, last_pet uuid, last_body text, last_deleted boolean, last_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select r.id,
         (select count(*)::integer from public.pet_messages u where u.thread = r.id and u.sender <> auth.uid() and u.read_at is null and not u.deleted),
         m.from_pet, m.body, m.deleted, m.created_at
    from public.friend_requests r
    join lateral (select x.from_pet, x.body, x.deleted, x.created_at from public.pet_messages x where x.thread = r.id order by x.created_at desc limit 1) m on true
   where r.status = 'accepted'
     and exists (select 1 from public.pets p where p.id in (r.from_pet, r.to_pet) and p.owner_id = auth.uid())
$$;

-- ═════════════════════════ 4. block and report ═════════════════════════
-- the two sides of a friendship as the caller sees them; no row when it is not theirs
create or replace function private.chat_sides(p_thread uuid)
returns table (my_pet uuid, my_pet_name text, my_name text, other_pet_name text, other_user uuid, other_name text)
language sql stable security definer set search_path = '' as $$
  select mine.id, mine.name, coalesce(split_part(mp.name, ' ', 1), ''), other.name, other.owner_id, coalesce(split_part(op.name, ' ', 1), '')
    from public.friend_requests r
    join public.pets mine  on mine.id in (r.from_pet, r.to_pet) and mine.owner_id = auth.uid()
    join public.pets other on other.id in (r.from_pet, r.to_pet) and other.id <> mine.id
    left join public.profiles mp on mp.id = mine.owner_id
    left join public.profiles op on op.id = other.owner_id
   where r.id = p_thread and other.owner_id <> auth.uid()
   limit 1
$$;

create or replace function private.block_user(p_other uuid, p_pet text, p_owner text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.user_blocks (user_id, blocked_id, pet_name, owner_name) values (auth.uid(), p_other, p_pet, p_owner)
    on conflict (user_id, blocked_id) do nothing;
  delete from public.friend_requests r using public.pets a, public.pets b
   where a.id = r.from_pet and b.id = r.to_pet
     and ((a.owner_id = auth.uid() and b.owner_id = p_other) or (a.owner_id = p_other and b.owner_id = auth.uid()));
end $$;

create or replace function public.block_friend(p_thread uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
declare s record;
begin
  select * into s from private.chat_sides(p_thread);
  if s.other_user is null then return false; end if;
  perform private.block_user(s.other_user, s.other_pet_name, s.other_name);
  return true;
end $$;

create or replace function public.my_blocks()
returns table (id uuid, pet_name text, owner_name text, created_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select b.id, b.pet_name, b.owner_name, b.created_at from public.user_blocks b where b.user_id = auth.uid() order by b.created_at desc
$$;

create or replace function public.unblock_friend(p_id uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.user_blocks where id = p_id and user_id = auth.uid();
  return found;
end $$;

-- returns: 'sent' | 'closed' (not my friend) | 'busy' (10 reports in a day)
create or replace function public.report_friend(p_thread uuid, p_reason text, p_note text, p_block boolean) returns text
language plpgsql security definer set search_path = '' as $$
declare s record; msgs jsonb;
begin
  select * into s from private.chat_sides(p_thread);
  if s.other_user is null then return 'closed'; end if;
  if (select count(*) from public.chat_reports where reporter = auth.uid() and created_at > now() - interval '1 day') >= 10 then return 'busy'; end if;
  select coalesce(jsonb_agg(jsonb_build_object('me', m.sender = auth.uid(), 'text', m.body, 'deleted', m.deleted, 'at', m.created_at) order by m.created_at), '[]')
    into msgs
    from (select * from public.pet_messages where thread = p_thread order by created_at desc limit 30) m;
  insert into public.chat_reports (reporter, reported, reporter_pet, reporter_name, reported_pet, reported_name, reason, note, messages)
  values (auth.uid(), s.other_user, s.my_pet_name, s.my_name, s.other_pet_name, s.other_name,
          case when p_reason in ('rude', 'spam', 'fraud', 'sexual') then p_reason else 'other' end, left(btrim(coalesce(p_note, '')), 500), msgs);
  if p_block then perform private.block_user(s.other_user, s.other_pet_name, s.other_name); end if;
  return 'sent';
end $$;

-- the same as in schema.sql, and now also: someone who blocked me, or whom I blocked, cannot be asked
-- returns: 'sent' | 'accepted' | 'pending' | 'already' | 'not_found' | 'self' | 'blocked' (I blocked them)
create or replace function public.send_friend_request(my_pet uuid, code text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  target uuid;
  owner  uuid;
  live   public.friend_requests;
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  if not exists (select 1 from public.pets where id = my_pet and owner_id = auth.uid()) then
    raise exception 'not your pet';
  end if;
  select id, owner_id into target, owner from public.pets where share_code = upper(trim(code));
  if target is null then return 'not_found'; end if;
  if target = my_pet then return 'self'; end if;
  if exists (select 1 from public.user_blocks where user_id = auth.uid() and blocked_id = owner) then return 'blocked'; end if;
  if exists (select 1 from public.user_blocks where user_id = owner and blocked_id = auth.uid()) then return 'not_found'; end if;

  select * into live from public.friend_requests
   where least(from_pet, to_pet) = least(my_pet, target)
     and greatest(from_pet, to_pet) = greatest(my_pet, target)
     and status in ('pending', 'accepted')
   limit 1;
  if found then
    if live.status = 'accepted' then return 'already'; end if;
    if live.to_pet = my_pet then
      update public.friend_requests set status = 'accepted', responded_at = now() where id = live.id;
      return 'accepted';
    end if;
    return 'pending';
  end if;

  insert into public.friend_requests (from_pet, to_pet) values (my_pet, target);
  return 'sent';
end $$;

-- ═════════════════════════ 5. admin panel ═════════════════════════
create or replace function public.admin_chat_reports()
returns table (id uuid, reporter_pet text, reporter_name text, reported_pet text, reported_name text, reason text, note text,
               messages jsonb, status text, created_at timestamptz, decided_at timestamptz, banned boolean, times integer)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'admins only'; end if;
  return query
    select r.id, r.reporter_pet, r.reporter_name, r.reported_pet, r.reported_name, r.reason, r.note, r.messages, r.status, r.created_at, r.decided_at,
           exists (select 1 from public.chat_bans b where b.user_id = r.reported),
           (select count(*)::integer from public.chat_reports x where x.reported = r.reported)
      from public.chat_reports r order by r.created_at desc limit 200;
end $$;

-- p_action: 'done' (looked at, nothing to do) | 'ban' (close chatting for the reported person) | 'unban' | 'delete' (the report itself)
create or replace function public.admin_chat_decide(p_id uuid, p_action text) returns void
language plpgsql security definer set search_path = '' as $$
declare who uuid;
begin
  if not public.is_admin() then raise exception 'admins only'; end if;
  select reported into who from public.chat_reports where id = p_id;
  if who is null then raise exception 'not found'; end if;
  if p_action = 'done' then
    update public.chat_reports set status = 'done', decided_at = now() where id = p_id;
  elsif p_action = 'ban' then
    insert into public.chat_bans (user_id) values (who) on conflict (user_id) do nothing;
    update public.chat_reports set status = 'done', decided_at = now() where reported = who and status = 'new';
    perform private.push(who, 'Чатлах эрх хаагдлаа', 'Гомдол ирсэн тул таны чатлах эрхийг хаалаа.', './', 'ban');
  elsif p_action = 'unban' then
    delete from public.chat_bans where user_id = who;
    perform private.push(who, 'Чатлах эрх нээгдлээ', 'Та найзуудтайгаа дахин чатлаж болно.', './', 'ban');
  elsif p_action = 'delete' then
    -- "unban" is reached through a report, so the last one stays while the ban does
    if exists (select 1 from public.chat_bans where user_id = who) then raise exception 'unban first'; end if;
    delete from public.chat_reports where id = p_id;
  else
    raise exception 'unknown action';
  end if;
end $$;

-- ═════════════════════════ 6. who may call what ═════════════════════════
revoke execute on function private.chat_sides(uuid), private.block_user(uuid, text, text) from public, anon, authenticated;
revoke execute on function
  public.send_pet_message(uuid, uuid, uuid, text), public.read_pet_messages(uuid), public.delete_pet_message(uuid), public.my_chats(),
  public.block_friend(uuid), public.my_blocks(), public.unblock_friend(uuid), public.report_friend(uuid, text, text, boolean),
  public.send_friend_request(uuid, text), public.admin_chat_reports(), public.admin_chat_decide(uuid, text) from public, anon;
grant execute on function
  public.send_pet_message(uuid, uuid, uuid, text), public.read_pet_messages(uuid), public.delete_pet_message(uuid), public.my_chats(),
  public.block_friend(uuid), public.my_blocks(), public.unblock_friend(uuid), public.report_friend(uuid, text, text, boolean),
  public.send_friend_request(uuid, text), public.admin_chat_reports(), public.admin_chat_decide(uuid, text) to authenticated;

-- ═════════════════════════ 7. push to the other owner; live updates ═════════════════════════
create or replace function private.on_pet_message() returns trigger
language plpgsql security definer set search_path = '' as $$
declare me public.pets; other uuid;
begin
  select * into me from public.pets where id = new.from_pet;
  select p.owner_id into other from public.friend_requests r join public.pets p on p.id in (r.from_pet, r.to_pet) and p.id <> new.from_pet where r.id = new.thread;
  if other is distinct from new.sender then
    perform private.push(other, me.name, left(new.body, 140), './#chat=' || new.thread, 'chat-' || new.thread);
  end if;
  return null;
end $$;
drop trigger if exists push_pet_message on public.pet_messages;
create trigger push_pet_message after insert on public.pet_messages for each row execute function private.on_pet_message();

do $$
declare t text;
begin
  foreach t in array array['pet_messages', 'chat_reports'] loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;
notify pgrst, 'reload schema';
