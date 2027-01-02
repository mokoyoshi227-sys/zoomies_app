-- Zoomies: the "Таслах" button of a call's notification on Android. Run once in the SQL Editor, after chat_plus.sql.
-- Safe to run again. The push function (functions/push) must be deployed again too.

-- The phone turns a call down without opening the app, so nobody is signed in there. Its notification carries a signature that only
-- the push function can make, for this call and this person; the function checks it and then calls this.
create or replace function public.decline_call(p_id uuid, p_user uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.chat_calls where id = p_id and callee = p_user and state = 'ringing') then return false; end if;
  -- end_call works out the rest from who hangs up: for this one statement that is the person whose phone it is
  perform set_config('request.jwt.claim.sub', p_user::text, true), set_config('request.jwt.claims', json_build_object('sub', p_user)::text, true);
  perform public.end_call(p_id, '');
  return true;
end $$;
revoke execute on function public.decline_call(uuid, uuid) from public, anon, authenticated;
grant  execute on function public.decline_call(uuid, uuid) to service_role;

-- what the push function reads to put the pet's name and photo on a notification
grant select on public.pets, public.pet_messages, public.chat_calls to service_role;
