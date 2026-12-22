-- F22.04: scoped history and privacy-minimized, nonbinding commercial reports.
begin;
create function public.list_commercial_proposal_review_history(p_org uuid,p_client uuid,p_proposal uuid,p_before integer default null)
returns table(version integer,created_at timestamptz,valid_until date,decision_state text,effective_state text,is_latest boolean,reference_retired boolean,simulation_only boolean,nonbinding boolean)
language plpgsql stable security definer set search_path='' as $$
begin
 if sv_private.commercial_access(p_org,p_client) is not true or not exists(select 1 from sv_private.commercial_proposals p where (p.organization_id,p.client_id,p.id)=(p_org,p_client,p_proposal)) then raise exception 'Forbidden proposal' using errcode='42501';end if;
 if p_before is not null and p_before<=0 then raise exception 'Invalid cursor' using errcode='22023';end if;
 return query
 select v.version,v.created_at,v.valid_until,coalesce(d.decision,'draft'),
 case when p.current_version<>v.version then 'superseded' when r.retired_at is not null then 'reference_retired'
 when (statement_timestamp() at time zone 'UTC')::date>v.valid_until then 'expired' else coalesce(d.decision,'draft') end,
 p.current_version=v.version,r.retired_at is not null,true,true
 from sv_private.commercial_proposals p
 join sv_private.commercial_proposal_versions v on (v.organization_id,v.client_id,v.proposal_id)=(p.organization_id,p.client_id,p.id)
 join sv_private.commercial_service_references r on (r.organization_id,r.client_id,r.id)=(p.organization_id,p.client_id,p.reference_id)
 left join lateral(select x.decision from sv_private.commercial_proposal_decisions x where (x.organization_id,x.client_id,x.proposal_id,x.version)=(v.organization_id,v.client_id,v.proposal_id,v.version) order by x.step desc limit 1)d on true
 where (p.organization_id,p.client_id,p.id)=(p_org,p_client,p_proposal) and (p_before is null or v.version<p_before)
 order by v.version desc limit 51;
end $$;

-- One consistent observation, only latest versions, never silently truncate.
-- No breakdown by person/service/identity; sums only in homogeneous currency/unit groups.
create function sv_private.commercial_report(p_org uuid,p_client uuid,p_observed_at timestamptz) returns jsonb
language plpgsql stable set search_path='' as $$
declare n integer;safe boolean;summary jsonb;privacy text;
begin
 if sv_private.commercial_access(p_org,p_client) is not true then raise exception 'Forbidden client' using errcode='42501';end if;
 with heads as materialized (
  select p.organization_id,p.client_id,p.id,p.current_version,p.reference_id
  from sv_private.commercial_proposals p where (p.organization_id,p.client_id)=(p_org,p_client)
  order by p.id limit 1001
 ), rows as materialized (
  select h.id,v.currency,v.billing_unit,v.total_minor,
   case when r.retired_at is not null then 'reference_retired' when (p_observed_at at time zone 'UTC')::date>v.valid_until then 'expired'
    else coalesce(d.decision,'draft') end effective_state
  from heads h
  join sv_private.commercial_proposal_versions v on (v.organization_id,v.client_id,v.proposal_id,v.version)=(h.organization_id,h.client_id,h.id,h.current_version)
  join sv_private.commercial_service_references r on (r.organization_id,r.client_id,r.id)=(h.organization_id,h.client_id,h.reference_id)
  left join lateral(select x.decision from sv_private.commercial_proposal_decisions x where (x.organization_id,x.client_id,x.proposal_id,x.version)=(v.organization_id,v.client_id,v.proposal_id,v.version) order by x.step desc limit 1)d on true
 ), states as (select effective_state,count(*) n from rows group by effective_state),
 authorized_groups as (select currency,billing_unit,count(*) n,sum(total_minor) amount_minor from rows where effective_state='authorized_internal' group by currency,billing_unit)
 select (select count(*)::integer from heads),
  (select count(*) from rows)>=5 and (select count(*) from rows)=(select count(*) from heads)
  and not exists(select 1 from states where states.n<5) and not exists(select 1 from authorized_groups where authorized_groups.n<5),
  jsonb_build_object('proposals',(select count(*) from rows),
   'effective_states',(select coalesce(jsonb_object_agg(effective_state,states.n),'{}'::jsonb) from states),
   'authorized_simulated_totals',(select coalesce(jsonb_agg(jsonb_build_object('currency',currency,'billing_unit',billing_unit,'proposals',authorized_groups.n,'total_minor',amount_minor) order by currency,billing_unit),'[]'::jsonb) from authorized_groups))
 into n,safe,summary;
 privacy:=case when n>1000 then 'limit_exceeded' when safe then 'ok' else 'suppressed' end;
 return jsonb_build_object('format','vorantheus-commercial-simulation-report-v1','as_of',p_observed_at,
  'simulation_only',true,'nonbinding',true,'privacy_threshold',5,'privacy_status',privacy,
  'summary',case when privacy='ok' then summary else null end);
end $$;
create function public.get_commercial_report(p_org uuid,p_client uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select sv_private.commercial_report(p_org,p_client,statement_timestamp())
$$;
create function public.export_commercial_report(p_org uuid,p_client uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare result jsonb; delivery uuid:=gen_random_uuid();
begin
 -- Lock authorization through the audit commit; the report is an observed
 -- snapshot, not a freeze of proposals nor a certification of current terms.
 perform sv_private.lock_commercial_manager(p_org,p_client);
 -- Stamp the observation after authorization locks, not before a lock wait.
 result:=sv_private.commercial_report(p_org,p_client,clock_timestamp());
 if result->>'privacy_status'='limit_exceeded' then raise exception 'Commercial report limit exceeded' using errcode='54000';end if;
 if result->>'privacy_status' is distinct from 'ok' then raise exception 'Commercial report suppressed' using errcode='55000';end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'export','commercial_simulation_report',delivery::text,jsonb_build_object('sandbox_only',true,'format',result->'format','privacy_status',result->'privacy_status'));
 return result||jsonb_build_object('export_id',delivery);
end $$;
revoke all on function sv_private.commercial_report(uuid,uuid,timestamptz),public.get_commercial_report(uuid,uuid),public.export_commercial_report(uuid,uuid),public.list_commercial_proposal_review_history(uuid,uuid,uuid,integer) from public,anon,authenticated,service_role;
grant execute on function public.get_commercial_report(uuid,uuid),public.export_commercial_report(uuid,uuid),public.list_commercial_proposal_review_history(uuid,uuid,uuid,integer) to authenticated;
commit;
