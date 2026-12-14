alter function public.claim_here_push(uuid,uuid) security definer; revoke all on public.push_claims from service_role; revoke update,insert on public.push_devices from service_role;
