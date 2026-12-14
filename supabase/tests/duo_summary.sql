begin;
do $$
declare
  a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid();
  code_a text; code_b text;
begin
  insert into auth.users(id,is_anonymous) values(a,true),(b,true),(c,true);
  select pairing_code into code_a from public.profiles where user_id=a;
  select pairing_code into code_b from public.profiles where user_id=b;
  set local role authenticated;
  perform set_config('request.jwt.claim.sub',a::text,true);
  perform public.connect_by_code(code_b);
  insert into public.signals(sender_id,recipient_id,type) values(a,b,'leaving');
  perform set_config('request.jwt.claim.sub',b::text,true);
  insert into public.signals(sender_id,recipient_id,type,sent_at)
    values(b,a,'arrived',now()-interval '5 seconds'),(b,a,'hello',now());
  perform set_config('request.jwt.claim.sub',c::text,true);
  if exists(select from public.duo_summary()) then raise exception 'unrelated'; end if;
  perform public.connect_by_code(code_a);
  if exists(select from public.duo_summary() where last_kind is not null or incoming_kind is not null
     or outgoing_kind is not null) then raise exception 'leak'; end if;
  perform set_config('request.jwt.claim.sub',a::text,true);
  if (select count(*) from public.duo_summary())<>2 or not exists(
    select from public.duo_summary() where peer=b and last_kind='hello'
      and incoming_kind='arrived' and outgoing_kind='leaving'
  ) then raise exception 'summary'; end if;
end $$;
select 'ok' as duo_summary;
rollback;
