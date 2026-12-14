begin;
do $$
declare
  a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid();
  code text; reply public.tesou_signal_type; i integer:=0;
begin
  insert into auth.users(id,is_anonymous) values(a,true),(b,true),(c,true);
  select pairing_code into strict code from public.profiles where user_id=b;
  set local role authenticated;
  perform set_config('request.jwt.claim.sub',a::text,true);
  perform public.connect_by_code(code);
  insert into public.signals(sender_id,recipient_id,type,sent_at)
    values(a,b,'leaving',now()-interval '10 minutes'),(a,b,'where_are_you',now());
  perform set_config('request.jwt.claim.sub',b::text,true);
  if not exists(select from public.duo_summary_v2() where peer=a
      and last_kind='where_are_you' and incoming_kind='leaving') or
     not exists(select from public.duo_summary() where peer=a and last_kind='leaving')
  then raise exception 'request or compatibility failed'; end if;
  if exists(select from public.signals where sender_id=b) then raise exception 'automatic reply'; end if;
  foreach reply in array array['here','at_home','at_school','on_my_way']::public.tesou_signal_type[] loop
    i:=i+1;
    perform set_config('request.jwt.claim.sub',b::text,true);
    insert into public.signals(sender_id,recipient_id,type,sent_at)
      values(b,a,reply,now()-interval '1 minute'+i*interval '1 second');
    perform set_config('request.jwt.claim.sub',a::text,true);
    if not exists(select from public.duo_summary_v2() where peer=b
        and last_kind=reply::text and incoming_kind is null and outgoing_kind='leaving')
    then raise exception 'reply or trip failed'; end if;
  end loop;
  perform set_config('request.jwt.claim.sub',c::text,true);
  if exists(select from public.duo_summary_v2()) or exists(select from public.signals)
  then raise exception 'unrelated visibility'; end if;
  begin
    insert into public.signals(sender_id,recipient_id,type) values(c,b,'where_are_you');
    raise exception 'unrelated request';
  exception when insufficient_privilege then null; end;
end $$;
select 'ok' as where_signs;
rollback;
