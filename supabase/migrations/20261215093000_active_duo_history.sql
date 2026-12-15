-- Keep the existing participant checks. A revoked duo cannot read or
-- update its history, even through clients that kept the previous peer ID.
create policy signals_require_active_duo on public.signals
as restrictive for all to authenticated
using (exists (
  select 1 from public.connections c
  where c.user_a=least(signals.sender_id,signals.recipient_id)
    and c.user_b=greatest(signals.sender_id,signals.recipient_id)
));
