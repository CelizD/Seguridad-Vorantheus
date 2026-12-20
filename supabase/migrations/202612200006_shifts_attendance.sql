-- F02.03: scheduled operational shifts and online attendance with minimal GPS evidence.
begin;
create table sv_private.attendance_site_locations (
 organization_id uuid not null, site_id uuid not null,
 latitude double precision not null check(latitude between -90 and 90),
 longitude double precision not null check(longitude between -180 and 180),
 radius_m integer not null check(radius_m between 25 and 2000),
 updated_at timestamptz not null default now(),
 primary key(organization_id,site_id),
 foreign key(organization_id,site_id) references public.sites(organization_id,id)
);
create table sv_private.work_shifts (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null, site_id uuid not null, post_id uuid not null, user_id uuid not null,
 starts_at timestamptz not null, ends_at timestamptz not null, time_zone text not null,
 grace_minutes integer not null check(grace_minutes between 0 and 60),
 -- Coordinates here are the configured SITE, never a device's location.
 site_latitude double precision, site_longitude double precision, radius_m integer,
 created_at timestamptz not null default clock_timestamp(), created_by uuid not null,
 cancelled_at timestamptz, cancelled_by uuid,
 unique(organization_id,id,user_id),
 foreign key(organization_id,site_id,post_id) references public.posts(organization_id,site_id,id),
 foreign key(organization_id,user_id) references sv_private.personnel_profiles(organization_id,user_id),
 check(ends_at>starts_at and ends_at-starts_at<=interval '24 hours'),
 check((site_latitude is null and site_longitude is null and radius_m is null)
 or (site_latitude is not null and site_longitude is not null and radius_m is not null and site_latitude between -90 and 90 and site_longitude between -180 and 180 and radius_m between 25 and 2000)),
 check((cancelled_at is null)=(cancelled_by is null))
);
create index shift_org_time on sv_private.work_shifts(organization_id,starts_at,ends_at);
create index shift_guard_time on sv_private.work_shifts(organization_id,user_id,starts_at,ends_at) where cancelled_at is null;
create table sv_private.attendance_events (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null, shift_id uuid not null, user_id uuid not null,
 kind text not null check(kind in ('in','out')),
 request_id uuid not null,
 recorded_at timestamptz not null,
 location_status text not null check(location_status in ('not_configured','missing','inside','outside','uncertain')),
 distance_m integer check(distance_m>=0), accuracy_m integer check(accuracy_m>=0),
 unique(organization_id,shift_id,kind),
 unique(organization_id,user_id,request_id),
 foreign key(organization_id,shift_id,user_id) references sv_private.work_shifts(organization_id,id,user_id),
 check((location_status in ('inside','outside','uncertain') and distance_m is not null and accuracy_m is not null)
 or (location_status in ('not_configured','missing') and distance_m is null and accuracy_m is null))
);
alter table sv_private.attendance_site_locations enable row level security;
alter table sv_private.work_shifts enable row level security;
alter table sv_private.attendance_events enable row level security;
revoke all on sv_private.attendance_site_locations,sv_private.work_shifts,sv_private.attendance_events from public,anon,authenticated,service_role;

create function sv_private.shift_timezone(p_zone text) returns boolean language sql immutable set search_path='' as $$
 select coalesce(p_zone=any(array['America/Tijuana','America/Hermosillo','America/Mazatlan','America/Mexico_City','America/Chihuahua','America/Cancun','America/Monterrey','America/Matamoros','America/Ojinaga','America/Ciudad_Juarez','America/Bahia_Banderas','America/Merida','UTC']),false)
$$;
create function sv_private.shift_instant(p_local timestamp,p_zone text) returns timestamptz
language plpgsql stable set search_path='' as $$
declare v_time timestamptz;
begin
 if p_local is null or not isfinite(p_local) or not sv_private.shift_timezone(p_zone) then raise exception 'Invalid schedule time' using errcode='22023';end if;
 v_time:=p_local at time zone p_zone;
 -- Supported Mexican/UTC zones use one-hour DST transitions for current scheduling.
 -- Reject skipped or repeated local minutes, rather than silently selecting an offset.
 if v_time at time zone p_zone<>p_local or (v_time-interval '1 hour') at time zone p_zone=p_local or (v_time+interval '1 hour') at time zone p_zone=p_local then
 raise exception 'Ambiguous or nonexistent local time' using errcode='22023';end if;
 return v_time;
end $$;

create function public.list_attendance_locations(p_org uuid)
returns table(site_id uuid,latitude double precision,longitude double precision,radius_m integer)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.personnel_admin(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 return query select l.site_id,l.latitude,l.longitude,l.radius_m from sv_private.attendance_site_locations l where l.organization_id=p_org;
end $$;
create function public.set_attendance_location(p_org uuid,p_site uuid,p_lat double precision,p_lon double precision,p_radius integer)
returns void language plpgsql security definer set search_path='' as $$
begin
 if not sv_private.personnel_admin(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 if not exists(select 1 from public.sites where organization_id=p_org and id=p_site) then raise exception 'Invalid site' using errcode='22023';end if;
 if p_lat is null and p_lon is null and p_radius is null then
 delete from sv_private.attendance_site_locations where organization_id=p_org and site_id=p_site;return;
 end if;
 if p_lat is null or p_lon is null or p_radius is null or not(p_lat between -90 and 90 and p_lon between -180 and 180 and p_radius between 25 and 2000) then raise exception 'Invalid site location' using errcode='22023';end if;
 insert into sv_private.attendance_site_locations(organization_id,site_id,latitude,longitude,radius_m) values(p_org,p_site,p_lat,p_lon,p_radius)
 on conflict(organization_id,site_id) do update set latitude=excluded.latitude,longitude=excluded.longitude,radius_m=excluded.radius_m,updated_at=clock_timestamp();
end $$;

create function public.schedule_work_shift(p_org uuid,p_user uuid,p_post uuid,p_start timestamp,p_end timestamp,p_zone text,p_grace integer)
returns uuid language plpgsql security definer set search_path='' as $$
declare v_start timestamptz;v_end timestamptz;v_site uuid;v_id uuid;v_loc sv_private.attendance_site_locations%rowtype;v_now timestamptz:=clock_timestamp();
begin
 if not sv_private.personnel_admin(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 -- A no-op row WRITE serializes per-member scheduling/cancellation/marks and
 -- detects concurrent changes under snapshot isolation (rather than just locking).
 update public.organization_members m set status=m.status where m.organization_id=p_org and m.user_id=p_user;
 if not sv_private.personnel_active(p_org,p_user) then raise exception 'Inactive personnel' using errcode='22023';end if;
 select a.site_id into v_site from sv_private.personnel_posts a where a.organization_id=p_org and a.user_id=p_user and a.post_id=p_post for key share;
 if v_site is null then raise exception 'Post assignment required' using errcode='22023';end if;
 v_start:=sv_private.shift_instant(p_start,p_zone);v_end:=sv_private.shift_instant(p_end,p_zone);
 if p_grace is null or p_grace not between 0 and 60 or v_end<=v_start or v_end-v_start>interval '24 hours'
 or v_start<v_now-interval '60 minutes' or v_start>v_now+interval '180 days' or v_end<=v_now then raise exception 'Invalid shift range' using errcode='22023';end if;
 if exists(select 1 from sv_private.work_shifts s where s.organization_id=p_org and s.user_id=p_user and s.cancelled_at is null and s.starts_at<v_end and s.ends_at>v_start) then raise exception 'Overlapping shift' using errcode='23P01';end if;
 select * into v_loc from sv_private.attendance_site_locations l where l.organization_id=p_org and l.site_id=v_site;
 insert into sv_private.work_shifts(organization_id,site_id,post_id,user_id,starts_at,ends_at,time_zone,grace_minutes,site_latitude,site_longitude,radius_m,created_by)
 values(p_org,v_site,p_post,p_user,v_start,v_end,p_zone,p_grace,v_loc.latitude,v_loc.longitude,v_loc.radius_m,auth.uid()) returning id into v_id;
 return v_id;
end $$;

create function public.cancel_work_shift(p_org uuid,p_shift uuid) returns void
language plpgsql security definer set search_path='' as $$
declare v_user uuid;v_shift sv_private.work_shifts%rowtype;
begin
 if not sv_private.personnel_admin(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 select user_id into v_user from sv_private.work_shifts where organization_id=p_org and id=p_shift;
 if v_user is null then raise exception 'Unknown shift' using errcode='22023';end if;
 update public.organization_members m set status=m.status where m.organization_id=p_org and m.user_id=v_user;
 select * into v_shift from sv_private.work_shifts where organization_id=p_org and id=p_shift for update;
 if v_shift.cancelled_at is not null then return;end if;
 if v_shift.ends_at<=clock_timestamp() or exists(select 1 from sv_private.attendance_events where organization_id=p_org and shift_id=p_shift) then raise exception 'Shift already completed or started' using errcode='22023';end if;
 update sv_private.work_shifts set cancelled_at=clock_timestamp(),cancelled_by=auth.uid() where organization_id=p_org and id=p_shift;
end $$;

create function sv_private.attendance_distance_m(a_lat double precision,a_lon double precision,b_lat double precision,b_lon double precision) returns double precision
language sql immutable strict set search_path='' as $$
 select 12742000.0*asin(sqrt(least(1.0,greatest(0.0,power(sin(radians(b_lat-a_lat)/2),2)+cos(radians(a_lat))*cos(radians(b_lat))*power(sin(radians(b_lon-a_lon)/2),2)))))
$$;

create function public.submit_attendance(p_org uuid,p_shift uuid,p_kind text,p_request uuid,p_lat double precision default null,p_lon double precision default null,p_accuracy double precision default null)
returns table(event_id uuid,kind text,recorded_at timestamptz,location_status text,distance_m integer,accuracy_m integer)
language plpgsql security definer set search_path='' as $$
declare v_shift sv_private.work_shifts%rowtype;v_event sv_private.attendance_events%rowtype;v_replay sv_private.attendance_events%rowtype;
 v_now timestamptz;v_state text;v_dist double precision;v_accuracy double precision;
begin
 if not sv_private.has_role(p_org,array['guard','supervisor','monitor']) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_kind is null or p_kind not in ('in','out') or p_request is null then raise exception 'Invalid event' using errcode='22023';end if;
 update public.organization_members m set status=m.status where m.organization_id=p_org and m.user_id=auth.uid();
 if not sv_private.personnel_active(p_org,auth.uid()) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into v_shift from sv_private.work_shifts s where s.organization_id=p_org and s.id=p_shift and s.user_id=auth.uid() for update;
 if not found or v_shift.cancelled_at is not null then raise exception 'Unknown or cancelled shift' using errcode='22023';end if;
 select * into v_replay from sv_private.attendance_events e where e.organization_id=p_org and e.user_id=auth.uid() and e.request_id=p_request;
 if found and (v_replay.shift_id<>p_shift or v_replay.kind<>p_kind) then raise exception 'Request already used' using errcode='22023';end if;
 select * into v_event from sv_private.attendance_events e where e.organization_id=p_org and e.shift_id=p_shift and e.kind=p_kind;
 if found then
 return query select v_event.id,v_event.kind,v_event.recorded_at,v_event.location_status,v_event.distance_m,v_event.accuracy_m;return;
 end if;
 v_now:=clock_timestamp();
 if p_kind='in' then
 perform 1 from sv_private.personnel_posts a where a.organization_id=p_org and a.user_id=auth.uid() and a.post_id=v_shift.post_id for key share;
 if not found then raise exception 'Post assignment withdrawn' using errcode='42501';end if;
 if v_now<v_shift.starts_at-interval '60 minutes' or v_now>=v_shift.ends_at then raise exception 'Outside check-in window' using errcode='22023';end if;
 -- An open attendance in this tenant must be closed before checking in again.
 if exists(select 1 from sv_private.attendance_events e where e.organization_id=p_org and e.user_id=auth.uid() and e.kind='in' and not exists(select 1 from sv_private.attendance_events x where x.organization_id=e.organization_id and x.shift_id=e.shift_id and x.kind='out')) then raise exception 'Another shift open' using errcode='22023';end if;
 else
 if not exists(select 1 from sv_private.attendance_events e where e.organization_id=p_org and e.shift_id=p_shift and e.kind='in' and e.recorded_at<=v_now) then raise exception 'Check-in required' using errcode='22023';end if;
 end if;
 if p_lat is null and p_lon is null and p_accuracy is null then null;
 elsif p_lat is null or p_lon is null or p_accuracy is null or not(p_lat between -90 and 90 and p_lon between -180 and 180 and p_accuracy between 0 and 100000) then raise exception 'Invalid GPS sample' using errcode='22023';end if;
 if v_shift.radius_m is null then v_state:='not_configured';
 elsif p_lat is null then v_state:='missing';
 else
 v_dist:=sv_private.attendance_distance_m(v_shift.site_latitude,v_shift.site_longitude,p_lat,p_lon);
 v_accuracy:=p_accuracy;
 v_state:=case when v_accuracy>100 then 'uncertain' when v_dist+v_accuracy<=v_shift.radius_m then 'inside' when v_dist-v_accuracy>v_shift.radius_m then 'outside' else 'uncertain' end;
 end if;
 insert into sv_private.attendance_events(organization_id,shift_id,user_id,kind,request_id,recorded_at,location_status,distance_m,accuracy_m)
 values(p_org,p_shift,auth.uid(),p_kind,p_request,v_now,v_state,round(v_dist)::integer,ceil(v_accuracy)::integer) returning * into v_event;
 return query select v_event.id,v_event.kind,v_event.recorded_at,v_event.location_status,v_event.distance_m,v_event.accuracy_m;
end $$;

create function public.list_work_shifts(p_org uuid,p_from date,p_to date,p_own boolean)
returns table(shift_id uuid,user_id uuid,display_name text,employee_number text,site_name text,post_name text,
 starts_at timestamptz,ends_at timestamptz,time_zone text,grace_minutes integer,shift_status text,
 check_in_at timestamptz,check_out_at timestamptz,entry_status text,late_minutes integer,worked_minutes integer,
 location_required boolean,in_location text,out_location text,in_distance_m integer,out_distance_m integer,in_accuracy_m integer,out_accuracy_m integer,
 attendance_available boolean,can_check_in boolean,can_check_out boolean,can_cancel boolean)
language plpgsql stable security definer set search_path='' as $$
declare v_role text:=sv_private.my_role(p_org);
begin
 if v_role is null or v_role not in ('owner','admin','supervisor','guard','monitor') then raise exception 'Forbidden' using errcode='42501';end if;
 if p_own is null or (not p_own and v_role in ('guard','monitor')) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_from is null or p_to is null or not isfinite(p_from) or not isfinite(p_to) or p_to<p_from or p_to-p_from>62 then raise exception 'Invalid range' using errcode='22023';end if;
 return query select s.id,s.user_id,p.display_name,p.employee_number,si.name,po.name,s.starts_at,s.ends_at,s.time_zone,s.grace_minutes,
 case when s.cancelled_at is not null then 'cancelled' when o.id is not null then 'completed'
 when i.id is not null then (case when s.ends_at<=now() then 'checkout_pending' else 'in_progress' end)
 when s.ends_at<=now() then 'absent' when now()>s.starts_at+make_interval(mins=>s.grace_minutes) then 'late_pending'
 when s.starts_at<=now() then 'awaiting' else 'scheduled' end,
 i.recorded_at,o.recorded_at,
 case when i.id is null then null when i.recorded_at>s.starts_at+make_interval(mins=>s.grace_minutes) then 'late' else 'on_time' end,
 case when i.id is not null then greatest(0,ceil(extract(epoch from (i.recorded_at-s.starts_at))/60)::integer) end,
 case when o.id is not null then greatest(0,floor(extract(epoch from (o.recorded_at-i.recorded_at))/60)::integer) end,
 s.radius_m is not null,i.location_status,o.location_status,i.distance_m,o.distance_m,i.accuracy_m,o.accuracy_m,
 sv_private.personnel_active(p_org,s.user_id) and exists(select 1 from sv_private.personnel_posts a where a.organization_id=p_org and a.user_id=s.user_id and a.post_id=s.post_id),
 s.user_id=auth.uid() and v_role in ('guard','supervisor','monitor') and s.cancelled_at is null and i.id is null and now()>=s.starts_at-interval '60 minutes' and now()<s.ends_at
 and exists(select 1 from sv_private.personnel_posts a where a.organization_id=p_org and a.user_id=s.user_id and a.post_id=s.post_id)
 and not exists(select 1 from sv_private.attendance_events e where e.organization_id=p_org and e.user_id=s.user_id and e.kind='in' and not exists(select 1 from sv_private.attendance_events x where x.organization_id=e.organization_id and x.shift_id=e.shift_id and x.kind='out')),
 s.user_id=auth.uid() and v_role in ('guard','supervisor','monitor') and s.cancelled_at is null and i.id is not null and o.id is null,
 v_role in ('owner','admin') and s.cancelled_at is null and i.id is null and s.ends_at>now()
 from sv_private.work_shifts s join sv_private.personnel_profiles p using(organization_id,user_id)
 join public.sites si on si.organization_id=s.organization_id and si.id=s.site_id
 join public.posts po on po.organization_id=s.organization_id and po.id=s.post_id
 left join sv_private.attendance_events i on i.organization_id=s.organization_id and i.shift_id=s.id and i.kind='in'
 left join sv_private.attendance_events o on o.organization_id=s.organization_id and o.shift_id=s.id and o.kind='out'
 where s.organization_id=p_org
 -- Local calendar date at the time zone of each shift; overnight overlaps both dates.
 and (s.starts_at at time zone s.time_zone)::date<=p_to and ((s.ends_at-interval '1 microsecond') at time zone s.time_zone)::date>=p_from
 and ((p_own and s.user_id=auth.uid()) or (not p_own and (v_role in ('owner','admin') or (v_role='supervisor' and exists(select 1 from public.site_assignments a where a.organization_id=p_org and a.site_id=s.site_id and a.user_id=auth.uid())))))
 order by s.starts_at,s.id limit 501;
end $$;

create function sv_private.audit_attendance_change() returns trigger
language plpgsql security definer set search_path='' as $$
declare r jsonb;d jsonb;v_id text;
begin
 if tg_op='UPDATE' and old is not distinct from new then return new;end if;
 if tg_op='DELETE' then r:=to_jsonb(old);else r:=to_jsonb(new);end if;
 v_id:=coalesce(r->>'id',r->>'site_id');
 if tg_table_name='attendance_site_locations' then d:=jsonb_build_object('site_id',r->>'site_id','configured',tg_op<>'DELETE');
 elsif tg_table_name='work_shifts' then d:=jsonb_build_object('site_id',r->>'site_id','post_id',r->>'post_id','user_id',r->>'user_id','starts_at',r->>'starts_at','ends_at',r->>'ends_at','cancelled',r->>'cancelled_at' is not null);
 else d:=jsonb_build_object('shift_id',r->>'shift_id','user_id',r->>'user_id','kind',r->>'kind','location_status',r->>'location_status');end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details) values((r->>'organization_id')::uuid,'tenant',auth.uid(),lower(tg_op),tg_table_name,v_id,d);
 if tg_op='DELETE' then return old;end if;return new;
end $$;
create trigger audit_attendance_location after insert or update or delete on sv_private.attendance_site_locations for each row execute function sv_private.audit_attendance_change();
create trigger audit_work_shift after insert or update or delete on sv_private.work_shifts for each row execute function sv_private.audit_attendance_change();
create trigger audit_attendance_event after insert or update or delete on sv_private.attendance_events for each row execute function sv_private.audit_attendance_change();
revoke all on function sv_private.shift_timezone(text),sv_private.shift_instant(timestamp,text),sv_private.attendance_distance_m(double precision,double precision,double precision,double precision),sv_private.audit_attendance_change() from public,anon,authenticated,service_role;
revoke all on function public.list_attendance_locations(uuid),public.set_attendance_location(uuid,uuid,double precision,double precision,integer),public.schedule_work_shift(uuid,uuid,uuid,timestamp,timestamp,text,integer),public.cancel_work_shift(uuid,uuid),public.submit_attendance(uuid,uuid,text,uuid,double precision,double precision,double precision),public.list_work_shifts(uuid,date,date,boolean) from public,anon,authenticated,service_role;
grant execute on function public.list_attendance_locations(uuid),public.set_attendance_location(uuid,uuid,double precision,double precision,integer),public.schedule_work_shift(uuid,uuid,uuid,timestamp,timestamp,text,integer),public.cancel_work_shift(uuid,uuid),public.submit_attendance(uuid,uuid,text,uuid,double precision,double precision,double precision),public.list_work_shifts(uuid,date,date,boolean) to authenticated;
commit;
