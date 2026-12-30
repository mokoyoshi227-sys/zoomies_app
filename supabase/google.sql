-- Zoomies: signing in with Google (run once in Supabase → SQL Editor, before Google is switched on)
--
-- Why: the app does not check that an email belongs to the person who signs up with a password. Without this file,
-- somebody could sign up with another person's email and a password of their own, wait until the real owner comes
-- with Google (Supabase joins the two into one account), and keep getting in with that password.
-- Google does prove who owns the email. So when Google is added to an account that was made with a password:
--   * the old password stops working, from then on the account is opened with Google;
--   * every other phone is signed out, and phone notifications set up there stop.
-- Admins are left alone: the admin panel is opened with a password.

create schema if not exists private;

create or replace function private.google_joins() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.provider = 'email' then return new; end if;
  if not exists (select 1 from auth.identities where user_id = new.user_id and provider = 'email') then return new; end if;
  if exists (select 1 from public.admins where user_id = new.user_id) then return new; end if;
  update auth.users set encrypted_password = '' where id = new.user_id;
  delete from auth.sessions where user_id = new.user_id;
  delete from public.push_subscriptions where user_id = new.user_id;
  return new;
end $$;
revoke execute on function private.google_joins() from public, anon, authenticated;

drop trigger if exists google_joins on auth.identities;
create trigger google_joins after insert on auth.identities
  for each row execute function private.google_joins();

-- the answer below must be "true": the rule is in place and allowed to do its work
select exists (select 1 from pg_trigger where tgname = 'google_joins' and tgenabled <> 'D')
   and has_table_privilege('auth.users', 'update')
   and has_table_privilege('auth.sessions', 'delete') as ready;
