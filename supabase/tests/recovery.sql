begin;
do $$
declare new_token text:=gen_random_uuid()::text; sig uuid; a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid();
  e uuid:=gen_random_uuid(); second_link uuid; d uuid:=gen_random_uuid(); pairing text; original text; first_key text; k text; link uuid;
begin
insert into auth.users(id,is_anonymous) values(a,true),(b,true),(c,true),(d,true),(e,true);
select pairing_code into original from public.profiles where user_id=a;
select pairing_code into pairing from public.profiles where user_id=b;
set local role authenticated;
perform set_config('request.jwt.claim.sub',a::text,true);
link:=public.connect_by_code(pairing);
reset role;
select pairing_code into pairing from public.profiles where user_id=e;
set local role authenticated;
second_link:=public.connect_by_code(pairing);
insert into public.signals(sender_id,recipient_id,type) values(a,e,'leaving');
perform set_config('request.jwt.claim.sub',e::text,true);
insert into public.signals(sender_id,recipient_id,type) values(e,a,'arrived');
perform set_config('request.jwt.claim.sub',a::text,true);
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
-- Simulate loss of the server response, then read the profile separately.
perform public.restore_duos(k);
if (select pairing_code from public.profiles where user_id=c) is distinct from original
then raise exception 'code'; end if;
if (select count(*) from public.duo_summary())<>2
or not exists(select from public.duo_summary() where duo_id=second_link and peer=e
  and incoming_kind='arrived' and outgoing_kind='leaving')
or not exists(select from public.duo_summary() where duo_id=link and peer=b and last_kind='here')
then raise exception 'duo mixup'; end if;
begin perform public.restore_duos(k); raise exception 'retry';
exception when raise_exception then if sqlerrm<>'invalid recovery' then raise; end if; end;
if (select count(*) from public.signals)<>4 or not exists(select from public.connections where id=link)
then raise exception 'lost data'; end if;
perform set_config('request.jwt.claim.sub',a::text,true);
if exists(select from public.connections) or exists(select from public.signals)
  or exists(select from public.push_devices) then raise exception 'old access'; end if;
-- Check each peer sees only its own journal and can still signal the new device.
perform set_config('request.jwt.claim.sub',e::text,true);
if (select count(*) from public.signals)<>2 or not exists(
  select from public.duo_summary() where peer=c and duo_id=second_link
  and incoming_kind='leaving' and outgoing_kind='arrived')
then raise exception 'peer journal'; end if;
perform set_config('request.jwt.claim.sub',c::text,true);
insert into public.push_devices(user_id,token) values(c,new_token);
perform set_config('request.jwt.claim.sub',b::text,true);
insert into public.signals(sender_id,recipient_id,type) values(b,c,'hello') returning id into sig;
reset role;
set local role service_role;
if public.claim_here_push(sig,b) is distinct from new_token then raise exception 'wrong device'; end if;
if public.claim_here_push(sig,b) is not null then raise exception 'duplicate push'; end if;
reset role;
set local role authenticated;
perform set_config('request.jwt.claim.sub',d::text,true);
begin perform public.restore_duos(k); raise exception 'replay';
exception when raise_exception then if sqlerrm<>'invalid recovery' then raise; end if; end;
end $$;
select 'ok' as recovery;
rollback;
