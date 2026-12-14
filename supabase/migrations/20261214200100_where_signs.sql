create function public.duo_summary_v2()
returns table(duo_id uuid, peer uuid, last_kind text, last_at timestamptz,
              incoming_kind text, incoming_at timestamptz,
              outgoing_kind text, outgoing_at timestamptz)
language sql stable security invoker set search_path = '' as $$
  with mine as (
    select c.id, c.created_at, auth.uid() as me,
           case when c.user_a=auth.uid() then c.user_b else c.user_a end as other_id
    from public.connections c where auth.uid() in (c.user_a,c.user_b)
  )
  select m.id, m.other_id, recent.type::text, recent.sent_at,
         received.type::text, received.sent_at, sent.type::text, sent.sent_at
  from mine m
  left join lateral (
    select s.type,s.sent_at from public.signals s
    where s.sender_id=m.other_id and s.recipient_id=m.me
      and s.type in ('hello','here','leaving','arrived','where_are_you','at_home','at_school','on_my_way')
    order by s.sent_at desc,s.id desc limit 1
  ) recent on true
  left join lateral (
    select s.type,s.sent_at from public.signals s
    where s.sender_id=m.other_id and s.recipient_id=m.me and s.type in ('leaving','arrived')
    order by s.sent_at desc,s.id desc limit 1
  ) received on true
  left join lateral (
    select s.type,s.sent_at from public.signals s
    where s.sender_id=m.me and s.recipient_id=m.other_id and s.type in ('leaving','arrived')
    order by s.sent_at desc,s.id desc limit 1
  ) sent on true
  order by m.created_at,m.id;
$$;
revoke all on function public.duo_summary_v2() from public,anon;
grant execute on function public.duo_summary_v2() to authenticated;

create or replace function public.claim_here_push(p_id uuid, p_sender uuid)
returns text language plpgsql security definer set search_path = '' as $$
declare peer uuid; device text;
begin
  select s.recipient_id into peer from public.signals s
  where s.id=p_id and s.sender_id=p_sender and s.type in ('here','hello','leaving','arrived','where_are_you','at_home','at_school','on_my_way')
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
