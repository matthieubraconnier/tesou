-- Serialize code lookup with revocation so an in-flight association cannot
-- re-create the duo using the previous code after removal.
create or replace function public.connect_by_code(code text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare me uuid:=auth.uid(); other_user uuid; connection_id uuid;
begin
  if me is null then raise exception 'authentication required'; end if;
  select user_id into other_user from public.profiles
    where pairing_code=upper(trim(code)) for update;
  if other_user is null then raise exception 'invalid pairing code'; end if;
  if other_user=me then raise exception 'cannot connect to yourself'; end if;
  insert into public.connections(user_a,user_b)
    values(least(me,other_user),greatest(me,other_user))
    on conflict(user_a,user_b) do update set user_a=excluded.user_a
    returning id into connection_id;
  return connection_id;
end $$;

create function public.disconnect_duo(duo uuid, expected_peer uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare me uuid:=auth.uid(); previous text; fresh text;
begin
  select pairing_code into strict previous from public.profiles where user_id=me for update;
  delete from public.connections where id=duo and
    ((user_a=me and user_b=expected_peer) or (user_b=me and user_a=expected_peer));
  if not found then raise exception 'duo unavailable'; end if;
  update public.profiles set pairing_code=default where user_id=me returning pairing_code into fresh;
  if fresh is null or fresh=previous then raise exception 'code unchanged'; end if;
  return fresh;
end $$;
revoke all on function public.disconnect_duo(uuid,uuid) from public,anon;
grant execute on function public.disconnect_duo(uuid,uuid) to authenticated;
