begin;
do $$
declare a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid();
  code text; ab uuid; sig uuid;
begin
  insert into auth.users(id,is_anonymous) values(a,true),(b,true),(c,true);
  select pairing_code into strict code from public.profiles where user_id=b;
  set local role authenticated;
  perform set_config('request.jwt.claim.sub',a::text,true);
  ab:=public.connect_by_code(code);
  sig:=public.share_point(ab,b,0,0);
  perform public.share_point(ab,b,1,2);
  if (select count(*) from public.point_status())<>1 or
     not exists(select from public.signals where id=sig and type='here') then raise exception 'replacement'; end if;
  perform set_config('request.jwt.claim.sub',c::text,true);
  if exists(select from public.read_point(ab,a)) or exists(select from public.point_status())
    then raise exception 'third party'; end if;
  perform public.revoke_point(ab);
  begin perform public.share_point(ab,b,0,0); raise exception 'unauthorized';
  exception when raise_exception then if sqlerrm<>'duo unavailable' then raise; end if; end;
  perform set_config('request.jwt.claim.sub',b::text,true);
  if not exists(select from public.read_point(ab,a) where lat=1 and lon=2)
    then raise exception 'viewer'; end if;
  perform set_config('request.jwt.claim.sub',a::text,true);
  perform public.revoke_point(ab);
  if exists(select from public.point_status()) then raise exception 'revocation'; end if;
  perform public.share_point(ab,b,0,0);
  reset role;
  if not exists(select from tesou_private.point where duo=ab and expires between now()+interval '15 minutes' and clock_timestamp()+interval '15 minutes')
    then raise exception 'duration'; end if;
  update tesou_private.point set expires=now()-interval '1 second' where duo=ab;
  set local role authenticated;
  perform set_config('request.jwt.claim.sub',b::text,true);
  if exists(select from public.read_point(ab,a)) or exists(select from public.point_status()) then raise exception 'expiry'; end if;
  perform public.share_point(ab,a,0,0);
  perform public.disconnect_duo(ab,a);
  reset role;
  if exists(select from tesou_private.point where duo=ab) then raise exception 'removal'; end if;
end $$;
select 'ok' as point_test;
rollback;
