-- Zoomies: daily reminders to feed and walk a pet, at the times the owner chooses.
-- Run AFTER features.sql: Supabase → SQL Editor → paste this whole file → Run. Safe to run more than once.
-- They arrive as push notifications, so push must be set up (see supabase/README.md).
--
-- How it works
--   * Each pet has up to four times: food1, food2 (morning and evening meal), walk1, walk2. Only 06:00–22:59.
--   * Every five minutes the server looks for times that have just come. Each is sent once a day.
--   * Nothing is sent when that was already logged in the two hours before.
--   * One person with several pets to feed at the same time gets one notification, not several.

create table if not exists public.care_reminders (
  pet_id  uuid not null references public.pets (id) on delete cascade,
  slot    text not null check (slot in ('food1', 'food2', 'walk1', 'walk2')),
  at      time not null check (at >= '06:00' and at < '23:00'),
  sent_on date,                                    -- the last day it was dealt with
  primary key (pet_id, slot)
);
create index if not exists care_reminders_at on public.care_reminders (at);
alter table public.care_reminders enable row level security;
drop policy if exists "care reminders: own" on public.care_reminders;
create policy "care reminders: own" on public.care_reminders for all to authenticated
  using      (exists (select 1 from public.pets p where p.id = pet_id and p.owner_id = (select auth.uid())))
  with check (exists (select 1 from public.pets p where p.id = pet_id and p.owner_id = (select auth.uid())));
revoke all on public.care_reminders from anon, authenticated;
grant select, delete, insert (pet_id, slot, at), update (pet_id, slot, at) on public.care_reminders to authenticated;

-- a reminder moved to later today is sent today as well
create or replace function private.care_reminder_moved() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.at is distinct from old.at then new.sent_on := null; end if;
  return new;
end $$;
drop trigger if exists care_reminder_moved on public.care_reminders;
create trigger care_reminder_moved before update of at on public.care_reminders for each row execute function private.care_reminder_moved();

-- p_now: only for trying it out
create or replace function private.send_care_reminders(p_now timestamptz default now()) returns integer
language plpgsql security definer set search_path = '' as $$
declare r record; n integer := 0;
  t   time := (p_now at time zone 'Asia/Ulaanbaatar')::time;
  day date := (p_now at time zone 'Asia/Ulaanbaatar')::date;
begin
  if t < '06:00' then return 0; end if;
  for r in
    with due as (
      update public.care_reminders c set sent_on = day
       where c.at <= t and c.at > t - interval '15 minutes' and c.sent_on is distinct from day
      returning c.pet_id, left(c.slot, 4) kind, c.at
    )
    select p.owner_id, d.kind, string_agg(distinct p.name, ', ') names, (array_agg(p.id order by p.name))[1] pet
      from due d join public.pets p on p.id = d.pet_id
     where not exists (select 1 from public.health_logs h
                        where h.pet_id = d.pet_id and h.type = d.kind and h.log_date = day and h.log_time >= d.at - interval '2 hours')
     group by p.owner_id, d.kind
  loop
    perform private.push(r.owner_id, left(r.names, 80) || case r.kind when 'food' then ': хооллох цаг боллоо' else ': салхилах цаг боллоо' end,
      case r.kind when 'food' then 'Хооллосныхоо дараа нэг товчоор бүртгээрэй.' else 'Салхилуулсныхаа дараа нэг товчоор бүртгээрэй.' end,
      './#pet=' || r.pet, 'care-' || r.kind);
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function private.send_care_reminders(timestamptz), private.care_reminder_moved() from public, anon, authenticated;

-- every five minutes (pg_cron); harmless if cron is not available on the project
do $$ begin
  create extension if not exists pg_cron;
  perform cron.unschedule(jobid) from cron.job where jobname = 'zoomies-care';
  perform cron.schedule('zoomies-care', '*/5 * * * *', 'select private.send_care_reminders()');
exception when others then raise notice 'pg_cron not available: reminders are off (%)', sqlerrm;
end $$;

notify pgrst, 'reload schema';

-- ready = true: everything is in place
select to_regclass('public.care_reminders') is not null
   and exists (select 1 from pg_extension where extname = 'pg_cron') as ready;
