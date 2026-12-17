create extension if not exists pg_cron;
create table tesou_private.point (
  duo uuid not null references public.connections(id) on delete cascade,
  owner_id uuid not null references public.profiles(user_id) on delete cascade,
  viewer uuid not null references public.profiles(user_id) on delete cascade,
  lat double precision not null check (lat between -90 and 90),
  lon double precision not null check (lon between -180 and 180),
  expires timestamptz not null,
  primary key (duo,owner_id)
);
alter table tesou_private.point enable row level security;
revoke all on tesou_private.point from public,anon,authenticated;
create index point_expiry on tesou_private.point(expires);

-- A profile transfer must never transfer a live share.
create function tesou_private.clear_point() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  delete from tesou_private.point where duo=old.id;
  return new;
end $$;
create trigger clear_point_on_transfer after update on public.connections
for each row when (old.user_a<>new.user_a or old.user_b<>new.user_b)
execute function tesou_private.clear_point();

create function public.share_point(duo_id uuid, peer uuid, latitude double precision, longitude double precision)
returns uuid language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); sig uuid;
begin
  perform 1 from public.connections where id=duo_id and
    ((user_a=me and user_b=peer) or (user_b=me and user_a=peer)) for update;
  if not found then raise exception 'duo unavailable'; end if;
  insert into tesou_private.point values(duo_id,me,peer,latitude,longitude,clock_timestamp()+interval '15 minutes')
  on conflict(duo,owner_id) do update set lat=excluded.lat,lon=excluded.lon,
    viewer=excluded.viewer,expires=excluded.expires;
  insert into public.signals(sender_id,recipient_id,type) values(me,peer,'here') returning id into sig;
  return sig;
end $$;

create function public.revoke_point(duo_id uuid) returns void
language sql security definer set search_path='' as $$
  delete from tesou_private.point where duo=duo_id and owner_id=auth.uid();
$$;

create function public.read_point(duo_id uuid, peer uuid)
returns table(lat double precision,lon double precision)
language sql security definer set search_path='' as $$
  select p.lat,p.lon from tesou_private.point p join public.connections c on c.id=p.duo
  where p.duo=duo_id and p.viewer=auth.uid() and p.owner_id=peer and p.expires>clock_timestamp()
  and (c.user_a,c.user_b)=(least(p.owner_id,p.viewer),greatest(p.owner_id,p.viewer));
$$;

create function public.point_status()
returns table(duo_id uuid,mine boolean,expires timestamptz)
language sql security definer set search_path='' as $$
  select p.duo,p.owner_id=auth.uid(),p.expires from tesou_private.point p
  where auth.uid() in (p.owner_id,p.viewer) and p.expires>clock_timestamp();
$$;

revoke all on function public.share_point(uuid,uuid,double precision,double precision),
  public.read_point(uuid,uuid),public.revoke_point(uuid),public.point_status() from public,anon;
grant execute on function public.share_point(uuid,uuid,double precision,double precision),
  public.read_point(uuid,uuid),public.revoke_point(uuid),public.point_status() to authenticated;
select cron.schedule('tesou_expire_points','* * * * *',
  'delete from tesou_private.point where expires <= now()');
