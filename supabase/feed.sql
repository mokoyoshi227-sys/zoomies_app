-- Zoomies: the newsfeed. Pets post photos, a video or words; people like, comment, save, and follow pets.
-- Run AFTER chat_plus.sql: Supabase → SQL Editor → paste this whole file → Run.
-- Safe to run more than once, also over an earlier version of it. Nothing already stored is changed.
--
-- How it works
--   * A post is seen by everyone who is signed in, or only by the pet's followers, or only by its owner (feed_posts.aud).
--     A page of a pet that has posted is seen by everyone: its name, photo, kind, breed, sex,
--     birth date and the line about it. The owner's name, phone, address and e-mail are never given out here.
--   * Each pet can have a name of its own in the newsfeed, like @koko (feed_names): small latin letters, numbers, a dot, _.
--   * A pet that has never posted cannot be found or opened by strangers.
--   * Somebody I blocked, or who blocked me, does not see my posts, comments and pets, and I do not see theirs.
--   * Everything is written through functions, so the rules (my own pet, not closed by the admin, not too many) cannot be skipped.
--   * Files live in the public bucket "feed" at <person>/<random>.<ext>: the address cannot be guessed or listed.
--     When a post goes, its files are listed in feed_trash and the owner's app deletes them. A file in a report stays until the
--     admin deletes the report.
--   * Reports go to the same place as the chat's (chat_reports); closing chatting for a person also closes posting and commenting.

-- ═════════════════════════ 1. tables ═════════════════════════
create table if not exists public.feed_posts (
  id         uuid primary key,
  user_id    uuid not null references auth.users (id) on delete cascade,      -- never sent to the app
  pet        uuid not null references public.pets (id) on delete cascade,
  body       text not null default '' check (char_length(body) <= 2000),
  media      jsonb not null default '[]',                                     -- up to 4: [{kind, path, w, h, dur}]
  created_at timestamptz not null default clock_timestamp(),
  check (char_length(body) > 0 or jsonb_array_length(media) > 0)
);
create index if not exists feed_posts_time_idx on public.feed_posts (created_at desc);
create index if not exists feed_posts_pet_idx  on public.feed_posts (pet, created_at desc);
create index if not exists feed_posts_user_idx on public.feed_posts (user_id, created_at desc);

create table if not exists public.feed_likes (
  post       uuid not null references public.feed_posts (id) on delete cascade,
  user_id    uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post, user_id)
);
create index if not exists feed_likes_user_idx on public.feed_likes (user_id);

create table if not exists public.feed_saves (
  post       uuid not null references public.feed_posts (id) on delete cascade,
  user_id    uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post, user_id)
);
create index if not exists feed_saves_user_idx on public.feed_saves (user_id);

create table if not exists public.feed_comments (
  id         uuid primary key,
  post       uuid not null references public.feed_posts (id) on delete cascade,
  user_id    uuid not null references auth.users (id) on delete cascade,      -- never sent to the app
  pet        uuid not null references public.pets (id) on delete cascade,
  body       text not null check (char_length(body) between 1 and 500),
  created_at timestamptz not null default clock_timestamp()
);
create index if not exists feed_comments_post_idx on public.feed_comments (post, created_at);
create index if not exists feed_comments_user_idx on public.feed_comments (user_id, created_at desc);

create table if not exists public.feed_follows (
  user_id    uuid not null references auth.users (id) on delete cascade,
  pet        uuid not null references public.pets (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, pet)
);
create index if not exists feed_follows_pet_idx on public.feed_follows (pet);

create table if not exists public.feed_bios (
  pet uuid primary key references public.pets (id) on delete cascade,
  bio text not null check (char_length(bio) between 1 and 160)
);
create table if not exists public.feed_names (
  pet        uuid primary key references public.pets (id) on delete cascade,
  handle     text not null unique check (handle ~ '^[a-z0-9_][a-z0-9_.]{1,28}[a-z0-9_]$' and position('..' in handle) = 0),
  created_at timestamptz not null default now()
);
-- who sees a post: 'all' | 'follow' (the pet's followers) | 'me'; the colour behind a post of words: '' = the app picks,
-- '0'-'7' = one of the app's own, '#rrggbb' = any other
alter table public.feed_posts add column if not exists aud  text not null default 'all' check (aud in ('all', 'follow', 'me'));
alter table public.feed_posts add column if not exists back text not null default '' check (back ~ '^([0-7]|#[0-9a-f]{6})?$');
-- an answer: root = the comment it stands under, reply = the one it answers (the root, or another answer there)
alter table public.feed_comments add column if not exists root  uuid references public.feed_comments (id) on delete cascade;
alter table public.feed_comments add column if not exists reply uuid references public.feed_comments (id) on delete set null;
create index if not exists feed_comments_root_idx  on public.feed_comments (root, created_at);
create index if not exists feed_comments_reply_idx on public.feed_comments (reply);
create table if not exists public.feed_trash (
  path       text primary key,
  created_at timestamptz not null default now()
);

-- none of these can be read or written directly; the functions below are the only way in
do $$
declare t text;
begin
  foreach t in array array['feed_posts', 'feed_likes', 'feed_saves', 'feed_comments', 'feed_follows', 'feed_bios', 'feed_names', 'feed_trash'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;

-- ═════════════════════════ 2. files ═════════════════════════
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('feed', 'feed', true, 52428800, array['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'image/heic', 'video/mp4', 'video/quicktime', 'video/webm', 'video/3gpp', 'video/x-matroska', 'video/x-m4v'])
on conflict (id) do update set public = true, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

create or replace function private.feed_reported(p_path text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.chat_reports r where r.messages @> jsonb_build_array(jsonb_build_object('feed', jsonb_build_object('path', p_path))))
$$;
create or replace function public.feed_file_mine(p_name text, p_drop boolean) returns boolean
language sql stable security definer set search_path = '' as $$
  select case when p_drop
    then not private.feed_reported(p_name) and (split_part(p_name, '/', 1) = auth.uid()::text or (public.is_admin() and exists (select 1 from public.feed_trash t where t.path = p_name)))
    else split_part(p_name, '/', 1) = auth.uid()::text and p_name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.[a-z0-9]{1,8}$'
     and not exists (select 1 from public.chat_bans b where b.user_id = auth.uid()) end
$$;
drop policy if exists "feed files: list own" on storage.objects;
drop policy if exists "feed files: add"      on storage.objects;
drop policy if exists "feed files: delete"   on storage.objects;
create policy "feed files: list own" on storage.objects for select to authenticated
  using (bucket_id = 'feed' and ((storage.foldername(name))[1] = (select auth.uid())::text or public.is_admin()));
create policy "feed files: add"      on storage.objects for insert to authenticated with check (bucket_id = 'feed' and public.feed_file_mine(name, false));
create policy "feed files: delete"   on storage.objects for delete to authenticated using (bucket_id = 'feed' and public.feed_file_mine(name, true));

-- what the phone says about the files, cleaned: each must be the sender's own and really there; null when one is not
create or replace function private.feed_media(m jsonb) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare x jsonb; out jsonb := '[]'; p text; mime text;
begin
  if m is null or jsonb_typeof(m) <> 'array' then return '[]'; end if;
  if jsonb_array_length(m) > 4 then return null; end if;
  for x in select e from jsonb_array_elements(m) e loop
    p := x->>'path';
    if p is null or split_part(p, '/', 1) <> auth.uid()::text then return null; end if;
    select o.metadata->>'mimetype' into mime from storage.objects o where o.bucket_id = 'feed' and o.name = p;
    if not found then return null; end if;
    out := out || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('path', p, 'kind', case when mime like 'video/%' then 'video' else 'image' end,
      'w', private.num_in(x->'w', 1, 20000, null), 'h', private.num_in(x->'h', 1, 20000, null), 'dur', private.num_in(x->'dur', 0, 36000, null),
      'thumb', case when char_length(x->>'thumb') <= 30000 and x->>'thumb' ~ '^[A-Za-z0-9+/=]+$' then x->>'thumb' end)));
  end loop;
  return out;
end $$;

create or replace function private.on_feed_gone() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.feed_trash (path) select x->>'path' from jsonb_array_elements(old.media) x where x->>'path' is not null on conflict do nothing;
  return null;
end $$;
drop trigger if exists feed_file_gone on public.feed_posts;
create trigger feed_file_gone after delete on public.feed_posts for each row execute function private.on_feed_gone();

-- files of mine to delete now (the app removes them from storage)
create or replace function public.my_feed_trash() returns setof text
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.feed_trash t where split_part(t.path, '/', 1) = auth.uid()::text and not exists (select 1 from storage.objects o where o.bucket_id = 'feed' and o.name = t.path);
  return query select t.path from public.feed_trash t where split_part(t.path, '/', 1) = auth.uid()::text and not private.feed_reported(t.path) limit 100;
end $$;
-- the same for posts the admin removed and for people who have no account any more
create or replace function public.admin_feed_trash() returns setof text
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'admins only'; end if;
  delete from public.feed_trash t where not exists (select 1 from storage.objects o where o.bucket_id = 'feed' and o.name = t.path);
  return query select t.path from public.feed_trash t where not private.feed_reported(t.path) limit 100;
end $$;

-- ═════════════════════════ 3. reading ═════════════════════════
-- one of us blocked the other
create or replace function private.apart(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.user_blocks k where (k.user_id = a and k.blocked_id = b) or (k.user_id = b and k.blocked_id = a))
$$;
-- may I see a post of this person, pet and audience?
create or replace function private.feed_seen(p_user uuid, p_pet uuid, p_aud text) returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null and (p_user = auth.uid() or (not private.apart(p_user, auth.uid())
    and (p_aud = 'all' or (p_aud = 'follow' and exists (select 1 from public.feed_follows w where w.pet = p_pet and w.user_id = auth.uid())))))
$$;
-- may I open this pet's page? mine, a friend's, or one that has posted; and nobody blocked the other
create or replace function private.feed_open(p_pet uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.pets p where p.id = p_pet and not private.apart(p.owner_id, auth.uid())
    and (p.owner_id = auth.uid() or exists (select 1 from public.feed_posts f where f.pet = p.id and f.aud <> 'me') or p.owner_id in (select f.user_id from private.friends_of(auth.uid()) f)))
$$;

create or replace function private.feed_sees(p_post uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.feed_posts f where f.id = p_post and private.feed_seen(f.user_id, f.pet, f.aud))
$$;

-- these give more columns, or take more, than in the earlier versions, which needs them made anew
drop function if exists public.feed(text, timestamptz, uuid, uuid, text);
drop function if exists public.feed_find(text);
drop function if exists public.feed_pet(uuid);
drop function if exists public.feed_comments_of(uuid, timestamptz);
drop function if exists public.feed_post(uuid, uuid, text, jsonb);
drop function if exists public.feed_comment(uuid, uuid, uuid, text);

-- posts, the newest first; the next page: p_before = the last one's created_at
-- p_mode: 'all' | 'follow' (pets I follow, and mine) | 'saved' | 'pet' (p_pet's) | 'one' (p_post); p_q: only with these words in the text, the pet's name or its @name
create or replace function public.feed(p_mode text default 'all', p_before timestamptz default null, p_pet uuid default null, p_post uuid default null, p_q text default null)
returns table (id uuid, pet uuid, pet_name text, pet_kind text, breed text, photo_path text, mine boolean, body text, media jsonb, created_at timestamptz,
               likes integer, comments integer, liked boolean, saved boolean, followed boolean, handle text, aud text, back text)
language sql stable security definer set search_path = '' as $$
  select f.id, p.id, p.name, p.kind, coalesce(p.breed, ''), p.photo_path, f.user_id = auth.uid(), f.body, f.media, f.created_at,
         (select count(*)::integer from public.feed_likes l where l.post = f.id),
         (select count(*)::integer from public.feed_comments c where c.post = f.id and not private.apart(c.user_id, auth.uid())
            and (c.root is null or exists (select 1 from public.feed_comments r where r.id = c.root and not private.apart(r.user_id, auth.uid())))),
         exists (select 1 from public.feed_likes l where l.post = f.id and l.user_id = auth.uid()),
         exists (select 1 from public.feed_saves s where s.post = f.id and s.user_id = auth.uid()),
         exists (select 1 from public.feed_follows w where w.pet = f.pet and w.user_id = auth.uid()), coalesce(h.handle, ''), f.aud, f.back
    from public.feed_posts f join public.pets p on p.id = f.pet left join public.feed_names h on h.pet = f.pet
   where auth.uid() is not null
     and (p_before is null or f.created_at < p_before)
     and case p_mode
           when 'all'    then true
           when 'follow' then f.user_id = auth.uid() or exists (select 1 from public.feed_follows w where w.pet = f.pet and w.user_id = auth.uid())
           when 'saved'  then exists (select 1 from public.feed_saves s where s.post = f.id and s.user_id = auth.uid())
           when 'pet'    then f.pet = p_pet
           when 'one'    then f.id = p_post
           else false end
     and (coalesce(btrim(p_q), '') = '' or position(lower(btrim(p_q)) in lower(f.body)) > 0 or position(lower(btrim(p_q)) in lower(p.name)) > 0 or position(ltrim(lower(btrim(p_q)), '@') in h.handle) > 0)
     and private.feed_seen(f.user_id, f.pet, f.aud)
   order by f.created_at desc limit 15
$$;

-- pets that have posted, by name, @name or breed
create or replace function public.feed_find(p_q text)
returns table (id uuid, name text, kind text, breed text, photo_path text, followers integer, followed boolean, mine boolean, handle text)
language sql stable security definer set search_path = '' as $$
  select p.id, p.name, p.kind, coalesce(p.breed, ''), p.photo_path, (select count(*)::integer from public.feed_follows w where w.pet = p.id) as n,
         exists (select 1 from public.feed_follows w where w.pet = p.id and w.user_id = auth.uid()), p.owner_id = auth.uid(), coalesce(h.handle, '')
    from public.pets p left join public.feed_names h on h.pet = p.id
   where auth.uid() is not null and char_length(btrim(coalesce(p_q, ''), ' @')) >= 1
     and (position(lower(btrim(p_q)) in lower(p.name)) > 0 or position(lower(btrim(p_q)) in lower(coalesce(p.breed, ''))) > 0 or position(ltrim(lower(btrim(p_q)), '@') in h.handle) > 0)
     and exists (select 1 from public.feed_posts f where f.pet = p.id and f.aud <> 'me') and not private.apart(p.owner_id, auth.uid())
   order by (position(lower(btrim(p_q)) in lower(p.name)) = 1 or position(ltrim(lower(btrim(p_q)), '@') in coalesce(h.handle, '')) = 1) desc, n desc, p.name limit 20
$$;

-- a pet's page; no row when I may not open it. following = how many pets its owner follows
create or replace function public.feed_pet(p_pet uuid)
returns table (id uuid, name text, kind text, breed text, sex text, birth date, photo_path text, bio text, posts integer, followers integer, following integer, followed boolean, mine boolean, handle text)
language sql stable security definer set search_path = '' as $$
  select p.id, p.name, p.kind, coalesce(p.breed, ''), coalesce(p.sex, ''), p.birth, p.photo_path, coalesce(b.bio, ''),
         (select count(*)::integer from public.feed_posts f where f.pet = p.id and private.feed_seen(f.user_id, f.pet, f.aud)),
         (select count(*)::integer from public.feed_follows w where w.pet = p.id),
         (select count(*)::integer from public.feed_follows w where w.user_id = p.owner_id),
         exists (select 1 from public.feed_follows w where w.pet = p.id and w.user_id = auth.uid()), p.owner_id = auth.uid(), coalesce(h.handle, '')
    from public.pets p left join public.feed_bios b on b.pet = p.id left join public.feed_names h on h.pet = p.id
   where p.id = p_pet and private.feed_open(p.id)
$$;

-- the newest 30 comments, oldest first, each followed by its answers (the newest 100 of them); the comments before these:
-- p_before = the first one's created_at. reply_name = whom an answer to an answer is for
create or replace function public.feed_comments_of(p_post uuid, p_before timestamptz default null)
returns table (id uuid, pet uuid, pet_name text, pet_kind text, photo_path text, body text, created_at timestamptz, mine boolean, can_drop boolean, handle text, root uuid, reply_name text)
language sql stable security definer set search_path = '' as $$
  with tops as (
    select c.* from public.feed_comments c
     where c.post = p_post and c.root is null and private.feed_sees(p_post) and (p_before is null or c.created_at < p_before) and not private.apart(c.user_id, auth.uid())
     order by c.created_at desc limit 30),
  l as (
    select t.*, t.created_at as top_at from tops t
    union all
    select a.*, t.created_at from tops t cross join lateral (
      select r.* from public.feed_comments r where r.root = t.id and not private.apart(r.user_id, auth.uid()) order by r.created_at desc limit 100) a)
  select c.id, p.id, p.name, p.kind, p.photo_path, c.body, c.created_at, c.user_id = auth.uid(), auth.uid() in (c.user_id, f.user_id), coalesce(h.handle, ''), c.root,
         case when c.reply is distinct from c.root then coalesce((select coalesce('@' || n.handle, q.name) from public.feed_comments o join public.pets q on q.id = o.pet left join public.feed_names n on n.pet = q.id
                where o.id = c.reply and not private.apart(o.user_id, auth.uid())), '') else '' end
    from l c join public.feed_posts f on f.id = c.post join public.pets p on p.id = c.pet left join public.feed_names h on h.pet = c.pet
   order by c.top_at, coalesce(c.root, c.id), c.root is not null, c.created_at
$$;

-- ═════════════════════════ 4. posting, liking, saving, commenting, following ═════════════════════════
-- returns: 'sent' | 'closed' (not my pet) | 'banned' | 'busy' (20 in a day) | 'empty' | 'nofile' (a file did not arrive)
create or replace function public.feed_post(p_id uuid, p_pet uuid, p_body text, p_media jsonb, p_aud text default 'all', p_back text default '') returns text
language plpgsql security definer set search_path = '' as $$
declare txt text := left(btrim(coalesce(p_body, ''), E' \t\r\n'), 2000); md jsonb;
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  if not exists (select 1 from public.pets where id = p_pet and owner_id = auth.uid()) then return 'closed'; end if;
  if exists (select 1 from public.chat_bans where user_id = auth.uid()) then return 'banned'; end if;
  if exists (select 1 from public.feed_posts where id = p_id and user_id = auth.uid()) then return 'sent'; end if;
  if (select count(*) from public.feed_posts where user_id = auth.uid() and created_at > now() - interval '1 day') >= 20 then return 'busy'; end if;
  md := private.feed_media(p_media);
  if md is null then return 'nofile'; end if;
  if p_id is null or (txt = '' and jsonb_array_length(md) = 0) then return 'empty'; end if;
  insert into public.feed_posts (id, user_id, pet, body, media, aud, back) values (p_id, auth.uid(), p_pet, txt, md,
    case when p_aud in ('follow', 'me') then p_aud when coalesce(p_aud, 'all') = 'all' then 'all' else 'me' end, -- an unknown word never shows a post to more people
    case when jsonb_array_length(md) = 0 and lower(p_back) ~ '^([0-7]|#[0-9a-f]{6})$' then lower(p_back) else '' end);
  return 'sent';
end $$;

create or replace function public.feed_drop(p_post uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.feed_posts where id = p_post and user_id = auth.uid();
  return found;
end $$;

-- how many like it now; -1 when the post is gone
create or replace function public.feed_like(p_post uuid, p_on boolean) returns integer
language plpgsql security definer set search_path = '' as $$
begin
  if not private.feed_sees(p_post) then return -1; end if;
  if p_on then insert into public.feed_likes (post, user_id) values (p_post, auth.uid()) on conflict do nothing;
  else delete from public.feed_likes where post = p_post and user_id = auth.uid(); end if;
  return (select count(*) from public.feed_likes where post = p_post);
end $$;
create or replace function public.feed_save(p_post uuid, p_on boolean) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  if p_on and not private.feed_sees(p_post) then return false; end if;
  if p_on then insert into public.feed_saves (post, user_id) values (p_post, auth.uid()) on conflict do nothing;
  else delete from public.feed_saves where post = p_post and user_id = auth.uid(); end if;
  return true;
end $$;

-- p_reply: the comment this one answers. returns: 'sent' | 'closed' (not my pet, or the post is gone) | 'gone' (that comment is) | 'banned' | 'slow' (10 in a minute, 200 in a day) | 'empty'
create or replace function public.feed_comment(p_id uuid, p_post uuid, p_pet uuid, p_body text, p_reply uuid default null) returns text
language plpgsql security definer set search_path = '' as $$
declare txt text := left(btrim(coalesce(p_body, ''), E' \t\r\n'), 500); who uuid; nm text; up public.feed_comments;
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  if p_id is null or txt = '' then return 'empty'; end if;
  select p.name into nm from public.pets p where p.id = p_pet and p.owner_id = auth.uid();
  if nm is null or not private.feed_sees(p_post) then return 'closed'; end if;
  if exists (select 1 from public.chat_bans where user_id = auth.uid()) then return 'banned'; end if;
  if exists (select 1 from public.feed_comments where id = p_id and user_id = auth.uid()) then return 'sent'; end if;
  if (select count(*) from public.feed_comments where user_id = auth.uid() and created_at > now() - interval '1 minute') >= 10
    or (select count(*) from public.feed_comments where user_id = auth.uid() and created_at > now() - interval '1 day') >= 200 then return 'slow'; end if;
  if p_reply is not null then
    select * into up from public.feed_comments c where c.id = p_reply and c.post = p_post;
    if up.id is null or private.apart(up.user_id, auth.uid()) then return 'gone'; end if;
  end if;
  insert into public.feed_comments (id, post, user_id, pet, body, root, reply) values (p_id, p_post, auth.uid(), p_pet, txt, coalesce(up.root, up.id), up.id);
  if up.user_id <> auth.uid() then
    perform private.push(up.user_id, nm || ' хариу бичлээ', left(txt, 140), './#post=' || p_post, 'post-' || p_post);
    perform private.signal(up.user_id, 'feed', jsonb_build_object('what', 'reply', 'pet', nm, 'text', left(txt, 140), 'post', p_post));
  end if;
  select f.user_id into who from public.feed_posts f where f.id = p_post;
  if who <> auth.uid() and who is distinct from up.user_id then                -- one message is enough
    perform private.push(who, nm || ' сэтгэгдэл бичлээ', left(txt, 140), './#post=' || p_post, 'post-' || p_post);
    perform private.signal(who, 'feed', jsonb_build_object('what', 'comment', 'pet', nm, 'text', left(txt, 140), 'post', p_post));
  end if;
  return 'sent';
end $$;
-- mine, or one under my post
create or replace function public.feed_comment_drop(p_id uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.feed_comments c where c.id = p_id and (c.user_id = auth.uid() or exists (select 1 from public.feed_posts f where f.id = c.post and f.user_id = auth.uid()));
  return found;
end $$;

create or replace function public.feed_follow(p_pet uuid, p_on boolean) returns boolean
language plpgsql security definer set search_path = '' as $$
declare who uuid; pn text; me text;
begin
  if not p_on then delete from public.feed_follows where pet = p_pet and user_id = auth.uid(); return true; end if;
  select p.owner_id, p.name into who, pn from public.pets p where p.id = p_pet;
  if who is null or who = auth.uid() or not private.feed_open(p_pet) then return false; end if;
  if (select count(*) from public.feed_follows where user_id = auth.uid()) >= 2000 then return false; end if;
  insert into public.feed_follows (user_id, pet) values (auth.uid(), p_pet) on conflict do nothing;
  if found then
    select p.name into me from public.pets p where p.owner_id = auth.uid() order by p.created_at limit 1;
    perform private.signal(who, 'feed', jsonb_build_object('what', 'follow', 'pet', coalesce(me, ''), 'text', pn, 'id', p_pet));
  end if;
  return true;
end $$;

create or replace function public.feed_bio(p_pet uuid, p_bio text) returns boolean
language plpgsql security definer set search_path = '' as $$
declare txt text := left(btrim(regexp_replace(coalesce(p_bio, ''), '\s+', ' ', 'g')), 160);
begin
  if not exists (select 1 from public.pets where id = p_pet and owner_id = auth.uid()) or exists (select 1 from public.chat_bans where user_id = auth.uid()) then return false; end if;
  if txt = '' then delete from public.feed_bios where pet = p_pet;
  else insert into public.feed_bios (pet, bio) values (p_pet, txt) on conflict (pet) do update set bio = excluded.bio; end if;
  return true;
end $$;

-- the pet's @name. returns: 'ok' | 'bad' (letters, length) | 'taken' | 'closed' (not my pet) | 'banned'
create or replace function public.feed_name(p_pet uuid, p_name text) returns text
language plpgsql security definer set search_path = '' as $$
declare h text := ltrim(lower(btrim(coalesce(p_name, ''))), '@');
begin
  if auth.uid() is null or not exists (select 1 from public.pets where id = p_pet and owner_id = auth.uid()) then return 'closed'; end if;
  if exists (select 1 from public.chat_bans where user_id = auth.uid()) then return 'banned'; end if;
  if h !~ '^[a-z0-9_][a-z0-9_.]{1,28}[a-z0-9_]$' or position('..' in h) > 0 then return 'bad'; end if;
  if h ~ '(zoomie|admin|support|official)' and not public.is_admin() then return 'taken'; end if; -- nobody can look like us
  if exists (select 1 from public.feed_names n where n.handle = h and n.pet <> p_pet) then return 'taken'; end if;
  insert into public.feed_names (pet, handle) values (p_pet, h) on conflict (pet) do update set handle = excluded.handle;
  return 'ok';
exception when unique_violation then return 'taken';                          -- two people at the same moment
end $$;

-- ═════════════════════════ 5. block and report ═════════════════════════
create or replace function public.feed_block(p_pet uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
declare who uuid; nm text;
begin
  select p.owner_id, p.name into who, nm from public.pets p where p.id = p_pet;
  if who is null or who = auth.uid() or not (private.feed_open(p_pet) or exists (select 1 from public.feed_comments c where c.pet = p_pet)) then return false; end if;
  perform private.block_user(who, nm, '');                                     -- a stranger's name is not told
  delete from public.feed_follows w using public.pets p where p.id = w.pet and ((w.user_id = auth.uid() and p.owner_id = who) or (w.user_id = who and p.owner_id = auth.uid()));
  return true;
end $$;

-- a post, or with p_comment that comment. returns: 'sent' | 'closed' | 'busy' (10 reports in a day)
create or replace function public.feed_report(p_post uuid, p_comment uuid, p_reason text, p_note text, p_block boolean) returns text
language plpgsql security definer set search_path = '' as $$
declare f public.feed_posts; c public.feed_comments; who uuid; pt uuid; msgs jsonb; mp text;
begin
  select * into f from public.feed_posts where id = p_post;
  if f.id is null or not private.feed_sees(p_post) then return 'closed'; end if;
  if p_comment is not null then
    select * into c from public.feed_comments where id = p_comment and post = p_post;
    if c.id is null then return 'closed'; end if;
    who := c.user_id; pt := c.pet;
    msgs := jsonb_build_array(jsonb_build_object('me', false, 'kind', 'text', 'text', c.body, 'deleted', false, 'at', c.created_at, 'post', p_post, 'comment', c.id));
  else
    who := f.user_id; pt := f.pet;
    select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('me', false, 'kind', coalesce(x.m->>'kind', 'text'), 'text', case when x.i = 1 then f.body else '' end, 'feed', case when jsonb_typeof(x.m) = 'object' then x.m - 'thumb' end, 'deleted', false, 'at', f.created_at, 'post', p_post)) order by x.i)
      into msgs from (select m, i from jsonb_array_elements(case when f.media = '[]' then '[null]'::jsonb else f.media end) with ordinality e(m, i)) x;
  end if;
  if who = auth.uid() then return 'closed'; end if;
  if (select count(*) from public.chat_reports where reporter = auth.uid() and created_at > now() - interval '1 day') >= 10 then return 'busy'; end if;
  select p.name into mp from public.pets p where p.owner_id = auth.uid() order by p.created_at limit 1;
  insert into public.chat_reports (reporter, reported, reporter_pet, reporter_name, reported_pet, reported_name, reason, note, messages)
  select auth.uid(), who, coalesce(mp, ''), coalesce((select split_part(name, ' ', 1) from public.profiles where id = auth.uid()), ''), p.name, coalesce((select split_part(name, ' ', 1) from public.profiles where id = who), ''),
         case when p_reason in ('rude', 'spam', 'fraud', 'sexual') then p_reason else 'other' end, left(btrim(coalesce(p_note, '')), 500), msgs
    from public.pets p where p.id = pt;
  if p_block then perform public.feed_block(pt); end if;
  return 'sent';
end $$;

-- the admin takes a reported post or comment down
create or replace function public.admin_feed_drop(p_post uuid, p_comment uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'admins only'; end if;
  if p_comment is not null then delete from public.feed_comments where id = p_comment;
  else delete from public.feed_posts where id = p_post; end if;
  return found;
end $$;

-- ═════════════════════════ 6. who may call what ═════════════════════════
do $$
declare f record;
begin
  for f in select p.oid::regprocedure as sig, n.nspname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where (n.nspname = 'private' and p.proname in ('feed_reported', 'feed_media', 'on_feed_gone', 'apart', 'feed_open', 'feed_seen', 'feed_sees'))
               or (n.nspname = 'public' and p.proname in ('feed', 'feed_find', 'feed_pet', 'feed_comments_of', 'feed_post', 'feed_drop', 'feed_like', 'feed_save', 'feed_comment', 'feed_comment_drop', 'feed_follow', 'feed_bio', 'feed_name',
                   'feed_block', 'feed_report', 'feed_file_mine', 'my_feed_trash', 'admin_feed_trash', 'admin_feed_drop')) loop
    execute format('revoke execute on function %s from public, anon, authenticated', f.sig);
    if f.nspname = 'public' then execute format('grant execute on function %s to authenticated', f.sig); end if;
  end loop;
end $$;
notify pgrst, 'reload schema';
