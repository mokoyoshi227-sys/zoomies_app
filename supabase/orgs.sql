-- Zoomies: organisations (vet clinics and shelters) sign up in the app and run their own page there.
-- Run AFTER features.sql, featured.sql and maps.sql: Supabase → SQL Editor → paste this whole file → Run.
-- Safe to run more than once. Nothing already registered is changed.
--
-- How it works
--   * Someone with a Zoomies account applies from the app (org_apply). The application waits for the admin.
--   * The admin approves it (admin_org_decide): a clinic or shelter page is made, or an existing one is handed over,
--     and the account becomes its staff. Declining gives a reason; the applicant can correct it and send it again.
--   * Staff edit only their own page, vets, animals, appointments and adoption requests. They can never approve or
--     re-open themselves, change the order in the list, or feature themselves ("Онцлох").
--   * The admin sees and edits everything, as before, and can close an organisation (its page leaves the app).
--   * Each clinic, vet, shelter and animal remembers whether the admin or the organisation saved it last, and when.

-- ═════════════════════════ 1. applications ═════════════════════════
create table if not exists public.organizations (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null unique references auth.users (id) on delete cascade,        -- one organisation per account
  kind        text not null check (kind in ('clinic', 'shelter')),
  name        text not null check (char_length(name) between 2 and 80),
  reg_no      text check (reg_no ~ '^[0-9]{7}$'),                                      -- a company's number; never a person's
  phone       text not null check (phone ~ '^[0-9 ]{8,9}$'),
  contact     text not null check (char_length(contact) between 2 and 60),             -- who to call
  district    text check (char_length(district) <= 60),
  address     text not null check (char_length(address) between 3 and 200),
  description text not null default '' check (char_length(description) <= 800),
  lat         double precision check (lat between -90 and 90),
  lng         double precision check (lng between -180 and 180),
  photo       text check (char_length(photo) <= 500),
  status      text not null default 'pending' check (status in ('pending', 'approved', 'declined', 'blocked')),
  note        text check (char_length(note) <= 300),                                   -- the admin's reason, shown to the applicant
  clinic_id   uuid unique references public.clinics (id) on delete set null,
  shelter_id  uuid unique references public.shelters (id) on delete set null,
  own_page    boolean not null default false,                                          -- the page was made by approving this application
  decided_at  timestamptz,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
drop trigger if exists organizations_touch on public.organizations;
create trigger organizations_touch before update on public.organizations for each row execute function public.touch_updated_at();
alter table public.organizations enable row level security;
drop policy if exists "organizations: own or admin reads" on public.organizations;
create policy "organizations: own or admin reads" on public.organizations for select to authenticated
  using (user_id = (select auth.uid()) or public.is_admin());
-- no insert / update / delete policies: only the functions below write here
revoke insert, update, delete on public.organizations from anon, authenticated;
grant select on public.organizations to anon, authenticated;       -- signed-out visitors get no rows (no policy for them)

-- ═════════════════════════ 2. clinic staff (shelter staff already exist in features.sql) ═════════════════════════
create table if not exists public.clinic_staff (
  user_id    uuid primary key references auth.users (id) on delete cascade,             -- one clinic per account
  clinic_id  uuid not null references public.clinics (id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.clinic_staff enable row level security;          -- no policies: read through the function below

create or replace function public.is_clinic_staff(p_clinic uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.clinic_staff where user_id = auth.uid() and clinic_id = p_clinic)
$$;
revoke execute on function public.is_clinic_staff(uuid) from public, anon;
grant  execute on function public.is_clinic_staff(uuid) to authenticated;

drop policy if exists "clinics: staff edits own" on public.clinics;
create policy "clinics: staff edits own" on public.clinics for update to authenticated
  using (public.is_clinic_staff(id)) with check (public.is_clinic_staff(id));
drop policy if exists "vets: clinic staff adds"    on public.vets;
drop policy if exists "vets: clinic staff edits"   on public.vets;
drop policy if exists "vets: clinic staff deletes" on public.vets;
create policy "vets: clinic staff adds"    on public.vets for insert to authenticated with check (public.is_clinic_staff(clinic_id));
create policy "vets: clinic staff edits"   on public.vets for update to authenticated
  using (public.is_clinic_staff(clinic_id)) with check (public.is_clinic_staff(clinic_id));
create policy "vets: clinic staff deletes" on public.vets for delete to authenticated using (public.is_clinic_staff(clinic_id));

drop policy if exists "appointments: clinic staff reads" on public.appointments;
create policy "appointments: clinic staff reads" on public.appointments for select to authenticated using (public.is_clinic_staff(clinic_id));

-- staff answer an appointment here, so nothing but its status and note can change
create or replace function public.org_set_appointment(p_id uuid, p_status text, p_note text default null) returns boolean
language plpgsql security definer set search_path = '' as $$
declare a public.appointments;
begin
  select * into a from public.appointments where id = p_id for update;
  if not found or not public.is_clinic_staff(a.clinic_id) then raise exception 'not your clinic'; end if;
  if not ((a.status = 'requested' and p_status in ('confirmed', 'cancelled')) or (a.status = 'confirmed' and p_status in ('done', 'cancelled'))) then
    raise exception 'status changed';
  end if;
  update public.appointments set status = p_status, note = coalesce(left(nullif(trim(p_note), ''), 300), note) where id = p_id;
  return true;
end $$;
revoke execute on function public.org_set_appointment(uuid, text, text) from public, anon;
grant  execute on function public.org_set_appointment(uuid, text, text) to authenticated;

-- ═════════════════════════ 3. what staff cannot change, and who saved last ═════════════════════════
alter table public.clinics   add column if not exists edited_by text check (edited_by in ('admin', 'org'));
alter table public.clinics   add column if not exists edited_at timestamptz;
alter table public.vets      add column if not exists edited_by text check (edited_by in ('admin', 'org'));
alter table public.vets      add column if not exists edited_at timestamptz;
alter table public.shelters  add column if not exists edited_by text check (edited_by in ('admin', 'org'));
alter table public.shelters  add column if not exists edited_at timestamptz;
alter table public.adoptions add column if not exists edited_by text check (edited_by in ('admin', 'org'));
alter table public.adoptions add column if not exists edited_at timestamptz;

-- current_user is 'authenticated' only for a change that comes straight from an app;
-- the SQL Editor and the functions in this file run as the owner and are left alone
create or replace function public.org_edit_guard() returns trigger
language plpgsql set search_path = '' as $$
declare adm boolean;
begin
  if current_user <> 'authenticated' then return new; end if;
  adm := public.is_admin();
  if not adm and tg_op = 'UPDATE' then
    new.id := old.id; new.created_at := old.created_at; new.sort := old.sort;
    if tg_table_name in ('clinics', 'shelters') then new.active := old.active; end if;    -- only the admin opens or closes a page
  end if;
  new.edited_by := case when adm then 'admin' else 'org' end;
  new.edited_at := now();
  return new;
end $$;
do $$
declare t text;
begin
  foreach t in array array['clinics', 'vets', 'shelters', 'adoptions'] loop
    execute format('drop trigger if exists org_edit_guard on public.%I', t);
    execute format('create trigger org_edit_guard before insert or update on public.%I for each row execute function public.org_edit_guard()', t);
  end loop;
end $$;

-- ═════════════════════════ 4. applying ═════════════════════════
create or replace function public.org_apply(p_kind text, p_name text, p_reg_no text, p_phone text, p_contact text, p_district text,
  p_address text, p_description text, p_lat double precision default null, p_lng double precision default null)
returns public.organizations
language plpgsql security definer set search_path = '' as $$
declare o public.organizations; a record;
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  select * into o from public.organizations where user_id = auth.uid() for update;
  if found and o.status not in ('pending', 'declined') then raise exception 'already decided'; end if;
  if p_kind = 'clinic' and coalesce(trim(p_reg_no), '') = '' then raise exception 'reg_no needed'; end if;
  insert into public.organizations as t (user_id, kind, name, reg_no, phone, contact, district, address, description, lat, lng)
  values (auth.uid(), p_kind, trim(p_name), nullif(trim(p_reg_no), ''), trim(p_phone), trim(p_contact), nullif(trim(p_district), ''),
          trim(p_address), coalesce(trim(p_description), ''), p_lat, p_lng)
  on conflict (user_id) do update set kind = excluded.kind, name = excluded.name, reg_no = excluded.reg_no, phone = excluded.phone,
    contact = excluded.contact, district = excluded.district, address = excluded.address, description = excluded.description,
    lat = excluded.lat, lng = excluded.lng, status = 'pending', note = null, decided_at = null
  returning * into o;
  for a in select user_id from public.admins loop
    perform private.push(a.user_id, 'Байгууллагын шинэ хүсэлт', o.name, './admin/', 'org-' || o.id);
  end loop;
  return o;
end $$;

-- the logo or photo on the application: only a file the applicant uploaded into their own folder (or none)
create or replace function public.org_set_photo(p_photo text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if p_photo is not null and p_photo !~ ('^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/catalog/orgs/' || auth.uid()::text || '/[A-Za-z0-9._-]+$') then raise exception 'not your file'; end if;
  update public.organizations set photo = p_photo where user_id = auth.uid() and status in ('pending', 'declined');
end $$;
revoke execute on function public.org_apply(text, text, text, text, text, text, text, text, double precision, double precision), public.org_set_photo(text) from public, anon;
grant  execute on function public.org_apply(text, text, text, text, text, text, text, text, double precision, double precision), public.org_set_photo(text) to authenticated;

-- ═════════════════════════ 5. the admin's decision ═════════════════════════
-- p_action: approve (also re-opens a closed one) | decline | block.  p_place: an existing clinic or shelter to hand over; empty = make a new page
create or replace function public.admin_org_decide(p_id uuid, p_action text, p_note text default null, p_place uuid default null)
returns public.organizations
language plpgsql security definer set search_path = '' as $$
declare o public.organizations; place uuid; made boolean := false;
begin
  if not public.is_admin() then raise exception 'admins only'; end if;
  select * into o from public.organizations where id = p_id for update;
  if not found then raise exception 'not found'; end if;

  if p_action = 'approve' then
    if o.kind = 'clinic' then
      if exists (select 1 from public.clinic_staff s where s.user_id = o.user_id and s.clinic_id is distinct from o.clinic_id) then raise exception 'already staff'; end if;
      place := coalesce(o.clinic_id, p_place);
      if place is null then
        insert into public.clinics (name, phone, district, address, description, lat, lng, photo, sort)
        values (o.name, o.phone, o.district, o.address, o.description, o.lat, o.lng, o.photo, (select coalesce(max(sort), 0) + 1 from public.clinics))
        returning id into place;
        made := true;
      else
        if exists (select 1 from public.organizations x where x.clinic_id = place and x.id <> o.id) then raise exception 'place taken'; end if;
        update public.clinics set active = true where id = place;
        if not found then raise exception 'not found'; end if;
      end if;
      insert into public.clinic_staff (user_id, clinic_id) values (o.user_id, place) on conflict (user_id) do nothing;
      update public.organizations set clinic_id = place where id = o.id;
    else
      if exists (select 1 from public.shelter_staff s where s.user_id = o.user_id and s.shelter_id is distinct from coalesce(o.shelter_id, p_place)) then raise exception 'already staff'; end if;
      place := coalesce(o.shelter_id, p_place);
      if place is null then
        insert into public.shelters (name, phone, district, address, description, lat, lng, photo, sort)
        values (o.name, o.phone, o.district, o.address, o.description, o.lat, o.lng, o.photo, (select coalesce(max(sort), 0) + 1 from public.shelters))
        returning id into place;
        made := true;
      else
        if exists (select 1 from public.organizations x where x.shelter_id = place and x.id <> o.id) then raise exception 'place taken'; end if;
        update public.shelters set active = true where id = place;
        if not found then raise exception 'not found'; end if;
      end if;
      insert into public.shelter_staff (user_id, shelter_id) values (o.user_id, place) on conflict (user_id) do nothing;
      update public.organizations set shelter_id = place where id = o.id;
    end if;
    update public.organizations set status = 'approved', note = null, own_page = own_page or made, decided_at = now() where id = o.id returning * into o;
    perform private.push(o.user_id, 'Байгууллага баталгаажлаа', o.name || ' · Одоо апп-аасаа мэдээллээ удирдаарай.', './', 'org-' || o.id);

  elsif p_action = 'decline' then
    if o.status <> 'pending' then raise exception 'already decided'; end if;
    update public.organizations set status = 'declined', note = left(nullif(trim(p_note), ''), 300), decided_at = now() where id = o.id returning * into o;
    perform private.push(o.user_id, 'Байгууллагын хүсэлт буцаагдлаа', coalesce(o.note, 'Мэдээллээ шалгаад дахин илгээнэ үү.'), './', 'org-' || o.id);

  elsif p_action = 'block' then
    if o.status <> 'approved' then raise exception 'already decided'; end if;
    delete from public.clinic_staff  where user_id = o.user_id and clinic_id = o.clinic_id;
    delete from public.shelter_staff where user_id = o.user_id and shelter_id = o.shelter_id;
    update public.clinics  set active = false where id = o.clinic_id;
    update public.shelters set active = false where id = o.shelter_id;
    update public.organizations set status = 'blocked', note = left(nullif(trim(p_note), ''), 300), decided_at = now() where id = o.id returning * into o;
    perform private.push(o.user_id, 'Байгууллагын хуудас түр хаагдлаа', coalesce(o.note, o.name), './', 'org-' || o.id);
  else
    raise exception 'unknown action';
  end if;
  return o;
end $$;
revoke execute on function public.admin_org_decide(uuid, text, text, uuid) from public, anon;
grant  execute on function public.admin_org_decide(uuid, text, text, uuid) to authenticated;

-- an organisation that deletes its account: the page made for it leaves the app (the admin can still see and re-open it)
create or replace function public.org_gone() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if old.own_page then
    update public.clinics  set active = false where id = old.clinic_id;
    update public.shelters set active = false where id = old.shelter_id;
  end if;
  return null;
end $$;
revoke execute on function public.org_gone() from public, anon, authenticated;
drop trigger if exists org_gone on public.organizations;
create trigger org_gone after delete on public.organizations for each row execute function public.org_gone();

-- ═════════════════════════ 6. photos: each organisation has its own folder, catalog/orgs/<account>/ ═════════════════════════
create or replace function public.org_can_upload() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.organizations where user_id = auth.uid() and status <> 'blocked')
$$;
revoke execute on function public.org_can_upload() from public, anon;
grant  execute on function public.org_can_upload() to authenticated;
drop policy if exists "catalog photos: organisation uploads" on storage.objects;
drop policy if exists "catalog photos: organisation lists"   on storage.objects;
drop policy if exists "catalog photos: organisation deletes" on storage.objects;
create policy "catalog photos: organisation uploads" on storage.objects for insert to authenticated
  with check (bucket_id = 'catalog' and (storage.foldername(name))[1] = 'orgs' and (storage.foldername(name))[2] = (select auth.uid())::text and public.org_can_upload());
create policy "catalog photos: organisation lists" on storage.objects for select to authenticated
  using (bucket_id = 'catalog' and (storage.foldername(name))[1] = 'orgs' and (storage.foldername(name))[2] = (select auth.uid())::text);
create policy "catalog photos: organisation deletes" on storage.objects for delete to authenticated
  using (bucket_id = 'catalog' and (storage.foldername(name))[1] = 'orgs' and (storage.foldername(name))[2] = (select auth.uid())::text);

-- ═════════════════════════ 7. a new booking reaches the clinic; live updates ═════════════════════════
create or replace function private.on_new_appointment() returns trigger
language plpgsql security definer set search_path = '' as $$
declare s record;
begin
  for s in select user_id from public.clinic_staff where clinic_id = new.clinic_id loop
    perform private.push(s.user_id, 'Шинэ цаг захиалга', new.pet_name || ' · ' || to_char(new.day, 'MM.DD') || ' ' || to_char(new.at, 'HH24:MI'), './', 'appt-new-' || new.id);
  end loop;
  return null;
end $$;
drop trigger if exists push_new_appointment on public.appointments;
create trigger push_new_appointment after insert on public.appointments for each row execute function private.on_new_appointment();

do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'organizations') then
    alter publication supabase_realtime add table public.organizations;
  end if;
end $$;
