-- One authenticated request, no location data or movement history.
create index if not exists signals_pair_recent_idx
on public.signals(sender_id, recipient_id, sent_at desc, id desc);

create function public.duo_summary()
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
      and s.type in ('hello','here','leaving','arrived')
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
revoke all on function public.duo_summary() from public,anon;
grant execute on function public.duo_summary() to authenticated;
