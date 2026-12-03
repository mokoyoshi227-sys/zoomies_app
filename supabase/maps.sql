-- Zoomies: maps inside the app (OpenStreetMap).
-- Run AFTER features.sql: Supabase → SQL Editor → paste → Run. Safe to run more than once.
--
--   * Shelters get an exact spot (lat, lng), picked on the map in the admin panel, like clinics.
--     Until one is saved the app finds the shelter by its address, as before.
--   * A finder's message (QR tag scanned) now opens straight on the map in the app when the owner
--     taps the push notification, instead of only opening the QR tab.

-- ── 1. shelters: exact spot ──
alter table public.shelters add column if not exists lat double precision check (lat between -90 and 90);
alter table public.shelters add column if not exists lng double precision check (lng between -180 and 180);

-- ── 2. finder's message: the notification opens that message's map ──
create or replace function private.on_found_report() returns trigger
language plpgsql security definer set search_path = '' as $$
declare p public.pets;
begin
  select * into p from public.pets where id = new.pet_id;
  perform private.push(p.owner_id, p.name || '-г олсон хүн мэдэгдлээ!',
    coalesce(nullif(new.message, ''), 'QR хүзүүвчийг уншуулсан байна.') || case when new.lat is not null then ' · Байршлыг газрын зураг дээр харах' else '' end,
    './#found=' || new.id, 'found-' || p.id);
  return null;
end $$;
