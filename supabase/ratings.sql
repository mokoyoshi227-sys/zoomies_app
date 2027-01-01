-- Zoomies: 1–5 star ratings for vets, clinics and shelters.
-- Run AFTER orgs.sql: Supabase → SQL Editor → paste this whole file → Run.
-- Safe to run more than once. Ratings already given are kept.
--
-- How it works
--   * Anyone signed in to Zoomies can rate a vet, a clinic or a shelter once, and change or take back that rating.
--   * Nobody rates themselves: a clinic's or shelter's own account cannot rate its page or its vets,
--     and an account whose phone number is the vet's (or the page's) cannot rate it either.
--   * Everyone sees the average and how many people rated. Who gave which rating is never shown.

create table if not exists public.place_ratings (
  user_id    uuid not null references auth.users (id) on delete cascade,
  clinic_id  uuid references public.clinics (id)  on delete cascade,
  vet_id     uuid references public.vets (id)     on delete cascade,
  shelter_id uuid references public.shelters (id) on delete cascade,
  place      uuid generated always as (coalesce(clinic_id, vet_id, shelter_id)) stored,
  stars      smallint not null check (stars between 1 and 5),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (num_nonnulls(clinic_id, vet_id, shelter_id) = 1),
  primary key (user_id, place)                                    -- one rating per person for each
);
create index if not exists place_ratings_clinic_idx  on public.place_ratings (clinic_id)  where clinic_id  is not null;
create index if not exists place_ratings_vet_idx     on public.place_ratings (vet_id)     where vet_id     is not null;
create index if not exists place_ratings_shelter_idx on public.place_ratings (shelter_id) where shelter_id is not null;
alter table public.place_ratings enable row level security;       -- no policies: read and written only through the functions below
revoke all on public.place_ratings from anon, authenticated;

-- the vets, clinics and shelters that belong to the signed-in account, which it may not rate
create or replace function private.my_places() returns table (kind text, id uuid)
language sql stable security definer set search_path = '' as $$
  with me as (select right(regexp_replace(coalesce(p.phone, ''), '\D', '', 'g'), 8) as tel from public.profiles p where p.id = auth.uid()),
  places as (
    select 'clinic'::text as kind, c.id, c.phone,
           exists (select 1 from public.clinic_staff s where s.user_id = auth.uid() and s.clinic_id = c.id) as staff from public.clinics c
    union all
    select 'vet', v.id, v.phone,
           exists (select 1 from public.clinic_staff s where s.user_id = auth.uid() and s.clinic_id = v.clinic_id) from public.vets v
    union all
    select 'shelter', h.id, h.phone,
           exists (select 1 from public.shelter_staff s where s.user_id = auth.uid() and s.shelter_id = h.id) from public.shelters h
  )
  select x.kind, x.id from places x
  where auth.uid() is not null
    and (x.staff or exists (select 1 from me where length(me.tel) = 8 and me.tel = right(regexp_replace(coalesce(x.phone, ''), '\D', '', 'g'), 8)))
$$;
revoke execute on function private.my_places() from public, anon, authenticated;

-- averages for everyone; "mine" = the signed-in account's own rating, "own" = its own page, which it cannot rate
create or replace function public.place_scores() returns table (kind text, id uuid, score numeric, votes integer, mine smallint, own boolean)
language sql stable security definer set search_path = '' as $$
  with r as (
    select case when clinic_id is not null then 'clinic' when vet_id is not null then 'vet' else 'shelter' end as kind, place as id,
           round(avg(stars), 1) as score, count(*)::integer as votes, max(stars) filter (where user_id = auth.uid()) as mine
    from public.place_ratings group by 1, 2
  )
  select coalesce(r.kind, o.kind), coalesce(r.id, o.id), r.score, coalesce(r.votes, 0), r.mine, o.id is not null
  from r full join private.my_places() o on o.id = r.id and o.kind = r.kind
$$;
revoke execute on function public.place_scores() from public;
grant  execute on function public.place_scores() to anon, authenticated;

-- p_stars: 1–5; empty = take my rating back
create or replace function public.rate_place(p_kind text, p_id uuid, p_stars integer default null) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  if p_stars is null then
    delete from public.place_ratings where user_id = auth.uid() and place = p_id;
    return;
  end if;
  if p_stars not between 1 and 5 then raise exception 'stars 1 to 5'; end if;
  if not (case p_kind
      when 'clinic'  then exists (select 1 from public.clinics  where id = p_id and active)
      when 'vet'     then exists (select 1 from public.vets     where id = p_id and active)
      when 'shelter' then exists (select 1 from public.shelters where id = p_id and active)
      else false end) then raise exception 'not found'; end if;
  if exists (select 1 from private.my_places() o where o.kind = p_kind and o.id = p_id) then raise exception 'own page'; end if;
  insert into public.place_ratings (user_id, clinic_id, vet_id, shelter_id, stars)
  values (auth.uid(), case when p_kind = 'clinic' then p_id end, case when p_kind = 'vet' then p_id end, case when p_kind = 'shelter' then p_id end, p_stars)
  on conflict (user_id, place) do update set stars = excluded.stars, updated_at = now();
end $$;
revoke execute on function public.rate_place(text, uuid, integer) from public, anon;
grant  execute on function public.rate_place(text, uuid, integer) to authenticated;
