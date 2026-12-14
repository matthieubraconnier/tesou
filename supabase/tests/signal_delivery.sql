begin;
do $$
declare
  a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid();
  code text; signal_id uuid:=gen_random_uuid();
begin
  insert into auth.users(id,is_anonymous) values(a,true),(b,true),(c,true);
  select pairing_code into strict code from public.profiles where user_id=b;
  set local role authenticated;
  perform set_config('request.jwt.claim.sub',a::text,true);
  perform public.connect_by_code(code);
  insert into public.signals(id,sender_id,recipient_id,type) values(signal_id,a,b,'hello');
  if not exists(select id from public.signals where id=signal_id
    and sender_id=a and recipient_id=b and type='hello')
  then raise exception 'missing confirmation'; end if;
  begin
    insert into public.signals(id,sender_id,recipient_id,type) values(signal_id,a,b,'hello');
    raise exception 'duplicate accepted';
  exception when unique_violation then null; end;
  perform set_config('request.jwt.claim.sub',b::text,true);
  if (select count(*) from public.signals where sender_id=a)<>1 then raise exception 'delivery'; end if;
  perform set_config('request.jwt.claim.sub',c::text,true);
  if exists(select from public.signals where id=signal_id) then raise exception 'unrelated'; end if;
end $$;
select 'ok' as signal_delivery;
rollback;
