begin;
do $$
declare
  a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid();
  code text; t timestamptz:=now()-interval '10 minutes';
begin
  insert into auth.users(id,is_anonymous) values(a,true),(b,true),(c,true);
  select pairing_code into strict code from public.profiles where user_id=b;
  set local role authenticated;
  perform set_config('request.jwt.claim.sub',a::text,true);
  perform public.connect_by_code(code);
  insert into public.signals(sender_id,recipient_id,type,sent_at) values
    (a,b,'where_are_you',t),(a,b,'hello',t+interval '1 minute');
  perform set_config('request.jwt.claim.sub',b::text,true);
  if not exists(select from public.duo_summary_v3() where peer=a and last_kind='hello' and question_at=t)
  then raise exception 'question lost'; end if;
  insert into public.signals(sender_id,recipient_id,type,sent_at) values(b,a,'at_home',t+interval '2 minutes');
  if exists(select from public.duo_summary_v3() where question_at is not null)
  then raise exception 'answer ignored'; end if;
  perform set_config('request.jwt.claim.sub',a::text,true);
  insert into public.signals(sender_id,recipient_id,type,sent_at) values(a,b,'where_are_you',t+interval '3 minutes');
  perform set_config('request.jwt.claim.sub',b::text,true);
  if not exists(select from public.duo_summary_v3() where question_at=t+interval '3 minutes')
  then raise exception 'next question lost'; end if;
  perform set_config('request.jwt.claim.sub',a::text,true);
  insert into public.signals(sender_id,recipient_id,type,sent_at)
    select a,b,'hello',t+interval '4 minutes'+n*interval '1 second' from generate_series(1,30) n;
  perform set_config('request.jwt.claim.sub',b::text,true);
  if exists(select from public.duo_summary_v3() where question_at is not null)
  then raise exception 'old question'; end if;
  perform set_config('request.jwt.claim.sub',c::text,true);
  if exists(select from public.duo_summary_v3()) then raise exception 'third party'; end if;
end $$;
select 'ok' as duo_questions;
rollback;
