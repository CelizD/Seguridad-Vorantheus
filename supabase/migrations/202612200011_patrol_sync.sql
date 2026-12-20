-- F03.04: captured vs confirmed time, delayed GPS marked reviewable and durable evidence receipts.
begin;
alter table sv_private.patrol_visits add column captured_at timestamptz, add column capture_source text check(capture_source in ('live','deferred')), add column sync_digest text check(sync_digest ~ '^[a-f0-9]{64}$');
alter table sv_private.patrol_visits add check ((captured_at is null and capture_source is null and sync_digest is null) or (captured_at is not null and capture_source is not null and sync_digest is not null));
create table sv_private.patrol_evidence_receipts (
 organization_id uuid not null,run_id uuid not null,position integer not null,request_id uuid not null,
 sha256_hex text not null check(sha256_hex ~ '^[a-f0-9]{64}$'),redactions integer not null check(redactions between 0 and 30),
 primary key(organization_id,run_id,position),unique(organization_id,run_id,request_id),
 foreign key(organization_id,run_id,position) references sv_private.patrol_visits(organization_id,run_id,position)
);
alter table sv_private.patrol_evidence_receipts enable row level security;
revoke all on sv_private.patrol_evidence_receipts from public,anon,authenticated,service_role;
insert into sv_private.patrol_evidence_receipts select organization_id,run_id,position,request_id,encode(sha256(jpeg),'hex'),redactions from sv_private.patrol_evidence;
create function sv_private.remember_patrol_evidence_receipt() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into sv_private.patrol_evidence_receipts values(new.organization_id,new.run_id,new.position,new.request_id,encode(sha256(new.jpeg),'hex'),new.redactions);
 return new;
end $$;
revoke all on function sv_private.remember_patrol_evidence_receipt() from public,anon,authenticated,service_role;
create trigger remember_patrol_evidence_receipt after insert on sv_private.patrol_evidence for each row execute function sv_private.remember_patrol_evidence_receipt();
create function public.sync_patrol_visit(p_org uuid,p_run uuid,p_expected integer,p_code uuid,p_request uuid,p_lat double precision,p_lon double precision,p_accuracy double precision,p_captured_at timestamptz,p_offline boolean)
returns table(visit_id uuid,step_position integer,recorded_at timestamptz,location_status text,captured_at timestamptz,capture_source text)
language plpgsql security definer set search_path='' as $$
declare r sv_private.patrol_runs%rowtype;s sv_private.work_shifts%rowtype;step sv_private.patrol_run_steps%rowtype;visit sv_private.patrol_visits%rowtype;
 v_now timestamptz;v_code uuid;v_dist double precision;v_state text;v_next integer;v_digest text;v_source text;
begin
 if p_run is null or p_expected is null or p_expected not between 1 and 50 or p_code is null or p_request is null then raise exception 'Invalid scan' using errcode='22023';end if;
 if not(p_lat is null and p_lon is null and p_accuracy is null) and (p_lat is null or p_lon is null or p_accuracy is null or not(p_lat between -90 and 90 and p_lon between -180 and 180 and p_accuracy between 0 and 100000)) then raise exception 'Invalid GPS' using errcode='22023';end if;
 if p_captured_at is null or not isfinite(p_captured_at) or p_offline is null then raise exception 'Invalid capture time' using errcode='22023';end if;
 v_digest:=encode(sha256(convert_to(jsonb_build_array(p_expected,p_code,p_lat,p_lon,p_accuracy,extract(epoch from p_captured_at),p_offline)::text,'UTF8')),'hex');
 perform sv_private.patrol_lock_actor(p_org);
 select * into r from sv_private.patrol_runs x where x.organization_id=p_org and x.id=p_run and x.user_id=auth.uid();
 if not found then raise exception 'Patrol unavailable' using errcode='42501';end if;
 select * into s from sv_private.work_shifts x where x.organization_id=p_org and x.id=r.shift_id and x.user_id=auth.uid() for update;
 select * into r from sv_private.patrol_runs x where x.organization_id=p_org and x.id=p_run and x.user_id=auth.uid() for update;
 select * into visit from sv_private.patrol_visits x where x.organization_id=p_org and x.run_id=p_run and x.request_id=p_request;
 if found then
  if visit.sync_digest is distinct from v_digest then raise exception 'Request already used' using errcode='22023';end if;
  return query select visit.id,visit.position,visit.recorded_at,visit.location_status,visit.captured_at,visit.capture_source;return;
 end if;
 if r.status<>'in_progress' or not sv_private.patrol_shift_open(s,clock_timestamp()) then raise exception 'Patrol closed' using errcode='55000';end if;
 perform sv_private.patrol_require_assignment(s);
 perform sv_private.patrol_lock_site(p_org,r.site_id);
 v_now:=clock_timestamp();
 if not sv_private.patrol_shift_open(s,v_now) then raise exception 'Shift closed' using errcode='55000';end if;
 if p_captured_at<r.started_at-interval '2 minutes' or p_captured_at>v_now+interval '2 minutes' or p_captured_at>=s.ends_at then raise exception 'Capture time outside active run' using errcode='22023';end if;
 v_source:=case when p_offline or p_captured_at<v_now-interval '2 minutes' then 'deferred' else 'live' end;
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
 -- An offline device clock and GPS sample are claims, not proof of on-time presence.
 if v_source='deferred' and v_state='inside' then v_state:='uncertain';end if;
 insert into sv_private.patrol_visits(organization_id,run_id,position,request_id,qr_code_id,recorded_at,location_status,latitude,longitude,distance_m,accuracy_m,captured_at,capture_source,sync_digest)
 values(p_org,p_run,v_next,p_request,v_code,v_now,v_state,round(p_lat::numeric,5),round(p_lon::numeric,5),round(v_dist)::integer,ceil(p_accuracy)::integer,p_captured_at,v_source,v_digest) returning * into visit;
 return query select visit.id,visit.position,visit.recorded_at,visit.location_status,visit.captured_at,visit.capture_source;
end $$;

create or replace function public.save_patrol_evidence(p_org uuid,p_run uuid,p_position integer,p_request uuid,p_jpeg_b64 text,p_redactions integer,p_signature text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare r sv_private.patrol_runs%rowtype;s sv_private.work_shifts%rowtype;e sv_private.patrol_evidence_receipts%rowtype;img bytea;digest text;
begin
 if p_run is null or p_position is null or p_position not between 1 and 50 or p_request is null or p_redactions is null or p_redactions not between 0 and 30
 or p_jpeg_b64 is null or char_length(p_jpeg_b64)>86000 then raise exception 'Invalid evidence' using errcode='22023';end if;
 perform sv_private.patrol_lock_actor(p_org);
 img:=decode(p_jpeg_b64,'base64');
 if octet_length(img) not between 100 and 64000 or substring(img from 1 for 2)<>decode('ffd8','hex') or substring(img from octet_length(img)-1)<>decode('ffd9','hex') then raise exception 'Invalid JPEG' using errcode='22023';end if;
 digest:=encode(sha256(img),'hex');
 perform sv_private.patrol_require_evidence_mac('photo|'||auth.uid()||'|'||p_org||'|'||p_run||'|'||p_position||'|'||p_request||'|'||p_redactions||'|'||digest,p_signature);
 select * into r from sv_private.patrol_runs x where x.organization_id=p_org and x.id=p_run and x.user_id=auth.uid();
 if not found then raise exception 'Forbidden run' using errcode='42501';end if;
 select * into s from sv_private.work_shifts x where x.organization_id=p_org and x.id=r.shift_id for update;
 select * into r from sv_private.patrol_runs x where x.organization_id=p_org and x.id=p_run for update;
 select * into e from sv_private.patrol_evidence_receipts x where x.organization_id=p_org and x.run_id=p_run and x.position=p_position;
 if found then
  if e.request_id<>p_request or e.sha256_hex<>digest or e.redactions<>p_redactions then raise exception 'Evidence already confirmed' using errcode='40001';end if;
  return jsonb_build_object('run_id',p_run,'position',p_position,'request_id',p_request,'sha256',digest);
 end if;
 if r.status<>'in_progress' or not sv_private.patrol_shift_open(s,clock_timestamp()) then raise exception 'Run closed' using errcode='55000';end if;
 perform sv_private.patrol_require_assignment(s);
 if exists(select 1 from sv_private.patrol_reports x where x.organization_id=p_org and x.run_id=p_run) or not exists(select 1 from sv_private.patrol_visits v where v.organization_id=p_org and v.run_id=p_run and v.position=p_position) then raise exception 'Visit required' using errcode='55000';end if;
 insert into sv_private.patrol_evidence(organization_id,run_id,position,request_id,jpeg,redactions) values(p_org,p_run,p_position,p_request,img,p_redactions);
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details) values(p_org,'tenant',auth.uid(),'insert','patrol_evidence',p_run::text,jsonb_build_object('position',p_position,'size_bytes',octet_length(img),'redactions',p_redactions));
 return jsonb_build_object('run_id',p_run,'position',p_position,'request_id',p_request,'sha256',digest);
end $$;

create or replace function public.get_patrol_run(p_org uuid,p_run uuid,p_own boolean) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare r sv_private.patrol_run_summary%rowtype;steps jsonb;v_operate boolean;
begin
 if p_own is null or (p_own and not sv_private.patrol_is_operator(p_org)) or (not p_own and not sv_private.has_role(p_org,array['owner','admin','supervisor'])) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into r from sv_private.patrol_run_summary x where x.organization_id=p_org and x.id=p_run
 and ((p_own and x.user_id=auth.uid()) or (not p_own and sv_private.patrol_can_read_site(p_org,x.site_id)));
 if not found then return null;end if;
 select coalesce(jsonb_agg(jsonb_build_object('position',x.position,'point_id',x.point_id,'point_code',x.point_code,'name',x.name,'instructions',x.instructions,
 'has_location',x.radius_m is not null,'visit_id',v.id,'recorded_at',v.recorded_at,'captured_at',v.captured_at,'capture_source',v.capture_source,'location_status',v.location_status,'distance_m',v.distance_m,'accuracy_m',v.accuracy_m)
 order by x.position),'[]'::jsonb) into steps
 from sv_private.patrol_run_steps x left join sv_private.patrol_visits v on v.organization_id=x.organization_id and v.run_id=x.run_id and v.position=x.position
 where x.organization_id=p_org and x.run_id=p_run;
 v_operate:=p_own and r.effective_status='in_progress' and exists(select 1 from sv_private.work_shifts s where s.organization_id=p_org and s.id=r.shift_id and sv_private.patrol_has_assignment(s));
 return jsonb_build_object('run_id',r.id,'shift_id',r.shift_id,'route_name',r.route_name,'route_version',r.route_version,'site_name',r.site_name,'post_name',r.post_name,'guard_name',r.guard_name,
 'started_at',r.started_at,'closed_at',r.effective_closed_at,'status',r.effective_status,'close_reason',r.effective_reason,'time_zone',r.time_zone,'shift_ends_at',r.shift_ends_at,
 'total_points',r.total_points,'visited_points',r.visited_points,'unverified_points',r.unverified_points,'can_operate',v_operate,'can_interrupt',p_own and r.status='in_progress','steps',steps);
end $$;

create or replace function sv_private.patrol_report_manifest(p_org uuid,p_run uuid) returns jsonb
language plpgsql stable set search_path='' as $$
declare r sv_private.patrol_run_summary%rowtype;points jsonb;
begin
 select * into r from sv_private.patrol_run_summary x where x.organization_id=p_org and x.id=p_run;
 if not found or r.effective_status='in_progress' then raise exception 'Close the patrol first' using errcode='55000';end if;
 select jsonb_agg(jsonb_build_object('position',x.position,'point_code',x.point_code,'name',x.name,
 'recorded_at',v.recorded_at,'captured_at',v.captured_at,'capture_source',v.capture_source,'location_status',v.location_status,'latitude',v.latitude,'longitude',v.longitude,'distance_m',v.distance_m,'accuracy_m',v.accuracy_m,
 'jpeg_b64',case when e.jpeg is not null then encode(e.jpeg,'base64') end,'redactions',e.redactions) order by x.position) into points
 from sv_private.patrol_run_steps x left join sv_private.patrol_visits v on v.organization_id=x.organization_id and v.run_id=x.run_id and v.position=x.position
 left join sv_private.patrol_evidence e on e.organization_id=x.organization_id and e.run_id=x.run_id and e.position=x.position
 where x.organization_id=p_org and x.run_id=p_run;
 return jsonb_build_object('run_id',r.id,'shift_id',r.shift_id,'organization_name',(select o.name from public.organizations o where o.id=p_org),'route_name',r.route_name,'route_version',r.route_version,'site_name',r.site_name,'post_name',r.post_name,'guard_name',r.guard_name,'started_at',r.started_at,'closed_at',r.effective_closed_at,'time_zone',r.time_zone,'status',r.effective_status,'close_reason',r.effective_reason,'total_points',r.total_points,'visited_points',r.visited_points,'unverified_points',r.unverified_points,'points',points);
end $$;

revoke all on function public.sync_patrol_visit(uuid,uuid,integer,uuid,uuid,double precision,double precision,double precision,timestamptz,boolean) from public,anon,authenticated,service_role;
grant execute on function public.sync_patrol_visit(uuid,uuid,integer,uuid,uuid,double precision,double precision,double precision,timestamptz,boolean) to authenticated;
commit;
