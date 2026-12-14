begin;
do $$
declare a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid();
  d uuid:=gen_random_uuid(); pairing text; original text; first_key text; k text; link uuid;
begin
insert into auth.users(id,is_anonymous) values(a,true),(b,true),(c,true),(d,true);
select pairing_code into original from public.profiles where user_id=a;
select pairing_code into pairing from public.profiles where user_id=b;
set local role authenticated;
perform set_config('request.jwt.claim.sub',a::text,true);
link:=public.connect_by_code(pairing);
insert into public.signals(sender_id,recipient_id,type) values(a,b,'hello');
insert into public.push_devices(user_id,token) values(a,gen_random_uuid()::text);
first_key:=public.issue_recovery();
k:=public.issue_recovery();
perform set_config('request.jwt.claim.sub',b::text,true);
insert into public.signals(sender_id,recipient_id,type) values(b,a,'here');
begin perform public.restore_duos(k); raise exception 'overwrite';
exception when raise_exception then if sqlerrm<>'destination not empty' then raise; end if; end;
perform set_config('request.jwt.claim.sub',c::text,true);
begin perform public.restore_duos(first_key); raise exception 'rotated';
exception when raise_exception then if sqlerrm<>'invalid recovery' then raise; end if; end;
if public.restore_duos(k) is distinct from original then raise exception 'code'; end if;
if (select count(*) from public.signals)<>2 or not exists(select from public.connections where id=link)
then raise exception 'lost data'; end if;
perform set_config('request.jwt.claim.sub',a::text,true);
if exists(select from public.connections) or exists(select from public.signals)
  or exists(select from public.push_devices) then raise exception 'old access'; end if;
perform set_config('request.jwt.claim.sub',d::text,true);
begin perform public.restore_duos(k); raise exception 'replay';
exception when raise_exception then if sqlerrm<>'invalid recovery' then raise; end if; end;
end $$;
select 'ok' as recovery;
rollback;
