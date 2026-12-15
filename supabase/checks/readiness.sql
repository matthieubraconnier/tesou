-- Read-only preflight. Returns catalog/configuration checks, never user data.
-- PASS means the named check passed, not that a physical-device test passed.
begin read only;
set local statement_timeout = '5s';
with
app_tables(name) as (values
  ('public.profiles'), ('public.connections'), ('public.signals'),
  ('public.push_devices'), ('public.push_claims')),
private_tables(name) as (values ('tesou_private.point'), ('tesou_private.recovery')),
app_rpc(signature) as (values
  ('public.connect_by_code(text)'), ('public.disconnect_duo(uuid,uuid)'),
  ('public.duo_summary_v3()'), ('public.issue_recovery()'),
  ('public.restore_duos(text)'), ('public.share_point(uuid,uuid,double precision,double precision)'),
  ('public.read_point(uuid,uuid)'), ('public.point_status()'), ('public.revoke_point(uuid)')),
immutable_columns(name) as (values ('id'), ('sender_id'), ('recipient_id'), ('type'), ('sent_at')),
checks(name,ok) as (
  select 'rls:' || t.name, c.relrowsecurity
    from app_tables t left join pg_class c on c.oid=to_regclass(t.name)
  union all
  select 'private:' || t.name,
    c.relrowsecurity and not has_table_privilege('anon',c.oid,'SELECT,INSERT,UPDATE,DELETE')
    and not has_table_privilege('authenticated',c.oid,'SELECT,INSERT,UPDATE,DELETE')
    from private_tables t left join pg_class c on c.oid=to_regclass(t.name)
  union all
  select 'no_unauthenticated_data_access', bool_and(
    not has_table_privilege('anon',to_regclass(t.name),'SELECT,INSERT,UPDATE,DELETE')) from app_tables t
  union all
  select 'immutable_signal:' || name,
    not has_column_privilege('authenticated',to_regclass('public.signals'),name,'UPDATE')
    from immutable_columns
  union all
  select 'recipient_read_marker', has_column_privilege(
    'authenticated',to_regclass('public.signals'),'read_at','UPDATE')
  union all
  select 'no_table_administration', bool_and(
    not has_table_privilege('anon',to_regclass(t.name),'TRUNCATE,REFERENCES,TRIGGER')
    and not has_table_privilege('authenticated',to_regclass(t.name),'TRUNCATE,REFERENCES,TRIGGER'))
    from app_tables t
  union all
  select 'rpc:' || signature,
    has_function_privilege('authenticated',to_regprocedure(signature),'EXECUTE')
    and not has_function_privilege('anon',to_regprocedure(signature),'EXECUTE') from app_rpc
  union all
  select 'notification_lookup_service_only',
    has_function_privilege('service_role',to_regprocedure('public.claim_here_push(uuid,uuid)'),'EXECUTE')
    and not has_function_privilege('authenticated',to_regprocedure('public.claim_here_push(uuid,uuid)'),'EXECUTE')
    and not has_function_privilege('anon',to_regprocedure('public.claim_here_push(uuid,uuid)'),'EXECUTE')
  union all
  select 'active_duo_history', exists(select from pg_policies where schemaname='public'
    and tablename='signals' and policyname='signals_require_active_duo'
    and permissive='RESTRICTIVE' and cmd='ALL')
  union all
  select 'point_cleanup_scheduled', exists(select from cron.job where jobname='tesou_expire_points'
    and active and schedule='* * * * *'
    and command='delete from tesou_private.point where expires <= now()')
  union all
  select 'point_cleanup_recent_success', coalesce((
    select d.status='succeeded' and d.end_time>now()-interval '5 minutes'
    from cron.job_run_details d join cron.job j using(jobid)
    where j.jobname='tesou_expire_points' order by d.start_time desc limit 1), false)
)
select name as check_name, case when coalesce(ok,false) then 'PASS' else 'FAIL' end as status
from checks order by name;
rollback;
