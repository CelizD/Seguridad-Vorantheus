-- F02.04: durable scoped operation receipts; delayed attendance is explicitly reviewed.
begin;
alter table sv_private.attendance_events add column source text not null default 'online' check(source in ('online','offline_reviewed'));
alter table sv_private.attendance_events add column received_at timestamptz;
update sv_private.attendance_events set received_at=recorded_at;
alter table sv_private.attendance_events alter column received_at set not null;
alter table sv_private.attendance_events alter column received_at set default clock_timestamp();
alter table sv_private.attendance_events add constraint attendance_received_after_capture check(received_at>=recorded_at);
create table sv_private.attendance_operations (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null,user_id uuid not null,shift_id uuid not null,request_id uuid not null,
 kind text not null check(kind in ('in','out')),
 captured_at timestamptz not null,received_at timestamptz not null,
 status text not null check(status in ('confirmed','pending_review','conflict','rejected')),
 reason text not null check(reason in ('live','delayed','offline','reviewed','declined','already_marked','already_pending','cancelled','clock','window','assignment','conditions','entry_required','later_attendance','inactive')),
 event_id uuid unique references sv_private.attendance_events(id),
 decided_at timestamptz,decided_by uuid,
 unique(organization_id,user_id,request_id),
 foreign key(organization_id,shift_id,user_id) references sv_private.work_shifts(organization_id,id,user_id),
 check((status='confirmed')=(event_id is not null)),
 check((decided_at is null)=(decided_by is null))
);
create index attendance_operations_recent on sv_private.attendance_operations(organization_id,received_at desc,id);
create index attendance_operations_member on sv_private.attendance_operations(organization_id,user_id,received_at desc,id);
alter table sv_private.attendance_operations enable row level security;
revoke all on sv_private.attendance_operations from public,anon,authenticated,service_role;

-- No backdating from an untrusted clock without explicit human review.
create function sv_private.offline_capture_issue(p_shift sv_private.work_shifts,p_kind text,p_capture timestamptz,p_received timestamptz) returns text
language sql immutable set search_path='' as $$
 select case when p_shift.cancelled_at is not null then 'cancelled'
 when p_capture>p_received or p_capture<p_received-interval '168 hours' then 'clock'
 when p_kind='in' and (p_capture<p_shift.starts_at-interval '60 minutes' or p_capture>=p_shift.ends_at) then 'window'
 when p_kind='out' and p_capture<p_shift.starts_at-interval '60 minutes' then 'window'
 else null end
$$;

create function public.submit_attendance_operation(p_org uuid,p_shift uuid,p_kind text,p_request uuid,p_capture timestamptz,p_live boolean,
 p_lat double precision default null,p_lon double precision default null,p_accuracy double precision default null)
returns table(request_id uuid,organization_id uuid,user_id uuid,shift_id uuid,kind text,captured_at timestamptz,received_at timestamptz,status text,reason text,event_id uuid)
language plpgsql security definer set search_path='' as $$
declare v_shift sv_private.work_shifts%rowtype;v_op sv_private.attendance_operations%rowtype;v_existing sv_private.attendance_events%rowtype;
 v_event uuid;v_now timestamptz;v_status text;v_reason text;v_issue text;
begin
 if not sv_private.has_role(p_org,array['guard','supervisor','monitor']) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_kind is null or p_kind not in ('in','out') or p_request is null or p_capture is null or not isfinite(p_capture) or p_live is null then raise exception 'Invalid operation' using errcode='22023';end if;
 if (p_lat is not null or p_lon is not null or p_accuracy is not null) and
 (not p_live or p_lat is null or p_lon is null or p_accuracy is null or not(p_lat between -90 and 90 and p_lon between -180 and 180 and p_accuracy between 0 and 100000)) then raise exception 'Invalid transient GPS sample' using errcode='22023';end if;
 update public.organization_members m set status=m.status where m.organization_id=p_org and m.user_id=auth.uid();
 if not sv_private.personnel_active(p_org,auth.uid()) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into v_shift from sv_private.work_shifts s where s.organization_id=p_org and s.id=p_shift and s.user_id=auth.uid() for update;
 if not found then raise exception 'Forbidden shift' using errcode='42501';end if;
 select * into v_op from sv_private.attendance_operations o where o.organization_id=p_org and o.user_id=auth.uid() and o.request_id=p_request;
 if found then
  if v_op.shift_id<>p_shift or v_op.kind<>p_kind or v_op.captured_at<>p_capture then raise exception 'Operation payload conflict' using errcode='22023';end if;
  return query select v_op.request_id,v_op.organization_id,v_op.user_id,v_op.shift_id,v_op.kind,v_op.captured_at,v_op.received_at,v_op.status,v_op.reason,v_op.event_id;return;
 end if;
 -- Compatibility with a previously committed online mark (e.g. during deployment).
 select * into v_existing from sv_private.attendance_events e where e.organization_id=p_org and e.user_id=auth.uid() and e.request_id=p_request;
 if found and (v_existing.shift_id<>p_shift or v_existing.kind<>p_kind) then raise exception 'Request already used' using errcode='22023';end if;
 v_now:=clock_timestamp();
 if v_existing.id is not null then v_event:=v_existing.id;v_status:='confirmed';v_reason:='live';
 elsif exists(select 1 from sv_private.attendance_events e where e.organization_id=p_org and e.shift_id=p_shift and e.kind=p_kind) then v_status:='conflict';v_reason:='already_marked';
 elsif exists(select 1 from sv_private.attendance_operations o where o.organization_id=p_org and o.shift_id=p_shift and o.kind=p_kind and o.status='pending_review') then v_status:='conflict';v_reason:='already_pending';
 elsif p_live and p_capture between v_now-interval '60 seconds' and v_now+interval '30 seconds' and v_shift.cancelled_at is null then
  -- Live marks use the authoritative server instant; client timestamp is metadata only.
  -- A provisional entry means a later checkout must also be reviewed rather than fail permanently.
  if p_kind='out' and not exists(select 1 from sv_private.attendance_events e where e.organization_id=p_org and e.shift_id=p_shift and e.kind='in')
     and exists(select 1 from sv_private.attendance_operations o where o.organization_id=p_org and o.shift_id=p_shift and o.kind='in' and o.status in ('pending_review','conflict')) then
   v_status:='pending_review';v_reason:='entry_required';
  else
   begin
    select e.event_id into v_event from public.submit_attendance(p_org,p_shift,p_kind,p_request,p_lat,p_lon,p_accuracy) e;
    v_status:='confirmed';v_reason:='live';
   exception when invalid_parameter_value then v_status:='conflict';v_reason:='conditions';
            when insufficient_privilege then v_status:='conflict';v_reason:='assignment';
   end;
  end if;
 else
  v_issue:=sv_private.offline_capture_issue(v_shift,p_kind,p_capture,v_now);
  if v_issue is not null then v_status:='conflict';v_reason:=v_issue;
  elsif p_kind='in' and not exists(select 1 from sv_private.personnel_posts a where a.organization_id=p_org and a.user_id=auth.uid() and a.post_id=v_shift.post_id) then v_status:='conflict';v_reason:='assignment';
  else v_status:='pending_review';v_reason:=case when p_live then 'delayed' else 'offline' end;end if;
 end if;
 -- Only metadata is persisted for delayed marks, never GPS coordinates.
 insert into sv_private.attendance_operations(organization_id,user_id,shift_id,request_id,kind,captured_at,received_at,status,reason,event_id)
 values(p_org,auth.uid(),p_shift,p_request,p_kind,p_capture,v_now,v_status,v_reason,v_event) returning * into v_op;
 return query select v_op.request_id,v_op.organization_id,v_op.user_id,v_op.shift_id,v_op.kind,v_op.captured_at,v_op.received_at,v_op.status,v_op.reason,v_op.event_id;
end $$;

create function public.review_attendance_operation(p_org uuid,p_operation uuid,p_approve boolean) returns text
language plpgsql security definer set search_path='' as $$
declare v_op sv_private.attendance_operations%rowtype;v_shift sv_private.work_shifts%rowtype;
 v_user uuid;v_reason text;v_event uuid;v_entry timestamptz;v_decision timestamptz;
begin
 if not sv_private.personnel_admin(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_approve is null then raise exception 'Invalid decision' using errcode='22023';end if;
 select o.user_id into v_user from sv_private.attendance_operations o where o.organization_id=p_org and o.id=p_operation;
 if v_user is null then raise exception 'Unknown operation' using errcode='22023';end if;
 update public.organization_members m set status=m.status where m.organization_id=p_org and m.user_id=v_user;
 select * into v_op from sv_private.attendance_operations o where o.organization_id=p_org and o.id=p_operation for update;
 if v_op.status in ('confirmed','rejected') then return v_op.status;end if;
 if not p_approve then
  update sv_private.attendance_operations set status='rejected',reason='declined',decided_at=clock_timestamp(),decided_by=auth.uid() where id=v_op.id;
  return 'rejected';
 end if;
 select * into v_shift from sv_private.work_shifts s where s.organization_id=p_org and s.id=v_op.shift_id for update;
 v_reason:=sv_private.offline_capture_issue(v_shift,v_op.kind,v_op.captured_at,v_op.received_at);
 if v_reason is null and not sv_private.personnel_active(p_org,v_op.user_id) then v_reason:='inactive';end if;
 if v_reason is null and exists(select 1 from sv_private.attendance_events e where e.organization_id=p_org and (e.shift_id=v_op.shift_id and e.kind=v_op.kind or e.user_id=v_op.user_id and e.request_id=v_op.request_id)) then v_reason:='already_marked';end if;
 if v_reason is null and v_op.kind='in' then
  perform 1 from sv_private.personnel_posts a where a.organization_id=p_org and a.user_id=v_op.user_id and a.post_id=v_shift.post_id for key share;
  if not found then v_reason:='assignment';
  -- Never insert a historic entry before subsequent official attendance or while another shift is open.
  elsif exists(select 1 from sv_private.attendance_events i where i.organization_id=p_org and i.user_id=v_op.user_id and i.kind='in' and
   (i.recorded_at>=v_op.captured_at or not exists(select 1 from sv_private.attendance_events o where o.organization_id=i.organization_id and o.shift_id=i.shift_id and o.kind='out' and o.recorded_at<=v_op.captured_at))) then v_reason:='later_attendance';
  end if;
 elsif v_reason is null and v_op.kind='out' then
  select e.recorded_at into v_entry from sv_private.attendance_events e where e.organization_id=p_org and e.shift_id=v_op.shift_id and e.kind='in';
  if v_entry is null then v_reason:='entry_required';
  elsif v_op.captured_at<v_entry then v_reason:='window';
  elsif exists(select 1 from sv_private.attendance_events e where e.organization_id=p_org and e.user_id=v_op.user_id and e.shift_id<>v_op.shift_id and e.kind='in' and e.recorded_at>=v_entry and e.recorded_at<v_op.captured_at) then v_reason:='later_attendance';
  end if;
 end if;
 v_decision:=clock_timestamp();
 if v_reason is not null then
  update sv_private.attendance_operations set status='conflict',reason=v_reason,decided_at=v_decision,decided_by=auth.uid() where id=v_op.id;
  return 'conflict';
 end if;
 insert into sv_private.attendance_events(organization_id,shift_id,user_id,kind,request_id,recorded_at,location_status,source,received_at)
 values(p_org,v_op.shift_id,v_op.user_id,v_op.kind,v_op.request_id,v_op.captured_at,case when v_shift.radius_m is null then 'not_configured' else 'missing' end,'offline_reviewed',v_op.received_at) returning id into v_event;
 update sv_private.attendance_operations set status='confirmed',reason='reviewed',event_id=v_event,decided_at=v_decision,decided_by=auth.uid() where id=v_op.id;
 update sv_private.attendance_operations set status='conflict',reason='already_marked' where organization_id=p_org and shift_id=v_op.shift_id and kind=v_op.kind and id<>v_op.id and status='pending_review';
 return 'confirmed';
end $$;

create function public.list_attendance_operations(p_org uuid,p_own boolean)
returns table(operation_id uuid,request_id uuid,user_id uuid,shift_id uuid,kind text,captured_at timestamptz,received_at timestamptz,status text,reason text,event_id uuid,
 decided_at timestamptz,display_name text,employee_number text,site_name text,post_name text,time_zone text)
language plpgsql stable security definer set search_path='' as $$
declare v_role text:=sv_private.my_role(p_org);
begin
 if v_role is null or p_own is null or (p_own and v_role not in ('guard','supervisor','monitor')) or (not p_own and v_role not in ('owner','admin','supervisor')) then raise exception 'Forbidden' using errcode='42501';end if;
 return query select o.id,o.request_id,o.user_id,o.shift_id,o.kind,o.captured_at,o.received_at,o.status,o.reason,o.event_id,o.decided_at,p.display_name,p.employee_number,si.name,po.name,s.time_zone
 from sv_private.attendance_operations o join sv_private.work_shifts s on s.organization_id=o.organization_id and s.id=o.shift_id
 join sv_private.personnel_profiles p on p.organization_id=o.organization_id and p.user_id=o.user_id
 join public.sites si on si.organization_id=s.organization_id and si.id=s.site_id
 join public.posts po on po.organization_id=s.organization_id and po.id=s.post_id
 where o.organization_id=p_org and ((p_own and o.user_id=auth.uid()) or (not p_own and (v_role in ('owner','admin') or exists(select 1 from public.site_assignments a where a.organization_id=p_org and a.site_id=s.site_id and a.user_id=auth.uid()))))
 order by (o.status in ('pending_review','conflict')) desc, o.received_at desc,o.id limit 501;
end $$;

create function sv_private.audit_attendance_operation() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if tg_op='UPDATE' and old is not distinct from new then return new;end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(new.organization_id,'tenant',auth.uid(),lower(tg_op),'attendance_operations',new.id::text,jsonb_build_object('user_id',new.user_id,'shift_id',new.shift_id,'kind',new.kind,'status',new.status,'reason',new.reason));
 return new;
end $$;
create trigger audit_attendance_operation after insert or update on sv_private.attendance_operations for each row execute function sv_private.audit_attendance_operation();
revoke all on function sv_private.offline_capture_issue(sv_private.work_shifts,text,timestamptz,timestamptz),sv_private.audit_attendance_operation() from public,anon,authenticated,service_role;
revoke all on function public.submit_attendance_operation(uuid,uuid,text,uuid,timestamptz,boolean,double precision,double precision,double precision),public.review_attendance_operation(uuid,uuid,boolean),public.list_attendance_operations(uuid,boolean) from public,anon,authenticated,service_role;
grant execute on function public.submit_attendance_operation(uuid,uuid,text,uuid,timestamptz,boolean,double precision,double precision,double precision),public.review_attendance_operation(uuid,uuid,boolean),public.list_attendance_operations(uuid,boolean) to authenticated;
-- The previous direct live RPC remains an internal helper, not a second write path.
revoke execute on function public.submit_attendance(uuid,uuid,text,uuid,double precision,double precision,double precision) from authenticated;
-- Expose provenance alongside official times, preserving the existing authorization and filters.
drop function public.list_work_shifts(uuid,date,date,boolean);
create function public.list_work_shifts(p_org uuid,p_from date,p_to date,p_own boolean)
returns table(shift_id uuid,user_id uuid,display_name text,employee_number text,site_name text,post_name text,
 starts_at timestamptz,ends_at timestamptz,time_zone text,grace_minutes integer,shift_status text,
 check_in_at timestamptz,check_out_at timestamptz,entry_status text,late_minutes integer,worked_minutes integer,
 location_required boolean,in_location text,out_location text,in_distance_m integer,out_distance_m integer,in_accuracy_m integer,out_accuracy_m integer,
 attendance_available boolean,can_check_in boolean,can_check_out boolean,can_cancel boolean,in_source text,out_source text,in_received_at timestamptz,out_received_at timestamptz)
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
 v_role in ('owner','admin') and s.cancelled_at is null and i.id is null and s.ends_at>now(),
 i.source,o.source,i.received_at,o.received_at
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

revoke all on function public.list_work_shifts(uuid,date,date,boolean) from public,anon,authenticated,service_role;
grant execute on function public.list_work_shifts(uuid,date,date,boolean) to authenticated;
commit;
