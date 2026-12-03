-- Zoomies: order a QR collar for a pet from the app; the admin gets it as its own alert with the pet's QR code.
-- Run AFTER orders.sql, features.sql and delivery.sql: Supabase → SQL Editor → paste → Run. Safe to run more than once.
--
--   * A product with the fixed id 'qrtag' ("QR хүзүүвч"). Change its price, text or photo in the admin panel
--     like any other product; hiding it there hides the «Захиалах» button's product in the app.
--   * tag_orders: one row per collar, telling which pet (and so which QR code) goes on it.
--     The app adds the rows right after place_order() with order_tags(); the order itself is unchanged.
--   * Only the customer and the admin can read the rows; only the admin can mark one as made.
--   * Realtime: a new row reaches the admin panel within a second, as a separate alert from the order.

-- ── 1. the product ──
insert into public.products (id, name, description, price, pets, is_new, art, sort)
values ('qrtag', 'QR хүзүүвч',
        'Таны амьтны өөрийн QR кодтой хүзүүвч. Олсон хүн утасныхаа камераар уншуулахад танд шууд мэдэгдэл очно. Хөнгөн, ус нэвтэрдэггүй.',
        15000, '{dog,cat}', true, '["leash"]', 0)
on conflict (id) do nothing;

-- ── 2. which pet each collar is for ──
create table if not exists public.tag_orders (
  id         uuid primary key default gen_random_uuid(),
  order_id   uuid not null references public.orders (id) on delete cascade,
  user_id    uuid not null references auth.users (id) on delete cascade,
  pet_id     uuid references public.pets (id) on delete set null,
  pet_name   text not null,
  pet_kind   text,
  tag_code   text not null,
  done       boolean not null default false,          -- the admin made the collar
  created_at timestamptz not null default now(),
  unique (order_id, pet_id)
);
create index if not exists tag_orders_new_idx on public.tag_orders (done, created_at desc);

alter table public.tag_orders enable row level security;
drop policy if exists "tag_orders: own or admin reads" on public.tag_orders;
create policy "tag_orders: own or admin reads" on public.tag_orders for select to authenticated
  using (user_id = (select auth.uid()) or public.is_admin());
drop policy if exists "tag_orders: admin marks done" on public.tag_orders;
create policy "tag_orders: admin marks done" on public.tag_orders for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
-- no insert/delete policies: rows are added by order_tags() only and go away with their order

-- ── 3. link the collars of an order to the customer's pets ──
-- p_pets: the pets the collars are for; at most as many as QR collars in the order, only the customer's own pets
create or replace function public.order_tags(p_order uuid, p_pets uuid[])
returns integer
language plpgsql security definer set search_path = '' as $$
declare
  o     public.orders;
  p     public.pets;
  want  integer;
  added integer := 0;
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  select * into o from public.orders where id = p_order and user_id = auth.uid();
  if not found then raise exception 'order not found'; end if;
  select coalesce(sum((it ->> 'qty')::integer), 0) into want from jsonb_array_elements(o.items) it where it ->> 'id' = 'qrtag';
  if want = 0 then raise exception 'no QR collar in this order'; end if;
  if coalesce(array_length(p_pets, 1), 0) > want then raise exception 'more pets than collars'; end if;
  for p in select * from public.pets where id = any (p_pets) and owner_id = auth.uid() and tag_code is not null loop
    insert into public.tag_orders (order_id, user_id, pet_id, pet_name, pet_kind, tag_code)
    values (o.id, auth.uid(), p.id, p.name, p.kind, p.tag_code)
    on conflict (order_id, pet_id) do nothing;
    if found then added := added + 1; end if;
  end loop;
  return added;
end $$;
revoke execute on function public.order_tags(uuid, uuid[]) from public, anon;
grant  execute on function public.order_tags(uuid, uuid[]) to authenticated;

-- ── 4. realtime for the admin panel ──
do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'tag_orders') then
    alter publication supabase_realtime add table public.tag_orders;
  end if;
end $$;
