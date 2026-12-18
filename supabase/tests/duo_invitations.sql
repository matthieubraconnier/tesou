begin;
do $$
declare
  inviter uuid := gen_random_uuid();
  recipient uuid := gen_random_uuid();
  stranger uuid := gen_random_uuid();
  token text;
  expired_token text;
  pending_token text;
  duo uuid;
begin
  insert into auth.users(id, is_anonymous) values (inviter, true), (recipient, true), (stranger, true);

  set local role anon;
  perform set_config('request.jwt.claim.sub', inviter::text, true);
  begin
    perform public.issue_duo_invitation('Camille');
    raise exception 'anonymous database role issued an invitation';
  exception when insufficient_privilege then null;
  end;
  set local role authenticated;
  token := public.issue_duo_invitation(' Camille ');
  expired_token := public.issue_duo_invitation('Camille');
  pending_token := public.issue_duo_invitation('Camille');
  begin
    perform public.accept_duo_invitation(token);
    raise exception 'inviter accepted own invitation';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform 1 from tesou_private.duo_invitations;
    raise exception 'private invitations are readable';
  exception when insufficient_privilege then null;
  end;

  reset role;
  update tesou_private.duo_invitations set expires_at = clock_timestamp() - interval '1 minute'
    where fingerprint = sha256(convert_to(expired_token, 'UTF8'));
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', recipient::text, true);
  begin
    perform public.preview_duo_invitation(expired_token);
    raise exception 'expired invitation previewed';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform public.accept_duo_invitation(expired_token);
    raise exception 'expired invitation accepted';
  exception when invalid_parameter_value then null;
  end;
  if public.preview_duo_invitation(token) <> 'Camille' then raise exception 'wrong name'; end if;
  if exists(select from public.connections where recipient in (user_a, user_b))
    then raise exception 'preview created a duo'; end if;

  duo := public.accept_duo_invitation(token);
  if not exists(
    select from public.connections where id = duo
      and (user_a, user_b) = (least(inviter, recipient), greatest(inviter, recipient))
  ) then raise exception 'acceptance did not create the intended duo'; end if;
  if public.accept_duo_invitation(token) is distinct from duo
    then raise exception 'retry returned a different duo'; end if;

  perform set_config('request.jwt.claim.sub', stranger::text, true);
  begin
    perform public.accept_duo_invitation(token);
    raise exception 'another recipient reused an invitation';
  exception when invalid_parameter_value then null;
  end;

  perform set_config('request.jwt.claim.sub', inviter::text, true);
  perform public.disconnect_duo(duo, recipient);
  perform set_config('request.jwt.claim.sub', recipient::text, true);
  begin
    perform public.accept_duo_invitation(token);
    raise exception 'retry recreated a removed duo';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform public.accept_duo_invitation(pending_token);
    raise exception 'old invitation survived a change of sharing code';
  exception when invalid_parameter_value then null;
  end;
end $$;
select 'ok' as duo_invitations;
rollback;
