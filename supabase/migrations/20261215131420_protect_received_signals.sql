-- RLS chooses which rows may be updated; column grants choose what may change.
-- Filename aligned with the version recorded by the hosted migration service.
-- Keep the optional recipient read marker, while making received signs immutable.
revoke update on public.signals from public, anon, authenticated;
revoke update (id, sender_id, recipient_id, type, sent_at, read_at)
  on public.signals from public, anon, authenticated;
grant update (read_at) on public.signals to authenticated;

-- Application roles do not administer tables. These privileges are unnecessary
-- for the existing RLS policies, foreign keys and server-owned trigger functions.
revoke truncate, references, trigger on
  public.profiles, public.connections, public.signals,
  public.push_devices, public.push_claims
  from public, anon, authenticated;

notify pgrst, 'reload schema';
