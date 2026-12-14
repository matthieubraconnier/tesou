begin;
do $$
declare kind public.tesou_signal_type; a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid(); pairing text; sig uuid; tok text:=gen_random_uuid()::text;
begin
insert into auth.users(id,is_anonymous) values(a,true),(b,true),(c,true);
select pairing_code into strict pairing from public.profiles where user_id=b;
set local role authenticated;
perform set_config('request.jwt.claim.sub',b::text,true);
insert into public.push_devices(user_id,token) values(b,tok);
perform set_config('request.jwt.claim.sub',a::text,true);
perform public.connect_by_code(pairing);
if exists(select from public.push_devices where user_id=b) or has_function_privilege('authenticated','public.claim_here_push(uuid,uuid)','execute') then raise exception 'privacy';end if;
foreach kind in array array['here','leaving','hello','arrived','where_are_you','at_home','at_school','on_my_way']::public.tesou_signal_type[] loop
reset role;
set local role authenticated;
insert into public.signals(sender_id,recipient_id,type) values(a,b,kind) returning id into sig;
reset role;
set local role service_role;
if public.claim_here_push(sig,c) is not null then raise exception 'spoof'; end if;
if public.claim_here_push(sig,a) is distinct from tok then raise exception 'delivery';end if;
if public.claim_here_push(sig,a) is not null then raise exception 'duplicate';end if;
end loop;
end $$;
select 'ok' as test;
rollback;
