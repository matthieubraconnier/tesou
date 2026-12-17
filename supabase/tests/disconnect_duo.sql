begin;
do $$
declare a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid();
  old_code text; fresh text; ab uuid; ac uuid; sig uuid;
begin
  insert into auth.users(id,is_anonymous) values(a,true),(b,true),(c,true);
  select pairing_code into strict old_code from public.profiles where user_id=a;
  set local role authenticated;
  perform set_config('request.jwt.claim.sub',b::text,true);
  ab:=public.connect_by_code(old_code);
  insert into public.signals(sender_id,recipient_id,type) values(b,a,'hello') returning id into sig;
  perform set_config('request.jwt.claim.sub',c::text,true);
  ac:=public.connect_by_code(old_code);
  begin perform public.disconnect_duo(ab,b); raise exception 'third party';
  exception when raise_exception then if sqlerrm<>'duo unavailable' then raise; end if; end;
  perform set_config('request.jwt.claim.sub',a::text,true);
  begin perform public.disconnect_duo(ab,c); raise exception 'wrong peer';
  exception when raise_exception then if sqlerrm<>'duo unavailable' then raise; end if; end;
  if not exists(select from public.signals where id=sig) then raise exception 'missing before'; end if;
  insert into public.signals(sender_id,recipient_id,type) values(a,c,'here');
  fresh:=public.disconnect_duo(ab,b);
  if fresh=old_code or exists(select from public.duo_summary_v3() where peer=b)
    or not exists(select from public.connections where id=ac)
    or not exists(select from public.signals where recipient_id=c)
    or exists(select from public.signals where id=sig) then raise exception 'disconnect'; end if;
  begin insert into public.signals(sender_id,recipient_id,type) values(a,b,'here');
    raise exception 'send'; exception when insufficient_privilege then null; end;
  perform set_config('request.jwt.claim.sub',b::text,true);
  if exists(select from public.signals where id=sig) then raise exception 'old sender access'; end if;
  begin insert into public.signals(sender_id,recipient_id,type) values(b,a,'here');
    raise exception 'receive'; exception when insufficient_privilege then null; end;
  begin perform public.connect_by_code(old_code); raise exception 'replay';
  exception when raise_exception then if sqlerrm<>'invalid pairing code' then raise; end if; end;
  if public.connect_by_code(fresh)=ab then raise exception 'old duo'; end if;
  if not exists(select from public.signals where id=sig) then raise exception 'lost history'; end if;
end $$;
select 'ok' as disconnect_duo;
rollback;
