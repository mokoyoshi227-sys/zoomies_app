-- Zoomies: working days and hours for clinics and shelters, and bookings that can never overlap.
-- Run AFTER orgs.sql: Supabase → SQL Editor → paste this whole file → Run.
-- Safe to run more than once. Bookings already made are kept.
--
-- How it works
--   * week: seven entries, Monday first. ["09:00","18:00"] = open between these times, null = day off.
--     A page whose week is not set works as before: every day, from open_time to close_time.
--   * Every booking has a length in minutes (the clinic's usual visit, until the clinic makes it longer).
--   * clinic_blocks: time the clinic takes out itself: a booking made by phone, a break, a vet's day off.
--   * Two bookings, or a booking and a block, of the same vet can never share a minute. A booking or a block
--     without a vet takes the whole clinic. The database checks this one booking at a time for each clinic and
--     day, so two people pressing at the same moment cannot both get through.

-- ═════════════════════════ 1. working days and hours ═════════════════════════
create or replace function public.week_ok(w jsonb) returns boolean
language plpgsql immutable set search_path = '' as $$
declare d jsonb;
begin
  if w is null then return true; end if;
  if jsonb_typeof(w) <> 'array' or jsonb_array_length(w) <> 7 then return false; end if;
  for d in select x from jsonb_array_elements(w) x loop
    if jsonb_typeof(d) = 'null' then continue; end if;
    if jsonb_typeof(d) <> 'array' or jsonb_array_length(d) <> 2 then return false; end if;
    if coalesce(d ->> 0, '') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' then return false; end if;
    if coalesce(d ->> 1, '') !~ '^(([01][0-9]|2[0-3]):[0-5][0-9]|24:00)$' then return false; end if;
    if (d ->> 0)::time >= (d ->> 1)::time then return false; end if;
  end loop;
  return true;
end $$;

alter table public.clinics  add column if not exists week  jsonb;
alter table public.shelters add column if not exists week  jsonb;
alter table public.shelters add column if not exists hours text;
alter table public.clinics  drop constraint if exists clinics_week_ok;
alter table public.shelters drop constraint if exists shelters_week_ok;
alter table public.clinics  add constraint clinics_week_ok  check (public.week_ok(week));
alter table public.shelters add constraint shelters_week_ok check (public.week_ok(week));
alter table public.clinics  drop constraint if exists clinics_hours_check;        -- seven different days need more than 100 letters
alter table public.shelters drop constraint if exists shelters_hours_check;
alter table public.clinics  add constraint clinics_hours_check  check (char_length(hours) <= 250);
alter table public.shelters add constraint shelters_hours_check check (char_length(hours) <= 250);

-- "Даваа–Баасан 09:00–18:00, Бямба 10:00–15:00, Ням амарна"
create or replace function private.week_text(w jsonb) returns text
language plpgsql immutable set search_path = '' as $$
declare names text[] := array['Даваа', 'Мягмар', 'Лхагва', 'Пүрэв', 'Баасан', 'Бямба', 'Ням']; i int := 0; j int; t text; r text := '';
begin
  while i < 7 loop
    j := i;
    while j < 6 and (w -> (j + 1)) = (w -> i) loop j := j + 1; end loop;
    t := case when jsonb_typeof(w -> i) = 'null' then 'амарна'
              when w -> i = '["00:00", "24:00"]'::jsonb then '24 цаг'
              else (w -> i ->> 0) || '–' || (w -> i ->> 1) end;
    r := r || case when r = '' then '' else ', ' end
           || case when i = 0 and j = 6 then 'Өдөр бүр' when i = j then names[i + 1] else names[i + 1] || '–' || names[j + 1] end || ' ' || t;
    i := j + 1;
  end loop;
  return r;
end $$;

-- the written hours always follow the week, and so do the old two times, which app versions without the week still read
create or replace function private.week_hours() returns trigger
language plpgsql security definer set search_path = '' as $$
declare o time; c time;
begin
  if new.week is null or not public.week_ok(new.week) then return new; end if;     -- a wrong one is turned down by the check
  new.hours := private.week_text(new.week);
  if tg_table_name = 'clinics' then
    select min((d ->> 0)::time), max((d ->> 1)::time) into o, c from jsonb_array_elements(new.week) d where jsonb_typeof(d) = 'array';
    if o is not null then new.open_time := o; new.close_time := c; end if;
  end if;
  return new;
end $$;
drop trigger if exists week_hours on public.clinics;
drop trigger if exists week_hours on public.shelters;
create trigger week_hours before insert or update on public.clinics  for each row execute function private.week_hours();
create trigger week_hours before insert or update on public.shelters for each row execute function private.week_hours();

-- ═════════════════════════ 2. how long a booking takes; time the clinic takes out itself ═════════════════════════
do $$ begin
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'appointments' and column_name = 'minutes') then
    alter table public.appointments add column minutes integer not null default 30 check (minutes between 5 and 720);
    update public.appointments a set minutes = c.slot_minutes from public.clinics c where c.id = a.clinic_id and c.slot_minutes <> 30;
  end if;
end $$;

create table if not exists public.clinic_blocks (
  id         uuid primary key default gen_random_uuid(),
  clinic_id  uuid not null references public.clinics (id) on delete cascade,
  vet_id     uuid references public.vets (id) on delete cascade,             -- null = the whole clinic
  day        date not null,
  at         time not null,
  minutes    integer not null check (minutes between 5 and 1440),
  note       text not null default '' check (char_length(note) <= 120),      -- only the clinic reads it
  created_at timestamptz not null default now()
);
create index if not exists clinic_blocks_day_idx on public.clinic_blocks (clinic_id, day);
alter table public.clinic_blocks enable row level security;
revoke all on public.clinic_blocks from anon, authenticated;
grant select, insert, delete on public.clinic_blocks to authenticated;
drop policy if exists "clinic blocks: clinic staff reads"   on public.clinic_blocks;
drop policy if exists "clinic blocks: clinic staff adds"    on public.clinic_blocks;
drop policy if exists "clinic blocks: clinic staff removes" on public.clinic_blocks;
create policy "clinic blocks: clinic staff reads"   on public.clinic_blocks for select to authenticated using (public.is_clinic_staff(clinic_id) or public.is_admin());
create policy "clinic blocks: clinic staff adds"    on public.clinic_blocks for insert to authenticated with check (public.is_clinic_staff(clinic_id) or public.is_admin());
create policy "clinic blocks: clinic staff removes" on public.clinic_blocks for delete to authenticated using (public.is_clinic_staff(clinic_id) or public.is_admin());

-- ═════════════════════════ 3. nothing overlaps ═════════════════════════
create or replace function private.mins(t time) returns integer
language sql immutable set search_path = '' as $$ select (extract(epoch from t) / 60)::integer $$;      -- minutes since midnight; 24:00 = 1440

-- one at a time for each clinic and day, until the end of the transaction
create or replace function private.lock_day(p_clinic uuid, p_day date) returns void
language sql volatile set search_path = '' as $$ select pg_advisory_xact_lock(hashtextextended(p_clinic::text || p_day::text, 0)) $$;

-- is any minute of [p_at, p_at + p_minutes) taken for this vet (null = for anyone at the clinic)?
create or replace function private.busy(p_clinic uuid, p_vet uuid, p_day date, p_at time, p_minutes integer, p_skip uuid default null, p_blocks boolean default true)
returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.appointments a
                 where a.clinic_id = p_clinic and a.day = p_day and a.status in ('requested', 'confirmed') and a.id is distinct from p_skip
                   and (p_vet is null or a.vet_id is null or a.vet_id = p_vet)
                   and private.mins(a.at) < private.mins(p_at) + p_minutes and private.mins(p_at) < private.mins(a.at) + a.minutes)
      or (p_blocks and exists (select 1 from public.clinic_blocks b
                 where b.clinic_id = p_clinic and b.day = p_day and b.id is distinct from p_skip
                   and (p_vet is null or b.vet_id is null or b.vet_id = p_vet)
                   and private.mins(b.at) < private.mins(p_at) + p_minutes and private.mins(p_at) < private.mins(b.at) + b.minutes))
$$;

-- whatever writes a booking (the app, the admin, a function) passes here
create or replace function private.appointment_fits() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.status not in ('requested', 'confirmed') then return new; end if;
  if tg_op = 'UPDATE' then
    -- an answer, a shorter visit, or a vet who left: it takes no more time than it already had
    if old.status in ('requested', 'confirmed') and new.clinic_id = old.clinic_id and new.day = old.day and new.at = old.at and new.minutes <= old.minutes
       and (new.vet_id is not distinct from old.vet_id or new.vet_id is null) then return new; end if;
  end if;
  perform private.lock_day(new.clinic_id, new.day);
  if private.busy(new.clinic_id, new.vet_id, new.day, new.at, new.minutes, new.id) then raise exception 'slot taken'; end if;
  return new;
end $$;
drop trigger if exists appointment_fits on public.appointments;
create trigger appointment_fits before insert or update on public.appointments for each row execute function private.appointment_fits();

create or replace function private.block_fits() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.vet_id is not null and not exists (select 1 from public.vets where id = new.vet_id and clinic_id = new.clinic_id) then raise exception 'vet not at clinic'; end if;
  new.minutes := least(new.minutes, 1440 - private.mins(new.at));                         -- a block ends with its day
  perform private.lock_day(new.clinic_id, new.day);
  -- a long one (half a day or more) may cover shorter blocks, but never a booking
  if private.busy(new.clinic_id, new.vet_id, new.day, new.at, new.minutes, new.id, new.minutes < 720) then raise exception 'slot taken'; end if;
  return new;
end $$;
drop trigger if exists block_fits on public.clinic_blocks;
create trigger block_fits before insert or update on public.clinic_blocks for each row execute function private.block_fits();

-- free times for a clinic (and vet) on a day: inside that weekday's hours, and long enough for a usual visit
create or replace function public.free_slots(p_clinic uuid, p_vet uuid, p_day date) returns setof time
language plpgsql stable security definer set search_path = '' as $$
declare c public.clinics; h jsonb; o int; e int; m int; now_mn timestamp := (now() at time zone 'Asia/Ulaanbaatar');
begin
  select * into c from public.clinics where id = p_clinic and active and booking;
  if not found or p_day < public.mn_today() or p_day > public.mn_today() + 60 then return; end if;
  if c.week is null then
    o := private.mins(c.open_time); e := private.mins(c.close_time);
  else
    h := c.week -> (extract(isodow from p_day)::int - 1);
    if h is null or jsonb_typeof(h) = 'null' then return; end if;                         -- a day off
    o := private.mins((h ->> 0)::time); e := private.mins((h ->> 1)::time);
  end if;
  m := o;
  while m + c.slot_minutes <= e loop
    if p_day + make_interval(mins => m) > now_mn + interval '30 minutes'
       and not private.busy(p_clinic, p_vet, p_day, make_time(m / 60, m % 60, 0), c.slot_minutes) then
      return next make_time(m / 60, m % 60, 0);
    end if;
    m := m + c.slot_minutes;
  end loop;
end $$;

create or replace function public.book_appointment(p_clinic uuid, p_vet uuid, p_pet uuid, p_day date, p_at time, p_reason text, p_phone text)
returns public.appointments
language plpgsql security definer set search_path = '' as $$
declare p public.pets; who public.profiles; a public.appointments;
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  select * into p from public.pets where id = p_pet and owner_id = auth.uid();
  if not found then raise exception 'not your pet'; end if;
  if p_vet is not null and not exists (select 1 from public.vets where id = p_vet and clinic_id = p_clinic and active) then raise exception 'vet not at clinic'; end if;
  perform private.lock_day(p_clinic, p_day);                                               -- before looking, so what is seen is still true when saving
  if not exists (select 1 from public.free_slots(p_clinic, p_vet, p_day) s where s = p_at) then raise exception 'slot taken'; end if;
  if (select count(*) from public.appointments where user_id = auth.uid() and status = 'requested') >= 5 then raise exception 'too many requests'; end if;
  select * into who from public.profiles where id = auth.uid();
  insert into public.appointments (user_id, clinic_id, vet_id, pet_id, pet_name, pet_kind, customer, phone, day, at, reason, minutes)
  values (auth.uid(), p_clinic, p_vet, p.id, p.name, p.kind, coalesce(who.name, '—'), coalesce(nullif(trim(p_phone), ''), who.phone, ''), p_day, p_at, left(coalesce(trim(p_reason), ''), 300),
          (select slot_minutes from public.clinics where id = p_clinic))
  returning * into a;
  return a;
exception when unique_violation then raise exception 'slot taken';
end $$;

-- the clinic makes a visit longer or shorter
create or replace function public.org_set_minutes(p_id uuid, p_minutes integer) returns boolean
language plpgsql security definer set search_path = '' as $$
declare a public.appointments;
begin
  select * into a from public.appointments where id = p_id for update;
  if not found or not public.is_clinic_staff(a.clinic_id) then raise exception 'not your clinic'; end if;
  if a.status not in ('requested', 'confirmed') then raise exception 'status changed'; end if;
  update public.appointments set minutes = p_minutes where id = p_id;
  return true;
end $$;
revoke execute on function public.org_set_minutes(uuid, integer) from public, anon;
grant  execute on function public.org_set_minutes(uuid, integer) to authenticated;
revoke execute on function public.free_slots(uuid, uuid, date), public.book_appointment(uuid, uuid, uuid, date, time, text, text) from public, anon;
grant  execute on function public.free_slots(uuid, uuid, date), public.book_appointment(uuid, uuid, uuid, date, time, text, text) to authenticated;

notify pgrst, 'reload schema';
