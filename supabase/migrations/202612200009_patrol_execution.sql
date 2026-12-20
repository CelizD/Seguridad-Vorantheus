-- F03.02: online patrol runs tied to confirmed attendance, immutable point snapshots and ordered visits.
begin;
create table sv_private.patrol_runs (
 id uuid primary key, organization_id uuid not null, shift_id uuid not null, user_id uuid not null,
 site_id uuid not null, post_id uuid not null, route_id uuid not null, revision_id uuid not null,
 route_name text not null, route_version integer not null, interval_minutes integer not null,
 site_name text not null, post_name text not null, time_zone text not null,
 started_at timestamptz not null, status text not null default 'in_progress' check(status in ('in_progress','completed','incomplete')),
 closed_at timestamptz, close_request uuid, close_reason text check(close_reason in ('interrupted','shift_closed')),
 unique(organization_id,id),unique(organization_id,id,site_id),
 foreign key(organization_id,shift_id,user_id) references sv_private.work_shifts(organization_id,id,user_id),
 foreign key(organization_id,site_id,post_id) references public.posts(organization_id,site_id,id),
 foreign key(organization_id,site_id,route_id,revision_id) references sv_private.patrol_route_revisions(organization_id,site_id,route_id,id),
 check((status='in_progress' and closed_at is null and close_request is null and close_reason is null)
 or (status='completed' and closed_at is not null and close_request is not null and close_reason is null)
 or (status='incomplete' and closed_at is not null and close_request is not null and close_reason is not null)),
 check(closed_at is null or closed_at>=started_at)
);
create unique index patrol_one_open_run_per_shift on sv_private.patrol_runs(organization_id,shift_id) where status='in_progress';
create index patrol_run_recent on sv_private.patrol_runs(organization_id,started_at desc,id);
create index patrol_run_own on sv_private.patrol_runs(organization_id,user_id,started_at desc);
create index patrol_run_schedule on sv_private.patrol_runs(organization_id,shift_id,route_id,started_at desc);
create table sv_private.patrol_run_steps (
 organization_id uuid not null, run_id uuid not null, site_id uuid not null, position integer not null check(position between 1 and 50),
 point_id uuid not null, point_code text not null, name text not null, instructions text not null, point_revision integer not null,
 latitude double precision, longitude double precision, radius_m integer,
 primary key(organization_id,run_id,position), unique(organization_id,run_id,point_id),
 foreign key(organization_id,run_id,site_id) references sv_private.patrol_runs(organization_id,id,site_id),
 foreign key(organization_id,site_id,point_id) references sv_private.patrol_points(organization_id,site_id,id),
 check((latitude is null and longitude is null and radius_m is null) or (latitude is not null and longitude is not null and radius_m is not null and latitude between -90 and 90 and longitude between -180 and 180 and radius_m between 10 and 500))
);
alter table sv_private.patrol_point_codes add constraint patrol_point_code_tenant_id unique(organization_id,id);
create table sv_private.patrol_visits (
 id uuid primary key default gen_random_uuid(), organization_id uuid not null, run_id uuid not null, position integer not null,
 request_id uuid not null, qr_code_id uuid not null,
 recorded_at timestamptz not null,
 location_status text not null check(location_status in ('inside','outside','uncertain','missing','not_configured')),
 latitude numeric(8,5), longitude numeric(8,5), distance_m integer check(distance_m>=0), accuracy_m integer check(accuracy_m between 0 and 100000),
 unique(organization_id,run_id,position),unique(organization_id,run_id,request_id),
 foreign key(organization_id,run_id,position) references sv_private.patrol_run_steps(organization_id,run_id,position),
 foreign key(organization_id,qr_code_id) references sv_private.patrol_point_codes(organization_id,id),
 check((latitude is null and longitude is null and accuracy_m is null and location_status='missing' and distance_m is null)
 or (latitude is not null and longitude is not null and accuracy_m is not null and latitude between -90 and 90 and longitude between -180 and 180 and
 ((location_status='not_configured' and distance_m is null) or (location_status in ('inside','outside','uncertain') and distance_m is not null))))
);
alter table sv_private.patrol_runs enable row level security;
alter table sv_private.patrol_run_steps enable row level security;
alter table sv_private.patrol_visits enable row level security;
revoke all on sv_private.patrol_runs,sv_private.patrol_run_steps,sv_private.patrol_visits from public,anon,authenticated,service_role;

create function sv_private.patrol_is_operator(p_org uuid) returns boolean language sql stable security definer set search_path='' as $$
 select sv_private.has_role(p_org,array['guard','supervisor']) and sv_private.personnel_active(p_org,auth.uid())
$$;
create function sv_private.patrol_lock_actor(p_org uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 if not sv_private.patrol_is_operator(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 update public.organization_members m set status=m.status where m.organization_id=p_org and m.user_id=auth.uid();
 if not sv_private.patrol_is_operator(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
end $$;
-- A confirmed entry and no confirmed checkout are required. No unapproved offline attendance.
create function sv_private.patrol_shift_open(p_shift sv_private.work_shifts,p_now timestamptz) returns boolean
language sql stable set search_path='' as $$
 select p_shift.cancelled_at is null and p_now>=p_shift.starts_at and p_now<p_shift.ends_at
 and exists(select 1 from sv_private.attendance_events e where e.organization_id=p_shift.organization_id and e.shift_id=p_shift.id and e.kind='in' and e.recorded_at<=p_now)
 and not exists(select 1 from sv_private.attendance_events e where e.organization_id=p_shift.organization_id and e.shift_id=p_shift.id and e.kind='out')
$$;
create function sv_private.patrol_has_assignment(p_shift sv_private.work_shifts) returns boolean
language sql stable set search_path='' as $$
 select exists(select 1 from sv_private.personnel_posts a join public.site_assignments t on t.organization_id=a.organization_id and t.site_id=a.site_id and t.user_id=a.user_id
 where a.organization_id=p_shift.organization_id and a.user_id=p_shift.user_id and a.site_id=p_shift.site_id and a.post_id=p_shift.post_id)
$$;
create function sv_private.patrol_require_assignment(p_shift sv_private.work_shifts) returns void language plpgsql set search_path='' as $$
begin
 perform 1 from sv_private.personnel_posts a join public.site_assignments t on t.organization_id=a.organization_id and t.site_id=a.site_id and t.user_id=a.user_id
 where a.organization_id=p_shift.organization_id and a.user_id=p_shift.user_id and a.site_id=p_shift.site_id and a.post_id=p_shift.post_id for key share of a,t;
 if not found then raise exception 'Assignment withdrawn' using errcode='42501';end if;
end $$;

-- A reviewed checkout becomes effective when approved, not at its untrusted historic device time.
create function sv_private.patrol_shift_close_at(p_shift sv_private.work_shifts,p_now timestamptz) returns timestamptz
language sql stable set search_path='' as $$
 select least(p_shift.ends_at,p_now,coalesce(
  (select coalesce(a.decided_at,e.received_at) from sv_private.attendance_events e
   left join sv_private.attendance_operations a on a.organization_id=e.organization_id and a.event_id=e.id
   where e.organization_id=p_shift.organization_id and e.shift_id=p_shift.id and e.kind='out'),p_now))
$$;
-- Effective terminal state when a shift ends even without an explicit finish.
create view sv_private.patrol_run_summary as
 select r.*, p.display_name as guard_name, s.ends_at as shift_ends_at,
 case when r.status='in_progress' and not sv_private.patrol_shift_open(s,clock_timestamp()) then 'incomplete' else r.status end as effective_status,
 case when r.status='in_progress' and not sv_private.patrol_shift_open(s,clock_timestamp()) then greatest(r.started_at,sv_private.patrol_shift_close_at(s,clock_timestamp())) else r.closed_at end as effective_closed_at,
 case when r.status='in_progress' and not sv_private.patrol_shift_open(s,clock_timestamp()) then 'shift_closed' else r.close_reason end as effective_reason,
 (select count(*)::integer from sv_private.patrol_run_steps x where x.organization_id=r.organization_id and x.run_id=r.id) as total_points,
 (select count(*)::integer from sv_private.patrol_visits v where v.organization_id=r.organization_id and v.run_id=r.id) as visited_points,
 (select count(*)::integer from sv_private.patrol_visits v where v.organization_id=r.organization_id and v.run_id=r.id and v.location_status<>'inside') as unverified_points
 from sv_private.patrol_runs r join sv_private.work_shifts s on s.organization_id=r.organization_id and s.id=r.shift_id
 join sv_private.personnel_profiles p on p.organization_id=r.organization_id and p.user_id=r.user_id
;
revoke all on sv_private.patrol_run_summary from public,anon,authenticated,service_role;

create function public.list_patrol_run_options(p_org uuid)
returns table(shift_id uuid,site_name text,post_name text,route_id uuid,revision_id uuid,route_name text,route_version integer,interval_minutes integer,total_points integer,due_at timestamptz,can_start boolean,active_run_id uuid,time_zone text)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.patrol_is_operator(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 return query select s.id,si.name,po.name,r.id,v.id,v.name,v.version,v.interval_minutes,
 (select count(*)::integer from sv_private.patrol_route_steps x where x.organization_id=p_org and x.revision_id=v.id),
 coalesce(l.started_at+make_interval(mins=>l.interval_minutes),greatest(s.starts_at,i.recorded_at)) as due_at,
 a.id is null and clock_timestamp()>=coalesce(l.started_at+make_interval(mins=>l.interval_minutes),greatest(s.starts_at,i.recorded_at)) as can_start,a.id,s.time_zone
 from sv_private.work_shifts s
 join sv_private.attendance_events i on i.organization_id=s.organization_id and i.shift_id=s.id and i.kind='in'
 join sv_private.patrol_routes r on r.organization_id=s.organization_id and r.site_id=s.site_id and r.post_id=s.post_id and r.enabled
 join sv_private.patrol_route_revisions v on v.organization_id=r.organization_id and v.id=r.current_revision_id
 join public.sites si on si.organization_id=s.organization_id and si.id=s.site_id
 join public.posts po on po.organization_id=s.organization_id and po.id=s.post_id
 left join lateral(select x.started_at,x.interval_minutes from sv_private.patrol_runs x where x.organization_id=p_org and x.shift_id=s.id and x.route_id=r.id order by x.started_at desc,x.id desc limit 1) l on true
 left join sv_private.patrol_runs a on a.organization_id=s.organization_id and a.shift_id=s.id and a.status='in_progress'
 where s.organization_id=p_org and s.user_id=auth.uid() and sv_private.patrol_shift_open(s,clock_timestamp()) and sv_private.patrol_has_assignment(s)
 order by can_start desc,due_at,v.name,r.id limit 501;
end $$;

create function public.start_patrol_run(p_org uuid,p_shift uuid,p_route uuid,p_revision uuid,p_request uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;r sv_private.patrol_routes%rowtype;v sv_private.patrol_route_revisions%rowtype;
 last_run sv_private.patrol_runs%rowtype;existing sv_private.patrol_runs%rowtype;v_now timestamptz;v_count integer;
begin
 if p_shift is null or p_route is null or p_revision is null or p_request is null then raise exception 'Invalid start' using errcode='22023';end if;
 perform sv_private.patrol_lock_actor(p_org);
 select * into s from sv_private.work_shifts x where x.organization_id=p_org and x.id=p_shift and x.user_id=auth.uid() for update;
 if not found then raise exception 'Shift unavailable' using errcode='42501';end if;
 select * into existing from sv_private.patrol_runs x where x.organization_id=p_org and x.id=p_request and x.user_id=auth.uid();
 if found then
  if existing.shift_id<>p_shift or existing.route_id<>p_route or existing.revision_id<>p_revision then raise exception 'Request already used' using errcode='22023';end if;
  return existing.id;
 end if;
 v_now:=clock_timestamp();
 if not sv_private.patrol_shift_open(s,v_now) then raise exception 'Confirmed active shift required' using errcode='55000';end if;
 perform sv_private.patrol_require_assignment(s);
 perform sv_private.patrol_lock_site(p_org,s.site_id);
 -- Refresh wall clock after locking configuration.
 v_now:=clock_timestamp();
 if not sv_private.patrol_shift_open(s,v_now) then raise exception 'Shift closed' using errcode='55000';end if;
 select * into r from sv_private.patrol_routes x where x.organization_id=p_org and x.site_id=s.site_id and x.post_id=s.post_id and x.id=p_route and x.enabled and x.current_revision_id=p_revision;
 if not found then raise exception 'Route unavailable or revised' using errcode='40001';end if;
 select * into v from sv_private.patrol_route_revisions x where x.organization_id=p_org and x.id=p_revision;
 if exists(select 1 from sv_private.patrol_runs x where x.organization_id=p_org and x.shift_id=s.id and x.status='in_progress') then raise exception 'Another patrol is open' using errcode='55000';end if;
 select * into last_run from sv_private.patrol_runs x where x.organization_id=p_org and x.shift_id=s.id and x.route_id=p_route order by x.started_at desc,x.id desc limit 1;
 if found and v_now<last_run.started_at+make_interval(mins=>last_run.interval_minutes) then raise exception 'Patrol is not due' using errcode='55000';end if;
 if (select count(*) from sv_private.patrol_runs x where x.organization_id=p_org and x.shift_id=s.id)>=500 then raise exception 'Shift patrol capacity reached' using errcode='54000';end if;
 select count(*)::integer into v_count from sv_private.patrol_route_steps x join sv_private.patrol_points p on p.organization_id=x.organization_id and p.site_id=x.site_id and p.id=x.point_id and p.active where x.organization_id=p_org and x.revision_id=v.id;
 if v_count not between 1 and 50 or v_count<>(select count(*) from sv_private.patrol_route_steps x where x.organization_id=p_org and x.revision_id=v.id) then raise exception 'Route contains unavailable points' using errcode='55000';end if;
 insert into sv_private.patrol_runs(id,organization_id,shift_id,user_id,site_id,post_id,route_id,revision_id,route_name,route_version,interval_minutes,site_name,post_name,time_zone,started_at)
 select p_request,p_org,s.id,auth.uid(),s.site_id,s.post_id,r.id,v.id,v.name,v.version,v.interval_minutes,si.name,po.name,s.time_zone,v_now
 from public.sites si join public.posts po on po.organization_id=si.organization_id and po.site_id=si.id where si.organization_id=p_org and si.id=s.site_id and po.id=s.post_id;
 insert into sv_private.patrol_run_steps(organization_id,run_id,site_id,position,point_id,point_code,name,instructions,point_revision,latitude,longitude,radius_m)
 select p_org,p_request,s.site_id,x.position,p.id,p.point_code,p.name,p.instructions,p.revision,p.latitude,p.longitude,p.radius_m
 from sv_private.patrol_route_steps x join sv_private.patrol_points p on p.organization_id=x.organization_id and p.site_id=x.site_id and p.id=x.point_id where x.organization_id=p_org and x.revision_id=v.id order by x.position;
 return p_request;
end $$;

create function public.visit_patrol_point(p_org uuid,p_run uuid,p_expected integer,p_code uuid,p_request uuid,p_lat double precision,p_lon double precision,p_accuracy double precision)
returns table(visit_id uuid,step_position integer,recorded_at timestamptz,location_status text)
language plpgsql security definer set search_path='' as $$
declare r sv_private.patrol_runs%rowtype;s sv_private.work_shifts%rowtype;step sv_private.patrol_run_steps%rowtype;visit sv_private.patrol_visits%rowtype;
 v_now timestamptz;v_code uuid;v_dist double precision;v_state text;v_next integer;
begin
 if p_run is null or p_expected is null or p_expected not between 1 and 50 or p_code is null or p_request is null then raise exception 'Invalid scan' using errcode='22023';end if;
 if not(p_lat is null and p_lon is null and p_accuracy is null) and (p_lat is null or p_lon is null or p_accuracy is null or not(p_lat between -90 and 90 and p_lon between -180 and 180 and p_accuracy between 0 and 100000)) then raise exception 'Invalid GPS' using errcode='22023';end if;
 perform sv_private.patrol_lock_actor(p_org);
 select * into r from sv_private.patrol_runs x where x.organization_id=p_org and x.id=p_run and x.user_id=auth.uid();
 if not found then raise exception 'Patrol unavailable' using errcode='42501';end if;
 select * into s from sv_private.work_shifts x where x.organization_id=p_org and x.id=r.shift_id and x.user_id=auth.uid() for update;
 select * into r from sv_private.patrol_runs x where x.organization_id=p_org and x.id=p_run and x.user_id=auth.uid() for update;
 select * into visit from sv_private.patrol_visits x where x.organization_id=p_org and x.run_id=p_run and x.request_id=p_request;
 if found then
  if visit.position<>p_expected or not exists(select 1 from sv_private.patrol_point_codes c where c.organization_id=p_org and c.id=visit.qr_code_id and c.code=p_code) then raise exception 'Request already used' using errcode='22023';end if;
  return query select visit.id,visit.position,visit.recorded_at,visit.location_status;return;
 end if;
 if r.status<>'in_progress' or not sv_private.patrol_shift_open(s,clock_timestamp()) then raise exception 'Patrol closed' using errcode='55000';end if;
 perform sv_private.patrol_require_assignment(s);
 perform sv_private.patrol_lock_site(p_org,r.site_id);
 v_now:=clock_timestamp();
 if not sv_private.patrol_shift_open(s,v_now) then raise exception 'Shift closed' using errcode='55000';end if;
 select min(x.position) into v_next from sv_private.patrol_run_steps x where x.organization_id=p_org and x.run_id=p_run
 and not exists(select 1 from sv_private.patrol_visits y where y.organization_id=x.organization_id and y.run_id=x.run_id and y.position=x.position);
 if v_next is null or p_expected<>v_next then raise exception 'Unexpected step' using errcode='40001';end if;
 select * into step from sv_private.patrol_run_steps x where x.organization_id=p_org and x.run_id=p_run and x.position=v_next;
 select c.id into v_code from sv_private.patrol_point_codes c join sv_private.patrol_points p on p.organization_id=c.organization_id and p.site_id=c.site_id and p.id=c.point_id and p.active
 where c.organization_id=p_org and c.site_id=r.site_id and c.point_id=step.point_id and c.code=p_code and c.revoked_at is null;
 if not found then raise exception 'QR invalid for next point' using errcode='22023';end if;
 if p_lat is null then v_state:='missing';
 elsif step.radius_m is null then v_state:='not_configured';
 else
  v_dist:=sv_private.attendance_distance_m(step.latitude,step.longitude,p_lat,p_lon);
  v_state:=case when p_accuracy>100 then 'uncertain' when v_dist+p_accuracy<=step.radius_m then 'inside' when v_dist-p_accuracy>step.radius_m then 'outside' else 'uncertain' end;
 end if;
 insert into sv_private.patrol_visits(organization_id,run_id,position,request_id,qr_code_id,recorded_at,location_status,latitude,longitude,distance_m,accuracy_m)
 values(p_org,p_run,v_next,p_request,v_code,v_now,v_state,round(p_lat::numeric,5),round(p_lon::numeric,5),round(v_dist)::integer,ceil(p_accuracy)::integer) returning * into visit;
 return query select visit.id,visit.position,visit.recorded_at,visit.location_status;
end $$;

create function public.finish_patrol_run(p_org uuid,p_run uuid,p_request uuid,p_complete boolean) returns text
language plpgsql security definer set search_path='' as $$
declare r sv_private.patrol_runs%rowtype;s sv_private.work_shifts%rowtype;v_now timestamptz;v_open boolean;
begin
 if p_run is null or p_request is null or p_complete is null then raise exception 'Invalid finish' using errcode='22023';end if;
 perform sv_private.patrol_lock_actor(p_org);
 select * into r from sv_private.patrol_runs x where x.organization_id=p_org and x.id=p_run and x.user_id=auth.uid();
 if not found then raise exception 'Patrol unavailable' using errcode='42501';end if;
 select * into s from sv_private.work_shifts x where x.organization_id=p_org and x.id=r.shift_id and x.user_id=auth.uid() for update;
 select * into r from sv_private.patrol_runs x where x.organization_id=p_org and x.id=p_run and x.user_id=auth.uid() for update;
 if r.status<>'in_progress' then
  if r.close_request=p_request and (r.status='completed')=p_complete then return r.status;end if;
  raise exception 'Patrol already closed' using errcode='55000';
 end if;
 v_now:=clock_timestamp();v_open:=sv_private.patrol_shift_open(s,v_now);
 if p_complete then
  if not v_open then raise exception 'Shift closed' using errcode='55000';end if;
  perform sv_private.patrol_require_assignment(s);
  if exists(select 1 from sv_private.patrol_run_steps x where x.organization_id=p_org and x.run_id=p_run and not exists(select 1 from sv_private.patrol_visits v where v.organization_id=x.organization_id and v.run_id=x.run_id and v.position=x.position)) then raise exception 'Points remaining' using errcode='55000';end if;
 end if;
 update sv_private.patrol_runs set status=case when p_complete then 'completed' else 'incomplete' end,close_request=p_request,
 closed_at=case when v_open then v_now else greatest(r.started_at,sv_private.patrol_shift_close_at(s,v_now)) end,
 close_reason=case when p_complete then null when v_open then 'interrupted' else 'shift_closed' end where organization_id=p_org and id=p_run returning status into r.status;
 return r.status;
end $$;

-- Only current tenant operator (own) or manager / site-assigned supervisor (team).
create function public.get_active_patrol_run(p_org uuid) returns uuid
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.patrol_is_operator(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 return (select r.id from sv_private.patrol_run_summary r where r.organization_id=p_org and r.user_id=auth.uid() and r.effective_status='in_progress' order by r.started_at desc,r.id desc limit 1);
end $$;
revoke all on function public.get_active_patrol_run(uuid) from public,anon,authenticated,service_role;
grant execute on function public.get_active_patrol_run(uuid) to authenticated;

create function public.list_patrol_runs(p_org uuid,p_own boolean,p_from date,p_to date)
returns table(run_id uuid,shift_id uuid,guard_name text,site_name text,post_name text,route_name text,route_version integer,started_at timestamptz,closed_at timestamptz,time_zone text,status text,close_reason text,total_points integer,visited_points integer,unverified_points integer)
language plpgsql stable security definer set search_path='' as $$
begin
 if p_own is null or (p_own and not sv_private.patrol_is_operator(p_org)) or (not p_own and not sv_private.has_role(p_org,array['owner','admin','supervisor'])) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_from is null or p_to is null or not isfinite(p_from) or not isfinite(p_to) or p_to<p_from or p_to-p_from>31 then raise exception 'Invalid date range' using errcode='22023';end if;
 return query select r.id,r.shift_id,r.guard_name,r.site_name,r.post_name,r.route_name,r.route_version,r.started_at,r.effective_closed_at,r.time_zone,r.effective_status,r.effective_reason,r.total_points,r.visited_points,r.unverified_points
 from sv_private.patrol_run_summary r where r.organization_id=p_org
 and (r.started_at at time zone r.time_zone)::date between p_from and p_to
 and ((p_own and r.user_id=auth.uid()) or (not p_own and sv_private.patrol_can_read_site(p_org,r.site_id)))
 order by r.started_at desc,r.id desc limit 201;
end $$;

create function public.get_patrol_run(p_org uuid,p_run uuid,p_own boolean) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare r sv_private.patrol_run_summary%rowtype;steps jsonb;v_operate boolean;
begin
 if p_own is null or (p_own and not sv_private.patrol_is_operator(p_org)) or (not p_own and not sv_private.has_role(p_org,array['owner','admin','supervisor'])) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into r from sv_private.patrol_run_summary x where x.organization_id=p_org and x.id=p_run
 and ((p_own and x.user_id=auth.uid()) or (not p_own and sv_private.patrol_can_read_site(p_org,x.site_id)));
 if not found then return null;end if;
 select coalesce(jsonb_agg(jsonb_build_object('position',x.position,'point_id',x.point_id,'point_code',x.point_code,'name',x.name,'instructions',x.instructions,
 'has_location',x.radius_m is not null,'visit_id',v.id,'recorded_at',v.recorded_at,'location_status',v.location_status,'distance_m',v.distance_m,'accuracy_m',v.accuracy_m)
 order by x.position),'[]'::jsonb) into steps
 from sv_private.patrol_run_steps x left join sv_private.patrol_visits v on v.organization_id=x.organization_id and v.run_id=x.run_id and v.position=x.position
 where x.organization_id=p_org and x.run_id=p_run;
 v_operate:=p_own and r.effective_status='in_progress' and exists(select 1 from sv_private.work_shifts s where s.organization_id=p_org and s.id=r.shift_id and sv_private.patrol_has_assignment(s));
 return jsonb_build_object('run_id',r.id,'shift_id',r.shift_id,'route_name',r.route_name,'route_version',r.route_version,'site_name',r.site_name,'post_name',r.post_name,'guard_name',r.guard_name,
 'started_at',r.started_at,'closed_at',r.effective_closed_at,'status',r.effective_status,'close_reason',r.effective_reason,'time_zone',r.time_zone,'shift_ends_at',r.shift_ends_at,
 'total_points',r.total_points,'visited_points',r.visited_points,'unverified_points',r.unverified_points,'can_operate',v_operate,'can_interrupt',p_own and r.status='in_progress','steps',steps);
end $$;

create function sv_private.audit_patrol_execution() returns trigger
language plpgsql security definer set search_path='' as $$
declare r jsonb:=to_jsonb(new);d jsonb;
begin
 if tg_table_name='patrol_runs' then d:=jsonb_build_object('shift_id',r->>'shift_id','route_id',r->>'route_id','revision_id',r->>'revision_id','status',r->>'status');
 else d:=jsonb_build_object('run_id',r->>'run_id','position',r->'position','location_status',r->>'location_status');end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values((r->>'organization_id')::uuid,'tenant',auth.uid(),lower(tg_op),tg_table_name,r->>'id',d);
 return new;
end $$;
create trigger audit_patrol_run after insert or update on sv_private.patrol_runs for each row execute function sv_private.audit_patrol_execution();
create trigger audit_patrol_visit after insert on sv_private.patrol_visits for each row execute function sv_private.audit_patrol_execution();

revoke all on function sv_private.patrol_is_operator(uuid),sv_private.patrol_lock_actor(uuid),sv_private.patrol_shift_open(sv_private.work_shifts,timestamptz),sv_private.patrol_has_assignment(sv_private.work_shifts),sv_private.patrol_require_assignment(sv_private.work_shifts),sv_private.patrol_shift_close_at(sv_private.work_shifts,timestamptz),sv_private.audit_patrol_execution() from public,anon,authenticated,service_role;
revoke all on function public.list_patrol_run_options(uuid),public.start_patrol_run(uuid,uuid,uuid,uuid,uuid),public.visit_patrol_point(uuid,uuid,integer,uuid,uuid,double precision,double precision,double precision),public.finish_patrol_run(uuid,uuid,uuid,boolean),public.list_patrol_runs(uuid,boolean,date,date),public.get_patrol_run(uuid,uuid,boolean) from public,anon,authenticated,service_role;
grant execute on function public.list_patrol_run_options(uuid),public.start_patrol_run(uuid,uuid,uuid,uuid,uuid),public.visit_patrol_point(uuid,uuid,integer,uuid,uuid,double precision,double precision,double precision),public.finish_patrol_run(uuid,uuid,uuid,boolean),public.list_patrol_runs(uuid,boolean,date,date),public.get_patrol_run(uuid,uuid,boolean) to authenticated;
commit;
