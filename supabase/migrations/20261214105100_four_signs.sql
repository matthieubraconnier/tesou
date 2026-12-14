create or replace function public.claim_here_push(p_id uuid, p_sender uuid)
returns text language plpgsql security definer set search_path = '' as $$
declare peer uuid; device text;
begin
  select s.recipient_id into peer from public.signals s
  where s.id=p_id and s.sender_id=p_sender and s.type in ('here','hello','leaving','arrived')
    and s.sent_at between now()-interval '2 minutes' and now()+interval '5 seconds'
    and exists (select from public.connections c where
      (c.user_a,c.user_b) in ((s.sender_id,s.recipient_id),(s.recipient_id,s.sender_id)));
  if peer is null then return null; end if;
  select token into device from public.push_devices where user_id=peer for update;
  if device is null then return null; end if;
  if exists (select from public.push_claims pc join public.signals s on pc.signal_id=s.id
    where s.sender_id=p_sender and s.recipient_id=peer and s.type=(select type from public.signals where id=p_id) and pc.claimed_at>now()-interval '30 seconds')
    then return null; end if;
  insert into public.push_claims(signal_id) values(p_id) on conflict do nothing;
  if not found then return null; end if;
  return device;
end $$;
revoke all on function public.claim_here_push(uuid,uuid) from public,anon,authenticated;
grant execute on function public.claim_here_push(uuid,uuid) to service_role;
