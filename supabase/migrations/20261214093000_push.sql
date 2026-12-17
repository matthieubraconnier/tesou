create table public.push_devices (
  user_id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  token text not null unique check (length(token) between 32 and 4096)
);
alter table public.push_devices enable row level security;
revoke all on public.push_devices from public, anon, authenticated;
grant select,insert,update,delete on public.push_devices to authenticated;
grant select,update,delete on public.push_devices to service_role;
create policy manage_own_device on public.push_devices for all to authenticated
using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create table public.push_claims (
  signal_id uuid primary key references public.signals(id) on delete cascade,
  claimed_at timestamptz not null default now()
);
alter table public.push_claims enable row level security;
revoke all on public.push_claims from public, anon, authenticated;
grant select,insert,delete on public.push_claims to service_role;

-- Only the server can resolve a recipient. Bound to the authenticated sender.
create function public.claim_here_push(p_id uuid, p_sender uuid)
returns text language plpgsql security invoker set search_path = '' as $$
declare peer uuid; device text;
begin
  select s.recipient_id into peer from public.signals s
  where s.id=p_id and s.sender_id=p_sender and s.type='here'
    and s.sent_at between now()-interval '2 minutes' and now()+interval '5 seconds'
    and exists (select from public.connections c where
      (c.user_a,c.user_b) in ((s.sender_id,s.recipient_id),(s.recipient_id,s.sender_id)));
  if peer is null then return null; end if;
  select token into device from public.push_devices where user_id=peer for update;
  if device is null then return null; end if;
  if exists (select from public.push_claims pc join public.signals s on pc.signal_id=s.id
    where s.sender_id=p_sender and s.recipient_id=peer and pc.claimed_at>now()-interval '30 seconds')
    then return null; end if;
  insert into public.push_claims(signal_id) values(p_id) on conflict do nothing;
  if not found then return null; end if;
  return device;
end $$;
revoke all on function public.claim_here_push(uuid,uuid) from public,anon,authenticated;
grant execute on function public.claim_here_push(uuid,uuid) to service_role;
