-- F21.05: defensive durable decision invariants and bounded freshness status.
begin;
-- Fail closed for absent/null/non-boolean blocker fields or unknown states.
create or replace function sv_private.prepayroll_blockers(p_projection jsonb) returns integer
language sql immutable set search_path='' as $$
 select count(*)::integer from jsonb_array_elements(p_projection) x
 where (x->>'state' in ('confirmed','cancelled','replaced','absence_declared')
 and x->'has_pending_review'='false'::jsonb
 and x->'has_conflict'='false'::jsonb
 and x->'has_pending_substitution'='false'::jsonb) is not true
$$;
revoke all on function sv_private.prepayroll_blockers(jsonb) from public,anon,authenticated,service_role;
alter table sv_private.prepayroll_revisions add constraint prepayroll_revision_finite_created check(isfinite(created_at));
alter table sv_private.prepayroll_decisions add constraint prepayroll_decision_finite_created check(isfinite(created_at));
alter table sv_private.prepayroll_revisions add constraint prepayroll_revision_blocker_integrity
 check(blocker_count=sv_private.prepayroll_blockers(projection));

-- The public decision RPC remains responsible for locks, source comparison,
-- replay detection and the atomic audit. This trigger is defense in depth:
-- even a mistaken internal INSERT cannot manufacture a structurally invalid decision.
create function sv_private.guard_prepayroll_decision_insert() returns trigger
language plpgsql set search_path='' as $$
declare r sv_private.prepayroll_revisions%rowtype;p sv_private.prepayroll_periods%rowtype;
 v_review sv_private.prepayroll_decisions%rowtype;
begin
 if new.actor_id is distinct from auth.uid() or sv_private.prepayroll_access(new.organization_id) is not true then
  raise exception 'Forbidden decision actor' using errcode='42501';
 end if;
 select * into r from sv_private.prepayroll_revisions x where (x.organization_id,x.id)=(new.organization_id,new.revision_id);
 if not found then raise exception 'Forbidden revision' using errcode='42501';end if;
 select * into p from sv_private.prepayroll_periods x where (x.organization_id,x.id)=(r.organization_id,r.period_id) and x.retired_at is null;
 if not found then raise exception 'Forbidden period' using errcode='42501';end if;
 if exists(select 1 from sv_private.prepayroll_revisions x
  where (x.organization_id,x.period_id)=(r.organization_id,r.period_id) and x.revision>r.revision) then
  raise exception 'Superseded revision' using errcode='40001';
 end if;
 if new.created_at<r.created_at then raise exception 'Invalid decision chronology' using errcode='55000';end if;
 if new.step=1 then
  if r.created_by=new.actor_id then raise exception 'Independent review required' using errcode='42501';end if;
 elsif new.step=2 then
  select * into v_review from sv_private.prepayroll_decisions x
  where (x.organization_id,x.revision_id,x.step)=(r.organization_id,r.id,1);
  if not found or v_review.decision<>'reviewed' or new.created_at<v_review.created_at then
   raise exception 'Valid review required' using errcode='55000';
  end if;
  if v_review.actor_id=new.actor_id then raise exception 'Independent authorization required' using errcode='42501';end if;
  if not exists(select 1 from public.organization_members x where x.organization_id=r.organization_id and x.user_id=v_review.actor_id and x.status='active' and x.role in ('owner','admin')) then
   raise exception 'Reviewer no longer authorized' using errcode='42501';
  end if;
 end if;
 if new.decision<>'rejected' and (r.blocker_count<>0 or jsonb_array_length(r.projection)=0
   or statement_timestamp()<((p.ends_before+1)::timestamp at time zone 'UTC')) then
  raise exception 'Unresolved or open preliminary period' using errcode='55000';
 end if;
 return new;
end $$;
create trigger prepayroll_decision_insert_guard before insert on sv_private.prepayroll_decisions
for each row execute function sv_private.guard_prepayroll_decision_insert();
revoke all on function sv_private.guard_prepayroll_decision_insert() from public,anon,authenticated,service_role;

-- Preserve the existing boolean contract, but do not turn a source growing past
-- the 1000-row guard into an unlabelled read failure or a false indication of freshness.
create or replace function public.get_prepayroll_revision(p_org uuid,p_period uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare r sv_private.prepayroll_revisions%rowtype;v_state text;v_source_status text;
begin
 if sv_private.prepayroll_access(p_org) is not true or not exists(select 1 from sv_private.prepayroll_periods p where p.organization_id=p_org and p.id=p_period and p.retired_at is null) then raise exception 'Forbidden period' using errcode='42501';end if;
 select * into r from sv_private.prepayroll_revisions x where x.organization_id=p_org and x.period_id=p_period order by x.revision desc limit 1;
 if not found then return null;end if;
 select x.decision into v_state from sv_private.prepayroll_decisions x where x.organization_id=p_org and x.revision_id=r.id order by x.step desc limit 1;
 begin
  v_source_status:=case when sv_private.prepayroll_projection(p_org,p_period)=r.projection then 'current' else 'changed' end;
 exception when program_limit_exceeded then
  v_source_status:='limit_exceeded';
 end;
 return jsonb_build_object('revision_id',r.id,'revision',r.revision,'state',coalesce(v_state,'draft'),'row_count',jsonb_array_length(r.projection),'blocker_count',r.blocker_count,'created_at',r.created_at,'projection_current',v_source_status='current','source_status',v_source_status);
end $$;
revoke all on function public.get_prepayroll_revision(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.get_prepayroll_revision(uuid,uuid) to authenticated;
-- Keep the report blocker predicate identical to the revision invariant.
create or replace function sv_private.prepayroll_preliminary_report(p_org uuid,p_period uuid,p_revision uuid) returns jsonb
language plpgsql stable set search_path='' as $$
declare r sv_private.prepayroll_revisions%rowtype;p sv_private.prepayroll_periods%rowtype;
 v_state text;v_latest boolean;v_safe boolean;v_summary jsonb;v_source_status text;
begin
 perform sv_private.require_prepayroll_history(p_org,p_period);
 select * into p from sv_private.prepayroll_periods x where x.organization_id=p_org and x.id=p_period;
 select * into r from sv_private.prepayroll_revisions x where x.organization_id=p_org and x.period_id=p_period and x.id=p_revision;
 if not found then raise exception 'Forbidden revision' using errcode='42501';end if;
 select d.decision into v_state from sv_private.prepayroll_decisions d where d.organization_id=p_org and d.revision_id=r.id order by d.step desc limit 1;
 select not exists(select 1 from sv_private.prepayroll_revisions x where x.organization_id=p_org and x.period_id=p_period and x.revision>r.revision) into v_latest;
 -- A historical authorization does not attest to the current operational sources.
 if not v_latest or p.retired_at is not null then
  v_source_status:='historical';
 else
  begin
   v_source_status:=case when sv_private.prepayroll_projection(p_org,p_period)=r.projection then 'current' else 'changed' end;
  exception when program_limit_exceeded then
   v_source_status:='limit_exceeded';
  end;
 end if;
 -- Suppress the whole quantitative section if any positive status or blocker group
 -- contains fewer than five distinct workers. Repeated shifts are not independent people.
 with rows as (
  select j->>'worker_id' worker,j->>'state' state,
   (sv_private.prepayroll_blockers(jsonb_build_array(j))>0) blocked,
   (j->>'planned_minutes')::integer planned,(j->>'observed_minutes')::integer observed
  from jsonb_array_elements(r.projection) j
 ), state_sizes as (select state,count(distinct worker) n from rows group by state),
 blocker_sizes as (select blocked,count(distinct worker) n from rows group by blocked),
 totals as (select count(distinct worker) workers,count(*) shifts,count(*) filter(where blocked) blockers,
 sum(planned) planned_minutes,sum(observed) observed_minutes from rows)
 select workers>=5 and not exists(select 1 from state_sizes where n<5) and not exists(select 1 from blocker_sizes where n<5),
 jsonb_build_object('workers',workers,'shifts',shifts,'blockers',blockers,'planned_minutes',planned_minutes,'observed_minutes',observed_minutes,
 'states',(select coalesce(jsonb_object_agg(state,n),'{}'::jsonb) from (select state,count(*) n from rows group by state) counts))
 into v_safe,v_summary from totals;
 return jsonb_build_object('format','vorantheus-prepayroll-preliminary-report-v1','preliminary_only',true,'privacy_threshold',5,
  'organization_id',p_org,'period_id',p_period,'revision_id',r.id,'revision',r.revision,
  'starts_on',p.starts_on,'ends_before',p.ends_before,'snapshot_created_at',r.created_at,'as_of',statement_timestamp(),
  'state',coalesce(v_state,'draft'),'is_latest',v_latest,'period_retired',p.retired_at is not null,
  'source_status',v_source_status,'privacy_status',case when v_safe then 'ok' else 'suppressed' end,'summary',case when v_safe then v_summary else null end);
end $$;


create or replace function public.export_prepayroll_preliminary_report(p_org uuid,p_period uuid,p_revision uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare result jsonb;
begin
 perform sv_private.lock_prepayroll_manager(p_org);
 perform 1 from sv_private.prepayroll_periods p where p.organization_id=p_org and p.id=p_period and p.retired_at is null for update;
 if not found then raise exception 'Forbidden period' using errcode='42501';end if;
 -- Serialize with concurrent version changes, even for repeatable-read callers.
 perform sv_private.bump_prepayroll_revision_fence(p_org,p_period);
 result:=sv_private.prepayroll_preliminary_report(p_org,p_period,p_revision);
 if result->>'state'<>'authorized_preliminary' or (result->>'is_latest')::boolean is not true then raise exception 'Latest authorization required' using errcode='55000';end if;
 -- Use the very same observation as the returned report; never compare a second snapshot.
 if result->>'source_status'='limit_exceeded' then raise exception 'Preliminary limit exceeded' using errcode='54000';end if;
 if result->>'source_status' is distinct from 'current' then raise exception 'Projection changed' using errcode='40001';end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'export','prepayroll_preliminary_report',p_revision::text,
  jsonb_build_object('period_id',p_period,'revision',result->'revision','format',result->'format','privacy_status',result->'privacy_status','preliminary_only',true));
 return result;
end $$;

revoke all on function sv_private.prepayroll_preliminary_report(uuid,uuid,uuid), public.export_prepayroll_preliminary_report(uuid,uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.export_prepayroll_preliminary_report(uuid,uuid,uuid) to authenticated;
commit;
