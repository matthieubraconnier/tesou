create table tesou_private.duo_invitations (
  fingerprint bytea primary key,
  owner_id uuid not null references public.profiles(user_id) on delete cascade,
  owner_code_fingerprint bytea not null,
  inviter_name text not null,
  expires_at timestamptz not null,
  accepted_by uuid references public.profiles(user_id) on delete cascade,
  duo_id uuid,
  check ((accepted_by is null) = (duo_id is null))
);
alter table tesou_private.duo_invitations enable row level security;
revoke all on tesou_private.duo_invitations from public, anon, authenticated;
create index duo_invitation_owner on tesou_private.duo_invitations(owner_id, expires_at);
create index duo_invitation_expiry on tesou_private.duo_invitations(expires_at);

create function public.issue_duo_invitation(inviter_name text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  name text := trim(inviter_name);
  owner_code text;
  token text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
begin
  if me is null then raise insufficient_privilege; end if;
  if name is null or char_length(name) not between 1 and 32 or name ~ '[[:cntrl:]]'
  then raise exception 'invalid inviter name' using errcode = '22023'; end if;

  select pairing_code into strict owner_code from public.profiles where user_id = me for update;
  if (select count(*) from tesou_private.duo_invitations
      where owner_id = me and expires_at > clock_timestamp()) >= 20
  then raise exception 'invitation limit reached' using errcode = '22023'; end if;

  insert into tesou_private.duo_invitations
    (fingerprint, owner_id, owner_code_fingerprint, inviter_name, expires_at)
  values (sha256(convert_to(token, 'UTF8')), me, sha256(convert_to(owner_code, 'UTF8')),
          name, clock_timestamp() + interval '24 hours');
  return token;
end $$;

create function public.preview_duo_invitation(token text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  name text;
begin
  if me is null then raise insufficient_privilege; end if;
  if token is null or token !~ '^[0-9a-f]{64}$'
  then raise exception 'invitation unavailable' using errcode = '22023'; end if;

  select i.inviter_name into name
  from tesou_private.duo_invitations i
  join public.profiles p on p.user_id = i.owner_id
  where i.fingerprint = sha256(convert_to(token, 'UTF8'))
    and i.owner_id <> me
    and i.expires_at > clock_timestamp()
    and i.owner_code_fingerprint = sha256(convert_to(p.pairing_code, 'UTF8'))
    and (i.accepted_by is null or (i.accepted_by = me and exists (
      select from public.connections c where c.id = i.duo_id
        and (c.user_a, c.user_b) = (least(me, i.owner_id), greatest(me, i.owner_id))
    )));
  if name is null then raise exception 'invitation unavailable' using errcode = '22023'; end if;
  return name;
end $$;

create function public.accept_duo_invitation(token text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  token_fingerprint bytea := sha256(convert_to(token, 'UTF8'));
  owner uuid;
  owner_code text;
  invitation tesou_private.duo_invitations;
  new_duo uuid;
begin
  if me is null then raise insufficient_privilege; end if;
  if token is null or token !~ '^[0-9a-f]{64}$'
  then raise exception 'invitation unavailable' using errcode = '22023'; end if;
  select i.owner_id into owner from tesou_private.duo_invitations i
    where i.fingerprint = token_fingerprint;
  if owner is null or owner = me
  then raise exception 'invitation unavailable' using errcode = '22023'; end if;

  -- Match the lock order of profile recovery, then serialize consumption.
  perform 1 from public.profiles where user_id in (me, owner) order by user_id for update;
  if not exists(select from public.profiles where user_id = me)
  then raise exception 'invitation unavailable' using errcode = '22023'; end if;
  select pairing_code into owner_code from public.profiles where user_id = owner;
  select i.* into invitation from tesou_private.duo_invitations i
    where i.fingerprint = token_fingerprint for update;
  if not found or invitation.expires_at <= clock_timestamp()
     or owner_code is null
     or invitation.owner_code_fingerprint <> sha256(convert_to(owner_code, 'UTF8'))
  then raise exception 'invitation unavailable' using errcode = '22023'; end if;

  if invitation.accepted_by is not null then
    -- Retrying after a lost response must not recreate a removed duo.
    if invitation.accepted_by = me and exists (
      select from public.connections c where c.id = invitation.duo_id
        and (c.user_a, c.user_b) = (least(me, owner), greatest(me, owner))
    ) then return invitation.duo_id; end if;
    raise exception 'invitation unavailable' using errcode = '22023';
  end if;

  new_duo := public.connect_by_code(owner_code);
  update tesou_private.duo_invitations i set accepted_by = me, duo_id = new_duo
    where i.fingerprint = token_fingerprint;
  return new_duo;
end $$;

revoke all on function public.issue_duo_invitation(text), public.preview_duo_invitation(text),
  public.accept_duo_invitation(text) from public, anon;
grant execute on function public.issue_duo_invitation(text), public.preview_duo_invitation(text),
  public.accept_duo_invitation(text) to authenticated;

select cron.schedule('tesou_expire_duo_invitations', '15 * * * *',
  'delete from tesou_private.duo_invitations where expires_at <= now()');
