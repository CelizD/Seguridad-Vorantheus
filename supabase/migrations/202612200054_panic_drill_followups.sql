-- F13.03: internal training follow-up only; no delivery, targets or dispatch outside the app.
begin;
-- Write a version row on every new workflow action so stale REPEATABLE READ snapshots
-- cannot close a drill concurrently with an escalation. No source ledger row is modified.
create table sv_private.panic_drill_workflow_locks(
 organization_id uuid not null,drill_id uuid not null,revision bigint not null default 1 check(revision>0),
 primary key(organization_id,drill_id),
 foreign key(organization_id,drill_id) references sv_private.panic_drills(organization_id,id)
);
alter table sv_private.panic_drill_workflow_locks enable row level security;
revoke all on sv_private.panic_drill_workflow_locks from public,anon,authenticated,service_role;
create function sv_private.bump_panic_drill_workflow(p_org uuid,p_drill uuid) returns void
language sql set search_path='' as $$
 insert into sv_private.panic_drill_workflow_locks as w(organization_id,drill_id) values(p_org,p_drill)
 on conflict(organization_id,drill_id) do update set revision=w.revision+1
$$;

create table sv_private.panic_drill_followups(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,drill_id uuid not null,
 actor_user_id uuid not null,request_id uuid not null,stage text not null check(stage in ('requested','reviewed')),
 target text not null check(target in ('supervisor','administration')),
 detail text not null,ack_event_id uuid not null,request_event_id uuid,
 ack_kind text generated always as ('acknowledged'::text) stored,
 request_kind text generated always as (case when stage='reviewed' then 'requested'::text end) stored,
 recorded_at timestamptz not null default clock_timestamp() check(isfinite(recorded_at)),
 unique(organization_id,actor_user_id,request_id),unique(organization_id,drill_id,stage),
 unique(organization_id,drill_id,stage,target,id),
 foreign key(organization_id,drill_id) references sv_private.panic_drills(organization_id,id),
 foreign key(organization_id,actor_user_id) references public.organization_members(organization_id,user_id),
 foreign key(organization_id,drill_id,ack_kind,ack_event_id) references sv_private.panic_drill_events(organization_id,drill_id,kind,id),
 foreign key(organization_id,drill_id,request_kind,target,request_event_id) references sv_private.panic_drill_followups(organization_id,drill_id,stage,target,id),
 check((stage='requested' and request_event_id is null and detail in ('coordination','procedure_review','training_gap')) or
 (stage='reviewed' and request_event_id is not null and detail in ('verified','requires_followup')))
);
alter table sv_private.panic_drill_followups enable row level security;
revoke all on sv_private.panic_drill_followups from public,anon,authenticated,service_role;
create trigger panic_drill_followup_immutable before update or delete on sv_private.panic_drill_followups for each row execute function sv_private.guard_panic_drill();

create or replace function public.transition_panic_drill(p_org uuid,p_site uuid,p_drill uuid,p_request uuid,p_expected text,p_next text,p_outcome text,p_mode text,p_confirm boolean)
returns jsonb language plpgsql security definer set search_path='' as $$
declare d sv_private.panic_drills%rowtype;e sv_private.panic_drill_events%rowtype;a sv_private.panic_drill_events%rowtype;actor_role text;current_state text;t timestamptz;
begin
 if p_site is null or p_drill is null or p_request is null or p_mode is distinct from 'simulation' or p_confirm is distinct from true
 or p_expected is null or p_next is null or not ((p_expected='pending' and p_next='acknowledged' and p_outcome is null) or (p_expected='acknowledged' and p_next='closed' and p_outcome is not null and p_outcome in ('completed','needs_review')))
 then raise exception 'Invalid simulation transition' using errcode='22023';end if;
 -- Actor row serializes idempotency keys and protects against concurrent role revocation.
 select m.role into actor_role from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() and m.status='active' and m.role in ('owner','admin','supervisor','monitor') for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organizations where id=p_org and status='active' for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules where organization_id=p_org and module_key='panic_drills' and enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if actor_role in ('supervisor','monitor') then
  perform 1 from public.site_assignments x where x.organization_id=p_org and x.site_id=p_site and x.user_id=auth.uid() for key share;
  if not found then raise exception 'Forbidden' using errcode='42501';end if;
 end if;
 -- Source row is immutable but lockable; serialize competing handlers for one drill.
 select * into d from sv_private.panic_drills x where x.organization_id=p_org and x.site_id=p_site and x.id=p_drill for update;
 if not found or d.actor_user_id=auth.uid() or not sv_private.panic_drill_queue_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into e from sv_private.panic_drill_events x where x.organization_id=p_org and x.actor_user_id=auth.uid() and x.request_id=p_request;
 if found then
  if e.drill_id<>d.id or e.kind<>p_next or e.outcome is distinct from p_outcome then raise exception 'Request conflict' using errcode='22023';end if;
 else
  perform sv_private.bump_panic_drill_workflow(p_org,d.id);
  select * into a from sv_private.panic_drill_events x where x.organization_id=p_org and x.drill_id=d.id and x.kind='acknowledged';
  current_state:=case when exists(select 1 from sv_private.panic_drill_events x where x.organization_id=p_org and x.drill_id=d.id and x.kind='closed') then 'closed' when a.id is not null then 'acknowledged' else 'pending' end;
  if current_state<>p_expected then raise exception 'Drill state changed' using errcode='55000';end if;
  if p_next='closed' and exists(select 1 from sv_private.panic_drill_followups x where x.organization_id=p_org and x.drill_id=d.id and x.stage='requested') then
   if not exists(select 1 from sv_private.panic_drill_followups x where x.organization_id=p_org and x.drill_id=d.id and x.stage='reviewed') then raise exception 'Simulation review pending' using errcode='55000';end if;
   if p_outcome='completed' and exists(select 1 from sv_private.panic_drill_followups x where x.organization_id=p_org and x.drill_id=d.id and x.stage='reviewed' and x.detail='requires_followup') then raise exception 'Review requires followup' using errcode='55000';end if;
  end if;
  t:=clock_timestamp();
  if t<d.recorded_at or (a.id is not null and t<a.recorded_at) or (p_next='closed' and exists(select 1 from sv_private.panic_drill_followups x where x.organization_id=p_org and x.drill_id=d.id and x.stage='reviewed' and x.recorded_at>t)) then raise exception 'Invalid server clock' using errcode='55000';end if;
  insert into sv_private.panic_drill_events(organization_id,drill_id,actor_user_id,request_id,kind,outcome,ack_event_id,recorded_at)
  values(p_org,d.id,auth.uid(),p_request,p_next,p_outcome,case when p_next='closed' then a.id else null end,t) returning * into e;
  insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
  values(p_org,'tenant',auth.uid(),p_next,'panic_drill',d.id::text,jsonb_build_object('event_id',e.id,'site_id',d.site_id,'post_id',d.post_id,'mode','simulation','outcome',p_outcome));
 end if;
 return jsonb_build_object('event_id',e.id,'drill_id',d.id,'transition',e.kind,'outcome',e.outcome,'recorded_at',e.recorded_at,'mode','simulation','dispatch','not_supported');
end $$;

create function public.record_panic_drill_followup(p_org uuid,p_site uuid,p_drill uuid,p_request uuid,p_stage text,p_target text,p_detail text,p_mode text,p_confirm boolean)
returns jsonb language plpgsql security definer set search_path='' as $$
declare d sv_private.panic_drills%rowtype;a sv_private.panic_drill_events%rowtype;req sv_private.panic_drill_followups%rowtype;e sv_private.panic_drill_followups%rowtype;actor_role text;t timestamptz;
begin
 if p_site is null or p_drill is null or p_request is null or p_mode is distinct from 'simulation' or p_confirm is distinct from true or p_stage is null or p_target is null or p_target not in ('supervisor','administration') or p_detail is null
 or not ((p_stage='requested' and p_detail in ('coordination','procedure_review','training_gap')) or (p_stage='reviewed' and p_detail in ('verified','requires_followup')))
 then raise exception 'Invalid simulation followup' using errcode='22023';end if;
 select m.role into actor_role from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() and m.status='active' and m.role in ('owner','admin','supervisor','monitor') for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organizations where id=p_org and status='active' for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules where organization_id=p_org and module_key='panic_drills' and enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if actor_role in ('supervisor','monitor') then
  perform 1 from public.site_assignments x where x.organization_id=p_org and x.site_id=p_site and x.user_id=auth.uid() for key share;
  if not found then raise exception 'Forbidden' using errcode='42501';end if;
 end if;
 select * into d from sv_private.panic_drills x where x.organization_id=p_org and x.site_id=p_site and x.id=p_drill for update;
 if not found or d.actor_user_id=auth.uid() or not sv_private.panic_drill_queue_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_stage='reviewed' and not ((p_target='supervisor' and actor_role='supervisor') or (p_target='administration' and actor_role in ('owner','admin'))) then raise exception 'Forbidden reviewer' using errcode='42501';end if;
 select * into e from sv_private.panic_drill_followups x where x.organization_id=p_org and x.actor_user_id=auth.uid() and x.request_id=p_request;
 if found then
  if e.drill_id<>d.id or e.stage<>p_stage or e.target<>p_target or e.detail<>p_detail then raise exception 'Request conflict' using errcode='22023';end if;
 else
  perform sv_private.bump_panic_drill_workflow(p_org,d.id);
  select * into a from sv_private.panic_drill_events x where x.organization_id=p_org and x.drill_id=d.id and x.kind='acknowledged';
  if not found or exists(select 1 from sv_private.panic_drill_events x where x.organization_id=p_org and x.drill_id=d.id and x.kind='closed') then raise exception 'Drill is not open and acknowledged' using errcode='55000';end if;
  select * into req from sv_private.panic_drill_followups x where x.organization_id=p_org and x.drill_id=d.id and x.stage='requested';
  if p_stage='requested' and req.id is not null then raise exception 'Escalation already requested' using errcode='55000';end if;
  if p_stage='reviewed' then
   if req.id is null or req.target<>p_target or exists(select 1 from sv_private.panic_drill_followups x where x.organization_id=p_org and x.drill_id=d.id and x.stage='reviewed') then raise exception 'Escalation not pending' using errcode='55000';end if;
   if req.actor_user_id=auth.uid() then raise exception 'Independent review required' using errcode='42501';end if;
  end if;
  t:=clock_timestamp();
  if t<a.recorded_at or (req.id is not null and t<req.recorded_at) then raise exception 'Invalid server clock' using errcode='55000';end if;
  insert into sv_private.panic_drill_followups(organization_id,drill_id,actor_user_id,request_id,stage,target,detail,ack_event_id,request_event_id,recorded_at)
  values(p_org,d.id,auth.uid(),p_request,p_stage,p_target,p_detail,a.id,case when p_stage='reviewed' then req.id else null end,t) returning * into e;
  insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
  values(p_org,'tenant',auth.uid(),case when p_stage='requested' then 'escalated' else 'escalation_reviewed' end,'panic_drill',d.id::text,jsonb_build_object('event_id',e.id,'site_id',d.site_id,'post_id',d.post_id,'mode','simulation','target',p_target,'detail',p_detail));
 end if;
 return jsonb_build_object('event_id',e.id,'drill_id',d.id,'stage',e.stage,'target',e.target,'detail',e.detail,'recorded_at',e.recorded_at,'mode','simulation','dispatch','not_supported');
end $$;

create function public.list_panic_drill_followups(p_org uuid,p_site uuid,p_status text,p_offset integer)
returns table(drill_id uuid,post_id uuid,status text,recorded_at timestamptz,acknowledged_at timestamptz,closed_at timestamptz,outcome text,can_manage boolean,escalated_at timestamptz,escalation_target text,escalation_reason text,reviewed_at timestamptz,review_result text,can_escalate boolean,can_review boolean,can_close boolean)
language plpgsql stable security definer set search_path='' as $$
begin
 return query select q.drill_id,q.post_id,q.status,q.recorded_at,q.acknowledged_at,q.closed_at,q.outcome,q.can_manage,
 r.recorded_at,r.target,r.detail,v.recorded_at,v.detail,
 q.can_manage and q.status='acknowledged' and r.id is null,
 q.can_manage and q.status='acknowledged' and r.id is not null and v.id is null and r.actor_user_id<>auth.uid()
 and ((r.target='supervisor' and sv_private.my_role(p_org)='supervisor') or (r.target='administration' and sv_private.my_role(p_org) in ('owner','admin'))),
 q.can_manage and q.status='acknowledged' and (r.id is null or v.id is not null)
 from public.list_panic_drill_queue(p_org,p_site,p_status,p_offset) q
 left join sv_private.panic_drill_followups r on r.organization_id=p_org and r.drill_id=q.drill_id and r.stage='requested'
 left join sv_private.panic_drill_followups v on v.organization_id=p_org and v.drill_id=q.drill_id and v.stage='reviewed'
 order by q.recorded_at desc,q.drill_id;
end $$;
revoke all on function sv_private.bump_panic_drill_workflow(uuid,uuid),public.record_panic_drill_followup(uuid,uuid,uuid,uuid,text,text,text,text,boolean),public.list_panic_drill_followups(uuid,uuid,text,integer) from public,anon,authenticated,service_role;
grant execute on function public.record_panic_drill_followup(uuid,uuid,uuid,uuid,text,text,text,text,boolean),public.list_panic_drill_followups(uuid,uuid,text,integer) to authenticated;
commit;
