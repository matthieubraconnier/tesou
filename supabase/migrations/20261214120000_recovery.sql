create schema if not exists tesou_private;
revoke all on schema tesou_private from public, anon, authenticated;
create table tesou_private.recovery (
  owner_id uuid primary key references public.profiles(user_id) on delete cascade,
  fingerprint bytea unique not null
);
alter table tesou_private.recovery enable row level security;
revoke all on tesou_private.recovery from public, anon, authenticated;

-- Generate only inside the server and never persist the plain text.
create function public.issue_recovery() returns text
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  secret text := upper(replace(gen_random_uuid()::text,'-','') ||
                       substr(replace(gen_random_uuid()::text,'-',''),1,8));
begin
  perform 1 from public.profiles where user_id=me for update;
  if not found then raise exception 'missing profile'; end if;
  insert into tesou_private.recovery(owner_id,fingerprint)
  values(me,sha256(convert_to(secret,'UTF8')))
  on conflict(owner_id) do update set fingerprint=excluded.fingerprint;
  return secret;
end $$;

create function public.restore_duos(recovery_key text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  dest uuid := auth.uid();
  source_id uuid;
  fp bytea := sha256(convert_to(recovery_key,'UTF8'));
  previous_code text;
begin
  if dest is null or recovery_key is null or recovery_key !~ '^[A-F0-9]{40}$'
  then raise exception 'invalid recovery'; end if;
  select owner_id into source_id from tesou_private.recovery where fingerprint=fp;
  if source_id is null or source_id=dest then raise exception 'invalid recovery'; end if;

  -- Serialize transfers, lock in a stable order and consume the key atomically.
  perform 1 from public.profiles where user_id in (dest,source_id) order by user_id for update;
  if not exists(select from public.profiles where user_id=dest)
     or exists(select from public.connections where dest in (user_a,user_b))
     or exists(select from public.signals where dest in (sender_id,recipient_id))
     or exists(select from tesou_private.recovery where owner_id=dest)
  then raise exception 'destination not empty'; end if;
  delete from tesou_private.recovery where owner_id=source_id and fingerprint=fp;
  if not found then raise exception 'invalid recovery'; end if;

  select pairing_code into strict previous_code from public.profiles where user_id=source_id;
  update public.profiles set pairing_code=default, display_name=default where user_id=source_id;
  update public.profiles set pairing_code=previous_code where user_id=dest;
  delete from public.push_devices where user_id=source_id;
  update public.connections
    set user_a=least(dest,case when user_a=source_id then user_b else user_a end),
        user_b=greatest(dest,case when user_a=source_id then user_b else user_a end)
    where source_id in (user_a,user_b);
  update public.signals set sender_id=dest where sender_id=source_id;
  update public.signals set recipient_id=dest where recipient_id=source_id;
  return previous_code;
end $$;

revoke all on function public.issue_recovery() from public,anon;
revoke all on function public.restore_duos(text) from public,anon;
grant execute on function public.issue_recovery() to authenticated;
grant execute on function public.restore_duos(text) to authenticated;
