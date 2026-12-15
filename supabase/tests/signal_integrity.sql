-- Synthetic identities only. Nothing is retained after this transaction.
begin;
do $$
declare
  a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); c uuid := gen_random_uuid();
  code text; signal_id uuid; duo_id uuid; original_time timestamptz;
  actor uuid; column_name text; table_name text; changed integer;
begin
  insert into auth.users(id,is_anonymous) values(a,true),(b,true),(c,true);
  select pairing_code into strict code from public.profiles where user_id=b;
  set local role authenticated;
  perform set_config('request.jwt.claim.sub',a::text,true);
  duo_id := public.connect_by_code(code);
  insert into public.signals(sender_id,recipient_id,type) values(a,b,'hello')
    returning id,sent_at into signal_id,original_time;

  -- Neither participant may rewrite the sender, recipient, message or time.
  foreach actor in array array[b,a] loop
    perform set_config('request.jwt.claim.sub',actor::text,true);
    foreach column_name in array array['id','sender_id','recipient_id','type','sent_at'] loop
      begin
        execute format('update public.signals set %I=%I where id=$1',column_name,column_name)
          using signal_id;
        raise exception 'signal column % is writable',column_name;
      exception when insufficient_privilege then null;
      end;
    end loop;
  end loop;

  -- The existing optional read marker remains available only to the recipient.
  perform set_config('request.jwt.claim.sub',b::text,true);
  update public.signals set read_at=clock_timestamp() where id=signal_id;
  get diagnostics changed = row_count;
  if changed<>1 then raise exception 'recipient cannot update read marker'; end if;
  perform set_config('request.jwt.claim.sub',a::text,true);
  update public.signals set read_at=null where id=signal_id;
  get diagnostics changed = row_count;
  if changed<>0 then raise exception 'sender changed recipient read marker'; end if;
  perform set_config('request.jwt.claim.sub',c::text,true);
  if exists(select from public.signals where id=signal_id) then raise exception 'third party can read'; end if;
  update public.signals set read_at=null where id=signal_id;
  get diagnostics changed = row_count;
  if changed<>0 then raise exception 'third party changed read marker'; end if;

  perform set_config('request.jwt.claim.sub',b::text,true);
  perform public.disconnect_duo(duo_id,a);
  update public.signals set read_at=null where id=signal_id;
  get diagnostics changed = row_count;
  if changed<>0 then raise exception 'inactive duo changed read marker'; end if;

  reset role;
  if not exists(select from public.signals where id=signal_id and sender_id=a
    and recipient_id=b and type='hello' and sent_at=original_time and read_at is not null)
  then raise exception 'original signal was not preserved'; end if;

  foreach table_name in array array['public.profiles','public.connections','public.signals',
      'public.push_devices','public.push_claims'] loop
    if has_table_privilege('anon',table_name,'TRUNCATE,REFERENCES,TRIGGER')
       or has_table_privilege('authenticated',table_name,'TRUNCATE,REFERENCES,TRIGGER')
    then raise exception 'unneeded administrative privilege on %',table_name; end if;
  end loop;
end $$;
select 'ok' as signal_integrity;
rollback;
