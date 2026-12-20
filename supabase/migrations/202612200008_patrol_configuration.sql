-- F03.01: control points, private QR issuance/rotation, and immutable route revisions.
begin;
create table sv_private.patrol_points (
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,
 point_code text not null check(point_code ~ '^[A-Z0-9-]{1,32}$'),
 name text not null check(char_length(btrim(name)) between 1 and 100),
 instructions text not null default '' check(char_length(instructions)<=240),
 active boolean not null default true, revision integer not null default 1 check(revision>0),
 latitude double precision,longitude double precision,radius_m integer,
 created_at timestamptz not null default clock_timestamp(),updated_at timestamptz not null default clock_timestamp(),
 unique(organization_id,site_id,id),unique(organization_id,site_id,point_code),
 foreign key(organization_id,site_id) references public.sites(organization_id,id),
 check((latitude is null and longitude is null and radius_m is null) or
 (latitude is not null and longitude is not null and radius_m is not null and latitude between -90 and 90 and longitude between -180 and 180 and radius_m between 10 and 500))
);
create table sv_private.patrol_point_codes (
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,point_id uuid not null,
 code uuid not null unique default gen_random_uuid(),issued_at timestamptz not null default clock_timestamp(),revoked_at timestamptz,
 issued_by uuid not null,foreign key(organization_id,site_id,point_id) references sv_private.patrol_points(organization_id,site_id,id)
);
create unique index patrol_one_current_code on sv_private.patrol_point_codes(organization_id,point_id) where revoked_at is null;
create table sv_private.patrol_routes (
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,post_id uuid not null,
 enabled boolean not null default false,current_revision_id uuid,
 created_by uuid not null,created_at timestamptz not null default clock_timestamp(),
 unique(organization_id,site_id,id),
 foreign key(organization_id,site_id,post_id) references public.posts(organization_id,site_id,id)
);
create table sv_private.patrol_route_revisions (
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,route_id uuid not null,
 version integer not null check(version>0),name text not null check(char_length(btrim(name)) between 1 and 100),
 interval_minutes integer not null check(interval_minutes between 15 and 480),
 created_by uuid not null,created_at timestamptz not null default clock_timestamp(),
 unique(organization_id,site_id,route_id,id),unique(organization_id,site_id,id),unique(organization_id,route_id,version),
 foreign key(organization_id,site_id,route_id) references sv_private.patrol_routes(organization_id,site_id,id)
);
alter table sv_private.patrol_routes add constraint current_route_revision_fk foreign key(organization_id,site_id,id,current_revision_id)
 references sv_private.patrol_route_revisions(organization_id,site_id,route_id,id);
create table sv_private.patrol_route_steps (
 organization_id uuid not null,site_id uuid not null,revision_id uuid not null,
 position integer not null check(position between 1 and 50),point_id uuid not null,
 primary key(organization_id,revision_id,position),unique(organization_id,revision_id,point_id),
 foreign key(organization_id,site_id,revision_id) references sv_private.patrol_route_revisions(organization_id,site_id,id),
 foreign key(organization_id,site_id,point_id) references sv_private.patrol_points(organization_id,site_id,id)
);
create index patrol_points_by_site on sv_private.patrol_points(organization_id,site_id,active);
create index patrol_routes_by_post on sv_private.patrol_routes(organization_id,site_id,post_id,enabled);
create index patrol_steps_by_point on sv_private.patrol_route_steps(organization_id,point_id);
alter table sv_private.patrol_points enable row level security;
alter table sv_private.patrol_point_codes enable row level security;
alter table sv_private.patrol_routes enable row level security;
alter table sv_private.patrol_route_revisions enable row level security;
alter table sv_private.patrol_route_steps enable row level security;
revoke all on sv_private.patrol_points,sv_private.patrol_point_codes,sv_private.patrol_routes,sv_private.patrol_route_revisions,sv_private.patrol_route_steps from public,anon,authenticated,service_role;

create function sv_private.patrol_can_read_site(p_org uuid,p_site uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select sv_private.personnel_admin(p_org) or (sv_private.has_role(p_org,array['supervisor']) and exists(
 select 1 from public.site_assignments a where a.organization_id=p_org and a.site_id=p_site and a.user_id=auth.uid()))
$$;
-- A real row write (not just a read lock) serializes point lifecycle and route configuration even under snapshot isolation.
create function sv_private.patrol_lock_site(p_org uuid,p_site uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
 update public.sites s set name=s.name where s.organization_id=p_org and s.id=p_site;
 if not found then raise exception 'Invalid site' using errcode='22023';end if;
end $$;
create function sv_private.patrol_issue_code(p_org uuid,p_site uuid,p_point uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
 update sv_private.patrol_point_codes set revoked_at=clock_timestamp() where organization_id=p_org and point_id=p_point and revoked_at is null;
 insert into sv_private.patrol_point_codes(organization_id,site_id,point_id,issued_by) values(p_org,p_site,p_point,auth.uid());
end $$;

create function public.save_patrol_point(p_org uuid,p_site uuid,p_point uuid,p_expected integer,p_code text,p_name text,p_instructions text,p_lat double precision,p_lon double precision,p_radius integer) returns uuid
language plpgsql security definer set search_path='' as $$
declare v_id uuid;v_code text:=upper(btrim(p_code));v_name text:=btrim(p_name);v_notes text:=btrim(p_instructions);
begin
 if not sv_private.personnel_admin(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 perform sv_private.patrol_lock_site(p_org,p_site);
 if v_code is null or v_code !~ '^[A-Z0-9-]{1,32}$' or v_name is null or char_length(v_name) not between 1 and 100 or v_notes is null or char_length(v_notes)>240 then raise exception 'Invalid point' using errcode='22023';end if;
 if not(p_lat is null and p_lon is null and p_radius is null) and (p_lat is null or p_lon is null or p_radius is null or not(p_lat between -90 and 90 and p_lon between -180 and 180 and p_radius between 10 and 500)) then raise exception 'Invalid point location' using errcode='22023';end if;
 if p_point is null then
  if p_expected is not null then raise exception 'Unexpected revision' using errcode='22023';end if;
  if (select count(*) from sv_private.patrol_points p where p.organization_id=p_org and p.site_id=p_site)>=500 then raise exception 'Point capacity reached' using errcode='54000';end if;
  insert into sv_private.patrol_points(organization_id,site_id,point_code,name,instructions,latitude,longitude,radius_m)
  values(p_org,p_site,v_code,v_name,v_notes,p_lat,p_lon,p_radius) returning id into v_id;
  perform sv_private.patrol_issue_code(p_org,p_site,v_id);
 else
  update sv_private.patrol_points p set point_code=v_code,name=v_name,instructions=v_notes,latitude=p_lat,longitude=p_lon,radius_m=p_radius,
   revision=p.revision+1,updated_at=clock_timestamp() where p.organization_id=p_org and p.site_id=p_site and p.id=p_point and p.revision=p_expected returning p.id into v_id;
  if v_id is null then raise exception 'Point changed or unavailable' using errcode='40001';end if;
 end if;
 return v_id;
end $$;

create function public.set_patrol_point_active(p_org uuid,p_site uuid,p_point uuid,p_expected integer,p_active boolean) returns void
language plpgsql security definer set search_path='' as $$
declare v_point sv_private.patrol_points%rowtype;
begin
 if not sv_private.personnel_admin(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 perform sv_private.patrol_lock_site(p_org,p_site);
 if p_active is null then raise exception 'Invalid point state' using errcode='22023';end if;
 select * into v_point from sv_private.patrol_points p where p.organization_id=p_org and p.site_id=p_site and p.id=p_point and p.revision=p_expected;
 if not found then raise exception 'Point changed or unavailable' using errcode='40001';end if;
 if v_point.active=p_active then return;end if;
 if not p_active and exists(select 1 from sv_private.patrol_routes r join sv_private.patrol_route_steps s on s.organization_id=r.organization_id and s.revision_id=r.current_revision_id
 where r.organization_id=p_org and r.site_id=p_site and r.enabled and s.point_id=p_point) then raise exception 'Point is used by an active route' using errcode='55000';end if;
 update sv_private.patrol_points set active=p_active,revision=revision+1,updated_at=clock_timestamp() where id=p_point and organization_id=p_org;
 if p_active then perform sv_private.patrol_issue_code(p_org,p_site,p_point);
 else update sv_private.patrol_point_codes set revoked_at=clock_timestamp() where organization_id=p_org and point_id=p_point and revoked_at is null;
 end if;
end $$;

create function public.rotate_patrol_point_code(p_org uuid,p_site uuid,p_point uuid,p_expected integer) returns void
language plpgsql security definer set search_path='' as $$
begin
 if not sv_private.personnel_admin(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 perform sv_private.patrol_lock_site(p_org,p_site);
 update sv_private.patrol_points p set revision=p.revision+1,updated_at=clock_timestamp()
 where p.organization_id=p_org and p.site_id=p_site and p.id=p_point and p.revision=p_expected and p.active;
 if not found then raise exception 'Point changed or inactive' using errcode='40001';end if;
 perform sv_private.patrol_issue_code(p_org,p_site,p_point);
end $$;

create function public.save_patrol_route(p_org uuid,p_site uuid,p_post uuid,p_route uuid,p_expected uuid,p_name text,p_interval integer,p_points uuid[]) returns uuid
language plpgsql security definer set search_path='' as $$
declare v_route sv_private.patrol_routes%rowtype;v_id uuid;v_revision uuid;v_version integer:=1;v_count integer;
begin
 if not sv_private.personnel_admin(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 perform sv_private.patrol_lock_site(p_org,p_site);
 if p_name is null or char_length(btrim(p_name)) not between 1 and 100 or p_interval is null or p_interval not between 15 and 480 or p_points is null or array_ndims(p_points) is distinct from 1 or cardinality(p_points) not between 1 and 50 then raise exception 'Invalid route' using errcode='22023';end if;
 v_count:=cardinality(p_points);
 if (select count(distinct x) from unnest(p_points) x)<>v_count then raise exception 'Duplicate or missing point' using errcode='22023';end if;
 if (select count(*) from sv_private.patrol_points p where p.organization_id=p_org and p.site_id=p_site and p.active and p.id=any(p_points))<>v_count then raise exception 'Inactive or out-of-scope point' using errcode='22023';end if;
 if not exists(select 1 from public.posts p where p.organization_id=p_org and p.site_id=p_site and p.id=p_post) then raise exception 'Invalid post' using errcode='22023';end if;
 if p_route is null then
  if p_expected is not null then raise exception 'Unexpected route revision' using errcode='22023';end if;
  if (select count(*) from sv_private.patrol_routes r where r.organization_id=p_org and r.site_id=p_site)>=500 then raise exception 'Route capacity reached' using errcode='54000';end if;
  insert into sv_private.patrol_routes(organization_id,site_id,post_id,created_by) values(p_org,p_site,p_post,auth.uid()) returning id into v_id;
 else
  select * into v_route from sv_private.patrol_routes r where r.organization_id=p_org and r.site_id=p_site and r.post_id=p_post and r.id=p_route and r.current_revision_id=p_expected;
  if not found then raise exception 'Route changed or unavailable' using errcode='40001';end if;
  v_id:=v_route.id;
  select x.version+1 into v_version from sv_private.patrol_route_revisions x where x.id=v_route.current_revision_id;
 end if;
 insert into sv_private.patrol_route_revisions(organization_id,site_id,route_id,version,name,interval_minutes,created_by)
 values(p_org,p_site,v_id,v_version,btrim(p_name),p_interval,auth.uid()) returning id into v_revision;
 insert into sv_private.patrol_route_steps(organization_id,site_id,revision_id,position,point_id)
 select p_org,p_site,v_revision,sequence::integer,point from unnest(p_points) with ordinality as x(point,sequence);
 update sv_private.patrol_routes set current_revision_id=v_revision where id=v_id and organization_id=p_org;
 return v_id;
end $$;

create function public.set_patrol_route_enabled(p_org uuid,p_site uuid,p_route uuid,p_expected uuid,p_enabled boolean) returns void
language plpgsql security definer set search_path='' as $$
declare v_route sv_private.patrol_routes%rowtype;
begin
 if not sv_private.personnel_admin(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 perform sv_private.patrol_lock_site(p_org,p_site);
 if p_enabled is null then raise exception 'Invalid route state' using errcode='22023';end if;
 select * into v_route from sv_private.patrol_routes r where r.organization_id=p_org and r.site_id=p_site and r.id=p_route and r.current_revision_id=p_expected;
 if not found then raise exception 'Route changed or unavailable' using errcode='40001';end if;
 if p_enabled and (not exists(select 1 from sv_private.patrol_route_steps s where s.organization_id=p_org and s.revision_id=p_expected)
 or exists(select 1 from sv_private.patrol_route_steps s join sv_private.patrol_points p on p.organization_id=s.organization_id and p.site_id=s.site_id and p.id=s.point_id
 where s.organization_id=p_org and s.revision_id=p_expected and not p.active)) then raise exception 'Route contains inactive points' using errcode='55000';end if;
 update sv_private.patrol_routes set enabled=p_enabled where organization_id=p_org and id=p_route;
end $$;

create function public.list_patrol_points(p_org uuid,p_site uuid default null)
returns table(point_id uuid,site_id uuid,site_name text,point_code text,name text,instructions text,active boolean,revision integer,
 has_location boolean,latitude double precision,longitude double precision,radius_m integer,used_by_active_route boolean)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.has_role(p_org,array['owner','admin','supervisor']) then raise exception 'Forbidden' using errcode='42501';end if;
 return query select p.id,p.site_id,s.name,p.point_code,p.name,p.instructions,p.active,p.revision,p.radius_m is not null,
 case when sv_private.personnel_admin(p_org) then p.latitude end,case when sv_private.personnel_admin(p_org) then p.longitude end,case when sv_private.personnel_admin(p_org) then p.radius_m end,
 exists(select 1 from sv_private.patrol_routes r join sv_private.patrol_route_steps x on x.organization_id=r.organization_id and x.revision_id=r.current_revision_id where r.organization_id=p_org and r.enabled and x.point_id=p.id)
 from sv_private.patrol_points p join public.sites s on s.organization_id=p.organization_id and s.id=p.site_id
 where p.organization_id=p_org and (p_site is null or p.site_id=p_site) and sv_private.patrol_can_read_site(p_org,p.site_id)
 order by s.name,p.point_code,p.id limit 501;
end $$;

create function public.list_patrol_routes(p_org uuid,p_site uuid default null)
returns table(route_id uuid,site_id uuid,site_name text,post_id uuid,post_name text,revision_id uuid,version integer,name text,interval_minutes integer,enabled boolean,point_ids uuid[],point_labels text[])
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.has_role(p_org,array['owner','admin','supervisor']) then raise exception 'Forbidden' using errcode='42501';end if;
 return query select r.id,r.site_id,si.name,r.post_id,po.name,v.id,v.version,v.name,v.interval_minutes,r.enabled,
 array(select s.point_id from sv_private.patrol_route_steps s where s.organization_id=p_org and s.revision_id=v.id order by s.position),
 array(select p.point_code||' · '||p.name from sv_private.patrol_route_steps s join sv_private.patrol_points p on p.organization_id=s.organization_id and p.site_id=s.site_id and p.id=s.point_id where s.organization_id=p_org and s.revision_id=v.id order by s.position)
 from sv_private.patrol_routes r join sv_private.patrol_route_revisions v on v.organization_id=r.organization_id and v.id=r.current_revision_id
 join public.sites si on si.organization_id=r.organization_id and si.id=r.site_id join public.posts po on po.organization_id=r.organization_id and po.id=r.post_id
 where r.organization_id=p_org and (p_site is null or r.site_id=p_site) and sv_private.patrol_can_read_site(p_org,r.site_id)
 order by si.name,po.name,v.name,r.id limit 501;
end $$;


create function public.list_patrol_route_history(p_org uuid,p_route uuid)
returns table(route_id uuid,revision_id uuid,version integer,name text,interval_minutes integer,created_at timestamptz,current_revision boolean,point_ids uuid[],point_labels text[],site_name text,post_name text)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.has_role(p_org,array['owner','admin','supervisor']) then raise exception 'Forbidden' using errcode='42501';end if;
 return query select r.id,v.id,v.version,v.name,v.interval_minutes,v.created_at,v.id=r.current_revision_id,
 array(select s.point_id from sv_private.patrol_route_steps s where s.organization_id=p_org and s.revision_id=v.id order by s.position),
 array(select p.point_code||' · '||p.name from sv_private.patrol_route_steps s join sv_private.patrol_points p on p.organization_id=s.organization_id and p.site_id=s.site_id and p.id=s.point_id where s.organization_id=p_org and s.revision_id=v.id order by s.position),
 si.name,po.name
 from sv_private.patrol_routes r join sv_private.patrol_route_revisions v on v.organization_id=r.organization_id and v.route_id=r.id
 join public.sites si on si.organization_id=r.organization_id and si.id=r.site_id join public.posts po on po.organization_id=r.organization_id and po.id=r.post_id
 where r.organization_id=p_org and r.id=p_route and sv_private.patrol_can_read_site(p_org,r.site_id)
 order by v.version desc limit 51;
end $$;
revoke all on function public.list_patrol_route_history(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.list_patrol_route_history(uuid,uuid) to authenticated;

-- Print returns only the requested active codes. The public QR payload is not a credential/session.
create function public.patrol_print_codes(p_org uuid,p_site uuid,p_points uuid[])
returns table(point_id uuid,point_code text,name text,site_name text,code uuid,issued_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
declare v_count integer;
begin
 if not sv_private.personnel_admin(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_points is null or array_ndims(p_points) is distinct from 1 or cardinality(p_points) not between 1 and 100 then raise exception 'Select 1 to 100 points' using errcode='22023';end if;
 v_count:=cardinality(p_points);
 if (select count(distinct x) from unnest(p_points) x)<>v_count then raise exception 'Duplicate point' using errcode='22023';end if;
 if (select count(*) from sv_private.patrol_points p join sv_private.patrol_point_codes c on c.organization_id=p.organization_id and c.site_id=p.site_id and c.point_id=p.id and c.revoked_at is null
 where p.organization_id=p_org and p.site_id=p_site and p.active and p.id=any(p_points))<>v_count then raise exception 'Unavailable point' using errcode='22023';end if;
 return query select p.id,p.point_code,p.name,s.name,c.code,c.issued_at from unnest(p_points) with ordinality as x(id,position)
 join sv_private.patrol_points p on p.organization_id=p_org and p.site_id=p_site and p.id=x.id and p.active
 join sv_private.patrol_point_codes c on c.organization_id=p.organization_id and c.point_id=p.id and c.revoked_at is null
 join public.sites s on s.organization_id=p.organization_id and s.id=p.site_id order by x.position;
end $$;

create function public.check_patrol_point_code(p_org uuid,p_code uuid)
returns table(point_id uuid,point_code text,name text,site_name text,status text)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.has_role(p_org,array['owner','admin','supervisor']) then raise exception 'Forbidden' using errcode='42501';end if;
 return query select p.id,p.point_code,p.name,s.name,case when not p.active or c.revoked_at is not null then 'revoked' else 'valid' end
 from sv_private.patrol_point_codes c join sv_private.patrol_points p on p.organization_id=c.organization_id and p.id=c.point_id
 join public.sites s on s.organization_id=p.organization_id and s.id=p.site_id
 where c.organization_id=p_org and c.code=p_code and sv_private.patrol_can_read_site(p_org,p.site_id);
end $$;

create function sv_private.audit_patrol_configuration() returns trigger
language plpgsql security definer set search_path='' as $$
declare r jsonb;d jsonb;v_id text;
begin
 if tg_op='UPDATE' and old is not distinct from new then return new;end if;
 r:=to_jsonb(new);v_id:=r->>'id';
 if tg_table_name='patrol_points' then d:=jsonb_build_object('site_id',r->>'site_id','revision',r->>'revision','active',r->'active');
 elsif tg_table_name='patrol_point_codes' then d:=jsonb_build_object('point_id',r->>'point_id','revoked',r->>'revoked_at' is not null);
 elsif tg_table_name='patrol_routes' then d:=jsonb_build_object('site_id',r->>'site_id','post_id',r->>'post_id','enabled',r->'enabled','revision_id',r->>'current_revision_id');
 else d:=jsonb_build_object('route_id',r->>'route_id','version',r->'version');end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details) values((r->>'organization_id')::uuid,'tenant',auth.uid(),lower(tg_op),tg_table_name,v_id,d);
 return new;
end $$;
create trigger audit_patrol_point after insert or update on sv_private.patrol_points for each row execute function sv_private.audit_patrol_configuration();
create trigger audit_patrol_code after insert or update on sv_private.patrol_point_codes for each row execute function sv_private.audit_patrol_configuration();
create trigger audit_patrol_route after insert or update on sv_private.patrol_routes for each row execute function sv_private.audit_patrol_configuration();
create trigger audit_patrol_revision after insert on sv_private.patrol_route_revisions for each row execute function sv_private.audit_patrol_configuration();

revoke all on function sv_private.patrol_can_read_site(uuid,uuid),sv_private.patrol_lock_site(uuid,uuid),sv_private.patrol_issue_code(uuid,uuid,uuid),sv_private.audit_patrol_configuration() from public,anon,authenticated,service_role;
revoke all on function public.save_patrol_point(uuid,uuid,uuid,integer,text,text,text,double precision,double precision,integer),public.set_patrol_point_active(uuid,uuid,uuid,integer,boolean),public.rotate_patrol_point_code(uuid,uuid,uuid,integer),public.save_patrol_route(uuid,uuid,uuid,uuid,uuid,text,integer,uuid[]),public.set_patrol_route_enabled(uuid,uuid,uuid,uuid,boolean),public.list_patrol_points(uuid,uuid),public.list_patrol_routes(uuid,uuid),public.patrol_print_codes(uuid,uuid,uuid[]),public.check_patrol_point_code(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.save_patrol_point(uuid,uuid,uuid,integer,text,text,text,double precision,double precision,integer),public.set_patrol_point_active(uuid,uuid,uuid,integer,boolean),public.rotate_patrol_point_code(uuid,uuid,uuid,integer),public.save_patrol_route(uuid,uuid,uuid,uuid,uuid,text,integer,uuid[]),public.set_patrol_route_enabled(uuid,uuid,uuid,uuid,boolean),public.list_patrol_points(uuid,uuid),public.list_patrol_routes(uuid,uuid),public.patrol_print_codes(uuid,uuid,uuid[]),public.check_patrol_point_code(uuid,uuid) to authenticated;
commit;
