-- F21.04: historical metadata and privacy-minimized preliminary reports only.
begin;
create function sv_private.require_prepayroll_history(p_org uuid,p_period uuid) returns void
language plpgsql stable set search_path='' as $$
begin
 if sv_private.prepayroll_access(p_org) is not true or not exists(
  select 1 from sv_private.prepayroll_periods p where p.organization_id=p_org and p.id=p_period
 ) then raise exception 'Forbidden period' using errcode='42501';end if;
end $$;

-- Metadata only; no worker, shift, GPS, actor, or snapshot rows. Retired periods remain historical.
create function public.list_prepayroll_revision_history(p_org uuid,p_period uuid,p_before integer default null)
returns table(revision_id uuid,revision integer,created_at timestamptz,state text,is_latest boolean,period_retired boolean)
language plpgsql stable security definer set search_path='' as $$
begin
 perform sv_private.require_prepayroll_history(p_org,p_period);
 if p_before is not null and p_before<=0 then raise exception 'Invalid cursor' using errcode='22023';end if;
 return query
 select r.id,r.revision,r.created_at,coalesce(d.decision,'draft'),
 not exists(select 1 from sv_private.prepayroll_revisions n where n.organization_id=p_org and n.period_id=p_period and n.revision>r.revision),
 p.retired_at is not null
 from sv_private.prepayroll_revisions r join sv_private.prepayroll_periods p on (p.organization_id,p.id)=(r.organization_id,r.period_id)
 left join lateral(select a.decision from sv_private.prepayroll_decisions a where a.organization_id=p_org and a.revision_id=r.id order by a.step desc limit 1)d on true
 where r.organization_id=p_org and r.period_id=p_period and (p_before is null or r.revision<p_before)
 order by r.revision desc limit 51;
end $$;

create function sv_private.prepayroll_preliminary_report(p_org uuid,p_period uuid,p_revision uuid) returns jsonb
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
   (j->>'state' not in ('confirmed','cancelled','replaced','absence_declared') or (j->>'has_pending_review')::boolean
    or (j->>'has_conflict')::boolean or (j->>'has_pending_substitution')::boolean) blocked,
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

create function public.get_prepayroll_preliminary_report(p_org uuid,p_period uuid,p_revision uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select sv_private.prepayroll_preliminary_report(p_org,p_period,p_revision)
$$;

-- Exports are permitted only for the latest active authorized and still matching snapshot.
-- Every delivery attempt emitted by this RPC is audited atomically; no payment or source writes.
create function public.export_prepayroll_preliminary_report(p_org uuid,p_period uuid,p_revision uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare result jsonb;v_projection jsonb;
begin
 perform sv_private.lock_prepayroll_manager(p_org);
 perform 1 from sv_private.prepayroll_periods p where p.organization_id=p_org and p.id=p_period and p.retired_at is null for update;
 if not found then raise exception 'Forbidden period' using errcode='42501';end if;
 -- Serialize with concurrent version changes, even for repeatable-read callers.
 perform sv_private.bump_prepayroll_revision_fence(p_org,p_period);
 result:=sv_private.prepayroll_preliminary_report(p_org,p_period,p_revision);
 if result->>'state'<>'authorized_preliminary' or (result->>'is_latest')::boolean is not true then raise exception 'Latest authorization required' using errcode='55000';end if;
 select r.projection into v_projection from sv_private.prepayroll_revisions r where r.organization_id=p_org and r.period_id=p_period and r.id=p_revision;
 if sv_private.prepayroll_projection(p_org,p_period) is distinct from v_projection then raise exception 'Projection changed' using errcode='40001';end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'export','prepayroll_preliminary_report',p_revision::text,
  jsonb_build_object('period_id',p_period,'revision',result->'revision','format',result->'format','privacy_status',result->'privacy_status','preliminary_only',true));
 return result;
end $$;
revoke all on function sv_private.require_prepayroll_history(uuid,uuid),sv_private.prepayroll_preliminary_report(uuid,uuid,uuid),
 public.list_prepayroll_revision_history(uuid,uuid,integer),public.get_prepayroll_preliminary_report(uuid,uuid,uuid),public.export_prepayroll_preliminary_report(uuid,uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.list_prepayroll_revision_history(uuid,uuid,integer),public.get_prepayroll_preliminary_report(uuid,uuid,uuid),public.export_prepayroll_preliminary_report(uuid,uuid,uuid) to authenticated;
commit;
