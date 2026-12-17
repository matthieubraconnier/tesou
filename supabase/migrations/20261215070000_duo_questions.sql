-- Keep the existing summaries available to older clients.
create function public.duo_summary_v3()
returns table(duo_id uuid, peer uuid, last_kind text, last_at timestamptz,
              incoming_kind text, incoming_at timestamptz,
              outgoing_kind text, outgoing_at timestamptz,
              question_at timestamptz)
language sql stable security invoker set search_path = '' as $$
  select d.*, q.sent_at
  from public.duo_summary_v2() d
  left join lateral (
    select recent.sent_at
    from (
      select s.sender_id,s.type,s.sent_at,s.id
      from public.signals s
      where (s.sender_id=d.peer and s.recipient_id=auth.uid())
         or (s.sender_id=auth.uid() and s.recipient_id=d.peer)
      order by s.sent_at desc,s.id desc limit 30
    ) recent
    where recent.sender_id=d.peer and recent.type='where_are_you'
      and not exists (
        select from public.signals r
        where r.sender_id=auth.uid() and r.recipient_id=d.peer
          and r.type in ('at_home','at_school','on_my_way')
          and r.sent_at>recent.sent_at
      )
    order by recent.sent_at desc,recent.id desc limit 1
  ) q on true;
$$;
revoke all on function public.duo_summary_v3() from public,anon;
grant execute on function public.duo_summary_v3() to authenticated;
