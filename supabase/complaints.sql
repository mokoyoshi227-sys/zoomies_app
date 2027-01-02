-- Zoomies: a complaint about a vet or a clinic, when a pet died, was hurt or was treated wrongly.
-- Run AFTER orgs.sql and ratings.sql: Supabase → SQL Editor → paste this whole file → Run.
-- Safe to run more than once. Complaints already sent are kept.
--
-- How it works
--   * Someone signed in writes to a clinic, or about one of its vets: what happened, when, to which pet, with up to 4 photos.
--   * It is never public. Only three see it: who wrote it, that clinic's own account (if it has one) and the admin.
--   * The clinic answers in the app. It can never delete, hide or close a complaint, and removing the vet or the page does not
--     remove it: the names are kept as they were.
--   * It is closed by who wrote it (solved, or taken back) or by the admin (solved, or not upheld, with a reason).
--   * At most 3 a day from one account, and nobody writes to their own clinic.
--   * Deleting the account deletes its complaints and, through complaint_trash, their photos.

-- ═════════════════════════ 1. complaints ═════════════════════════
create table if not exists public.complaints (
  id          uuid primary key,                                              -- made by the phone, so that sending twice saves one
  number      bigint generated always as identity (start with 101) unique,
  user_id     uuid not null references auth.users (id) on delete cascade,
  clinic_id   uuid references public.clinics (id) on delete set null,
  vet_id      uuid references public.vets (id) on delete set null,
  clinic_name text not null default '',
  vet_name    text not null default '',
  pet_name    text not null check (char_length(pet_name) between 1 and 24),
  pet_kind    text,
  customer    text not null,
  phone       text not null check (phone ~ '^[0-9 +]{8,15}$'),
  what        text not null check (what in ('death', 'injury', 'care', 'other')),
  day         date,                                                          -- empty = longer ago
  body        text not null check (char_length(body) between 20 and 2000),
  photos      text[] not null default '{}' check (cardinality(photos) <= 4),
  status      text not null default 'new' check (status in ('new', 'checking', 'answered', 'solved', 'declined', 'withdrawn')),
  reply       text check (char_length(reply) <= 1500),                       -- the clinic's answer
  reply_at    timestamptz,
  note        text check (char_length(note) <= 600),                         -- the admin's words, seen by both sides
  note_at     timestamptz,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index if not exists complaints_user_idx   on public.complaints (user_id, created_at desc);
create index if not exists complaints_clinic_idx on public.complaints (clinic_id, created_at desc);
drop trigger if exists complaints_touch on public.complaints;
create trigger complaints_touch before update on public.complaints for each row execute function public.touch_updated_at();

alter table public.complaints enable row level security;
revoke all on public.complaints from anon, authenticated;
-- written and read only through the functions below. These few columns are open to the same three, for live updates:
grant select (id, clinic_id, status, updated_at) on public.complaints to authenticated;
drop policy if exists "complaints: writer, clinic, admin" on public.complaints;
create policy "complaints: writer, clinic, admin" on public.complaints for select to authenticated
  using (user_id = (select auth.uid()) or public.is_admin() or (status <> 'withdrawn' and public.is_clinic_staff(clinic_id)));

-- ═════════════════════════ 2. photos: a closed bucket, one folder for each account ═════════════════════════
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('complaints', 'complaints', false, 6291456, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

create table if not exists public.complaint_trash (path text primary key, created_at timestamptz not null default now());
alter table public.complaint_trash enable row level security;
revoke all on public.complaint_trash from anon, authenticated;

create or replace function private.on_complaint_gone() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.complaint_trash (path) select unnest(old.photos) on conflict do nothing;
  return null;
end $$;
revoke execute on function private.on_complaint_gone() from public, anon, authenticated;
drop trigger if exists complaint_gone on public.complaints;
create trigger complaint_gone after delete on public.complaints for each row execute function private.on_complaint_gone();

-- may I open this photo? mine, or in a complaint I can read
create or replace function public.complaint_file(p_name text) returns boolean
language sql stable security definer set search_path = '' as $$
  select split_part(p_name, '/', 1) = auth.uid()::text
      or exists (select 1 from public.complaints c where p_name = any (c.photos)
                   and (public.is_admin() or (c.status <> 'withdrawn' and public.is_clinic_staff(c.clinic_id))))
      or (public.is_admin() and exists (select 1 from public.complaint_trash t where t.path = p_name))
$$;
-- may I delete it? never while a complaint holds it
create or replace function public.complaint_file_drop(p_name text) returns boolean
language sql stable security definer set search_path = '' as $$
  select not exists (select 1 from public.complaints c where p_name = any (c.photos))
     and (split_part(p_name, '/', 1) = auth.uid()::text or (public.is_admin() and exists (select 1 from public.complaint_trash t where t.path = p_name)))
$$;
revoke execute on function public.complaint_file(text), public.complaint_file_drop(text) from public, anon;
grant  execute on function public.complaint_file(text), public.complaint_file_drop(text) to authenticated;
drop policy if exists "complaint photos: add"    on storage.objects;
drop policy if exists "complaint photos: open"   on storage.objects;
drop policy if exists "complaint photos: delete" on storage.objects;
create policy "complaint photos: add" on storage.objects for insert to authenticated
  with check (bucket_id = 'complaints' and (storage.foldername(name))[1] = (select auth.uid())::text and name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(jpg|png|webp)$');
create policy "complaint photos: open" on storage.objects for select to authenticated
  using (bucket_id = 'complaints' and public.complaint_file(name));
create policy "complaint photos: delete" on storage.objects for delete to authenticated
  using (bucket_id = 'complaints' and public.complaint_file_drop(name));

-- ═════════════════════════ 3. writing one ═════════════════════════
-- p_kind: 'clinic' | 'vet'.  p_pet: one of my pets, or empty with its name (a pet that is gone may be gone from the app too)
-- returns: 'sent' | 'busy' (3 in a day)
create or replace function public.complain(p_id uuid, p_kind text, p_place uuid, p_pet uuid, p_pet_name text, p_what text, p_day date, p_body text, p_phone text, p_photos text[] default '{}')
returns text language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid(); v public.vets; c public.clinics; p public.pets; who public.profiles;
  files text[] := coalesce(p_photos, '{}'); s record;
begin
  if me is null then raise exception 'sign in first'; end if;
  if exists (select 1 from public.complaints where id = p_id and user_id = me) then return 'sent'; end if;
  perform pg_advisory_xact_lock(hashtext('complain' || me::text));
  if (select count(*) from public.complaints where user_id = me and created_at > now() - interval '1 day') >= 3 then return 'busy'; end if;

  if p_kind = 'vet' then
    select * into v from public.vets where id = p_place and active;
    if not found then raise exception 'not found'; end if;
    select * into c from public.clinics where id = v.clinic_id;
  elsif p_kind = 'clinic' then
    select * into c from public.clinics where id = p_place and active;
    if not found then raise exception 'not found'; end if;
  else
    raise exception 'not found';
  end if;
  if exists (select 1 from private.my_places() o where (o.kind = 'vet' and o.id = v.id) or (o.kind = 'clinic' and o.id = c.id)) then raise exception 'own page'; end if;

  if p_pet is not null then
    select * into p from public.pets where id = p_pet and owner_id = me;
    if not found then raise exception 'not your pet'; end if;
  end if;
  if p_day > current_date + 1 or p_day < current_date - 3650 then raise exception 'wrong day'; end if;
  if cardinality(files) > 4 or (select count(distinct x) from unnest(files) x) <> cardinality(files)
     or exists (select 1 from unnest(files) x where x is null or split_part(x, '/', 1) <> me::text
                  or not exists (select 1 from storage.objects o where o.bucket_id = 'complaints' and o.name = x)
                  or exists (select 1 from public.complaints k where x = any (k.photos))) then
    raise exception 'wrong photo';
  end if;
  select * into who from public.profiles where id = me;

  insert into public.complaints (id, user_id, clinic_id, vet_id, clinic_name, vet_name, pet_name, pet_kind, customer, phone, what, day, body, photos)
  values (p_id, me, c.id, v.id, coalesce(c.name, ''), coalesce(v.name, ''), coalesce(p.name, left(btrim(p_pet_name), 24)), p.kind,
          coalesce(nullif(btrim(who.name), ''), '—'), btrim(p_phone), p_what, p_day, btrim(p_body), files);

  for s in select user_id from public.clinic_staff where clinic_id = c.id loop
    perform private.push(s.user_id, 'Шинэ гомдол ирлээ', 'Апп-аа нээж уншаад хариулна уу.', './', 'complaint-' || p_id);
  end loop;
  for s in select user_id from public.admins loop
    perform private.push(s.user_id, 'Эмнэлгийн тухай шинэ гомдол', coalesce(v.name || ' · ', '') || coalesce(c.name, ''), './admin/', 'complaint-' || p_id);
  end loop;
  return 'sent';
end $$;

-- ═════════════════════════ 4. reading ═════════════════════════
-- mine; "reached" = the clinic has an account here and sees it too
create or replace function public.my_complaints()
returns table (id uuid, number bigint, clinic_id uuid, vet_id uuid, clinic_name text, vet_name text, pet_name text, pet_kind text, phone text, what text, day date,
  body text, photos text[], status text, reply text, reply_at timestamptz, note text, note_at timestamptz, created_at timestamptz, reached boolean)
language sql stable security definer set search_path = '' as $$
  select c.id, c.number, c.clinic_id, c.vet_id, c.clinic_name, c.vet_name, c.pet_name, c.pet_kind, c.phone, c.what, c.day, c.body, c.photos, c.status,
         c.reply, c.reply_at, c.note, c.note_at, c.created_at, exists (select 1 from public.clinic_staff s where s.clinic_id = c.clinic_id)
  from public.complaints c where c.user_id = auth.uid() order by c.created_at desc limit 100
$$;

-- about my clinic and its vets; one taken back is not shown any more
create or replace function public.clinic_complaints()
returns table (id uuid, number bigint, vet_name text, pet_name text, pet_kind text, customer text, phone text, what text, day date,
  body text, photos text[], status text, reply text, reply_at timestamptz, note text, note_at timestamptz, created_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select c.id, c.number, c.vet_name, c.pet_name, c.pet_kind, c.customer, c.phone, c.what, c.day, c.body, c.photos, c.status, c.reply, c.reply_at, c.note, c.note_at, c.created_at
  from public.complaints c where c.status <> 'withdrawn' and public.is_clinic_staff(c.clinic_id) order by c.created_at desc limit 200
$$;

-- everything, for the admin; "booked" = this person has booked at that clinic through the app, "times" = complaints about the clinic so far
create or replace function public.admin_complaints()
returns table (id uuid, number bigint, clinic_id uuid, vet_id uuid, clinic_name text, vet_name text, pet_name text, pet_kind text, customer text, phone text, what text, day date,
  body text, photos text[], status text, reply text, reply_at timestamptz, note text, note_at timestamptz, created_at timestamptz, reached boolean, booked boolean, times integer)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'admins only'; end if;
  return query
    select c.id, c.number, c.clinic_id, c.vet_id, c.clinic_name, c.vet_name, c.pet_name, c.pet_kind, c.customer, c.phone, c.what, c.day, c.body, c.photos, c.status,
           c.reply, c.reply_at, c.note, c.note_at, c.created_at,
           exists (select 1 from public.clinic_staff s where s.clinic_id = c.clinic_id),
           exists (select 1 from public.appointments a where a.user_id = c.user_id and a.clinic_id = c.clinic_id),
           (select count(*)::integer from public.complaints x where x.clinic_id = c.clinic_id and x.status <> 'withdrawn')
    from public.complaints c order by c.created_at desc limit 300;
end $$;

-- ═════════════════════════ 5. answering and closing ═════════════════════════
create or replace function public.answer_complaint(p_id uuid, p_text text) returns void
language plpgsql security definer set search_path = '' as $$
declare c public.complaints;
begin
  select * into c from public.complaints where id = p_id for update;
  if not found or c.status = 'withdrawn' or not public.is_clinic_staff(c.clinic_id) then raise exception 'not your clinic'; end if;
  if c.status not in ('new', 'checking', 'answered') then raise exception 'closed'; end if;
  if char_length(btrim(coalesce(p_text, ''))) < 5 then raise exception 'too short'; end if;
  update public.complaints set reply = left(btrim(p_text), 1500), reply_at = now(), status = 'answered' where id = p_id;
  perform private.push(c.user_id, 'Гомдолд тань хариу ирлээ', c.clinic_name, './', 'complaint-' || p_id);
end $$;

-- who wrote it: 'solved' or 'withdrawn'
create or replace function public.close_complaint(p_id uuid, p_status text) returns void
language plpgsql security definer set search_path = '' as $$
declare c public.complaints; s record;
begin
  select * into c from public.complaints where id = p_id and user_id = auth.uid() for update;
  if not found then raise exception 'not found'; end if;
  if p_status is null or p_status not in ('solved', 'withdrawn') then raise exception 'unknown status'; end if;
  if c.status not in ('new', 'checking', 'answered') then raise exception 'closed'; end if;
  update public.complaints set status = p_status where id = p_id;
  if p_status = 'solved' then
    for s in select user_id from public.clinic_staff where clinic_id = c.clinic_id loop
      perform private.push(s.user_id, 'Гомдол шийдвэрлэгдлээ', '№' || c.number || ' · ' || c.pet_name, './', 'complaint-' || p_id);
    end loop;
  end if;
end $$;

-- the admin: 'checking' | 'solved' | 'declined' (needs a reason); 'delete' takes a closed one away for good
create or replace function public.admin_complaint_set(p_id uuid, p_status text, p_note text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare c public.complaints; s record; words text := left(nullif(btrim(p_note), ''), 600); t text;
begin
  if not public.is_admin() then raise exception 'admins only'; end if;
  select * into c from public.complaints where id = p_id for update;
  if not found then raise exception 'not found'; end if;
  if p_status = 'delete' then
    if c.status in ('new', 'checking', 'answered') then raise exception 'still open'; end if;
    delete from public.complaints where id = p_id;
    return;
  end if;
  if p_status is null or p_status not in ('checking', 'solved', 'declined') then raise exception 'unknown status'; end if;
  if c.status = 'withdrawn' then raise exception 'closed'; end if;
  if p_status = 'declined' and words is null then raise exception 'reason needed'; end if;
  update public.complaints set status = p_status, note = coalesce(words, note), note_at = case when words is null then note_at else now() end where id = p_id;
  t := case p_status when 'checking' then 'Гомдлыг тань шалгаж байна' when 'solved' then 'Гомдол шийдвэрлэгдлээ' else 'Гомдол хаагдлаа' end;
  perform private.push(c.user_id, t, coalesce(words, c.clinic_name), './', 'complaint-' || p_id);
  if p_status <> 'checking' or words is not null then
    for s in select user_id from public.clinic_staff where clinic_id = c.clinic_id loop
      perform private.push(s.user_id, case p_status when 'checking' then 'Гомдлын тухай админы мэдэгдэл' else t end, coalesce(words, '№' || c.number || ' · ' || c.pet_name), './', 'complaint-' || p_id);
    end loop;
  end if;
end $$;

-- photos of complaints that are gone, for the admin panel to delete
create or replace function public.admin_complaint_trash() returns setof text
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then return; end if;
  delete from public.complaint_trash t where not exists (select 1 from storage.objects o where o.bucket_id = 'complaints' and o.name = t.path);
  return query select t.path from public.complaint_trash t limit 200;
end $$;

revoke execute on function public.complain(uuid, text, uuid, uuid, text, text, date, text, text, text[]), public.my_complaints(), public.clinic_complaints(), public.admin_complaints(),
  public.answer_complaint(uuid, text), public.close_complaint(uuid, text), public.admin_complaint_set(uuid, text, text), public.admin_complaint_trash() from public, anon;
grant  execute on function public.complain(uuid, text, uuid, uuid, text, text, date, text, text, text[]), public.my_complaints(), public.clinic_complaints(), public.admin_complaints(),
  public.answer_complaint(uuid, text), public.close_complaint(uuid, text), public.admin_complaint_set(uuid, text, text), public.admin_complaint_trash() to authenticated;

do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'complaints') then
    alter publication supabase_realtime add table public.complaints;
  end if;
end $$;

notify pgrst, 'reload schema';
