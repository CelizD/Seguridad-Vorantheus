-- F22.05: defense-in-depth lock protocol and a single effective-state contract.
begin;
create function sv_private.commercial_effective_state(p_latest boolean,p_retired boolean,p_until date,p_day date,p_decision text) returns text
language plpgsql immutable set search_path='' as $$
begin
 if p_latest is null or p_retired is null or p_until is null or not isfinite(p_until) or p_day is null or not isfinite(p_day)
 or p_decision is null or p_decision not in ('draft','reviewed','changes_requested','authorized_internal') then
  raise exception 'Invalid commercial state input' using errcode='55000';
 end if;
 return case when not p_latest then 'superseded' when p_retired then 'reference_retired' when p_day>p_until then 'expired' else p_decision end;
end $$;
revoke all on function sv_private.commercial_effective_state(boolean,boolean,date,date,text) from public,anon,authenticated,service_role;
-- The RPC already obtains these locks. Also acquire them inside the insertion
-- guard to protect against future internal callers that omit the protocol.
create or replace function sv_private.guard_commercial_proposal_decision() returns trigger
language plpgsql set search_path='' as $$
declare p sv_private.commercial_proposals%rowtype;v sv_private.commercial_proposal_versions%rowtype;
 r sv_private.commercial_proposal_decisions%rowtype;
begin
 if tg_op<>'INSERT' then raise exception 'Immutable commercial decision' using errcode='55000';end if;
 if new.actor_id is distinct from auth.uid() or sv_private.commercial_access(new.organization_id,new.client_id) is not true then raise exception 'Forbidden actor' using errcode='42501';end if;
 perform sv_private.lock_commercial_manager(new.organization_id,new.client_id);
 select * into p from sv_private.commercial_proposals x where (x.organization_id,x.client_id,x.id)=(new.organization_id,new.client_id,new.proposal_id);
 if not found then raise exception 'Forbidden proposal' using errcode='42501';end if;
 perform 1 from sv_private.commercial_service_references s where (s.organization_id,s.client_id,s.id)=(p.organization_id,p.client_id,p.reference_id) and s.retired_at is null for share;
 if not found then raise exception 'Forbidden active proposal' using errcode='42501';end if;
 select * into p from sv_private.commercial_proposals x where (x.organization_id,x.client_id,x.id)=(new.organization_id,new.client_id,new.proposal_id) for update;
 if not found then raise exception 'Forbidden proposal' using errcode='42501';end if;
 if p.current_version is distinct from new.version then raise exception 'Superseded proposal version' using errcode='40001';end if;
 select * into v from sv_private.commercial_proposal_versions x where (x.organization_id,x.client_id,x.proposal_id,x.version)=(new.organization_id,new.client_id,new.proposal_id,new.version);
 if not found or v.simulation_only is not true then raise exception 'Invalid simulation version' using errcode='55000';end if;
 if new.step=1 then
  if v.created_by=new.actor_id then raise exception 'Independent review required' using errcode='42501';end if;
 elsif new.step=2 then
  select * into r from sv_private.commercial_proposal_decisions x where (x.organization_id,x.client_id,x.proposal_id,x.version,x.step)=(new.organization_id,new.client_id,new.proposal_id,new.version,1);
  if not found or r.decision<>'reviewed' then raise exception 'Review required' using errcode='55000';end if;
  if r.actor_id=new.actor_id then raise exception 'Independent authorization required' using errcode='42501';end if;
  perform 1 from public.organization_members m where m.organization_id=new.organization_id and m.user_id=r.actor_id and m.status='active' and m.role in ('owner','admin') for share;
  if not found then raise exception 'Reviewer no longer authorized' using errcode='42501';end if;
 end if;
 -- Stamp and check validity only after all locks, including reviewer membership.
 -- A waiter crossing midnight cannot record an apparently timely decision.
 new.created_at:=clock_timestamp();
 if (new.created_at at time zone 'UTC')::date>v.valid_until or new.created_at<v.created_at or (new.step=2 and new.created_at<r.created_at) then
  raise exception 'Expired or invalid decision chronology' using errcode='55000';
 end if;
 return new;
end $$;

-- Audit every persisted decision, even from a future trusted internal caller.
-- AFTER INSERT fires only for actual rows, never ON CONFLICT DO NOTHING/replay.
create function sv_private.audit_commercial_proposal_decision() returns trigger
language plpgsql set search_path='' as $$
begin
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(new.organization_id,'tenant',new.actor_id,new.decision,'commercial_proposal',new.proposal_id::text,jsonb_build_object('sandbox_only',true,'version',new.version,'step',new.step));
 return new;
end $$;
revoke all on function sv_private.audit_commercial_proposal_decision() from public,anon,authenticated,service_role;
create trigger commercial_proposal_decision_audit after insert on sv_private.commercial_proposal_decisions
for each row execute function sv_private.audit_commercial_proposal_decision();

create or replace function public.decide_commercial_proposal(p_org uuid,p_client uuid,p_proposal uuid,p_version integer,p_step integer,p_decision text,p_request uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare p sv_private.commercial_proposals%rowtype; d sv_private.commercial_proposal_decisions%rowtype;
begin
 perform sv_private.lock_commercial_manager(p_org,p_client);
 if p_version is null or p_version not between 1 and 1000 or p_step is null or p_step not in (1,2) or p_decision is null or p_request is null
 or (p_step=1 and p_decision not in ('reviewed','changes_requested'))
 or (p_step=2 and p_decision not in ('authorized_internal','changes_requested')) then raise exception 'Invalid simulated decision' using errcode='22023';end if;
 select * into p from sv_private.commercial_proposals x where (x.organization_id,x.client_id,x.id)=(p_org,p_client,p_proposal);
 if not found then raise exception 'Forbidden proposal' using errcode='42501';end if;
 perform 1 from sv_private.commercial_service_references r where (r.organization_id,r.client_id,r.id)=(p_org,p_client,p.reference_id) and r.retired_at is null for share;
 if not found then raise exception 'Forbidden active reference' using errcode='42501';end if;
 -- Same order as revision: manager, service, proposal. A competing revision
 -- physically changes the head so stale repeatable-read decisions cannot pass.
 perform 1 from sv_private.commercial_proposals x where (x.organization_id,x.client_id,x.id)=(p_org,p_client,p_proposal) for update;
 if not found then raise exception 'Forbidden proposal' using errcode='42501';end if;
 select * into d from sv_private.commercial_proposal_decisions x where x.organization_id=p_org and x.actor_id=auth.uid() and x.request_id=p_request;
 if found then
  if (d.client_id,d.proposal_id,d.version,d.step,d.decision) is distinct from (p_client,p_proposal,p_version,p_step,p_decision) then raise exception 'Request conflict' using errcode='23505';end if;
  return d.id;
 end if;
 if exists(select 1 from sv_private.commercial_proposal_decisions x where (x.organization_id,x.client_id,x.proposal_id,x.version,x.step)=(p_org,p_client,p_proposal,p_version,p_step)) then raise exception 'Decision already recorded' using errcode='55000';end if;
 insert into sv_private.commercial_proposal_decisions(organization_id,client_id,proposal_id,version,step,decision,actor_id,request_id)
 values(p_org,p_client,p_proposal,p_version,p_step,p_decision,auth.uid(),p_request) on conflict do nothing returning * into d;
 if not found then raise exception 'Request conflict' using errcode='23505';end if;
 return d.id;
end $$;

create or replace function public.get_commercial_proposal_review(p_org uuid,p_client uuid,p_proposal uuid,p_version integer) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare p sv_private.commercial_proposals%rowtype;v sv_private.commercial_proposal_versions%rowtype;
 v_decision text;v_effective text;v_retired boolean;
begin
 if sv_private.commercial_access(p_org,p_client) is not true then raise exception 'Forbidden' using errcode='42501';end if;
 select * into p from sv_private.commercial_proposals x where (x.organization_id,x.client_id,x.id)=(p_org,p_client,p_proposal);
 if not found then raise exception 'Forbidden proposal' using errcode='42501';end if;
 select * into v from sv_private.commercial_proposal_versions x where (x.organization_id,x.client_id,x.proposal_id,x.version)=(p_org,p_client,p_proposal,p_version);
 if not found then raise exception 'Forbidden version' using errcode='42501';end if;
 select s.retired_at is not null into v_retired from sv_private.commercial_service_references s where (s.organization_id,s.client_id,s.id)=(p_org,p_client,p.reference_id);
 select x.decision into v_decision from sv_private.commercial_proposal_decisions x where (x.organization_id,x.client_id,x.proposal_id,x.version)=(p_org,p_client,p_proposal,p_version) order by x.step desc limit 1;
 v_decision:=coalesce(v_decision,'draft');
 v_effective:=sv_private.commercial_effective_state(p.current_version=p_version,v_retired,v.valid_until,(statement_timestamp() at time zone 'UTC')::date,v_decision);
 return jsonb_build_object('proposal_id',p_proposal,'version',p_version,'current_version',p.current_version,'valid_until',v.valid_until,'as_of',statement_timestamp(),'decision_state',v_decision,'effective_state',v_effective,'reference_retired',v_retired,'simulation_only',true,'nonbinding',true);
end $$;

create or replace function public.list_commercial_proposal_review_history(p_org uuid,p_client uuid,p_proposal uuid,p_before integer default null)
returns table(version integer,created_at timestamptz,valid_until date,decision_state text,effective_state text,is_latest boolean,reference_retired boolean,simulation_only boolean,nonbinding boolean)
language plpgsql stable security definer set search_path='' as $$
begin
 if sv_private.commercial_access(p_org,p_client) is not true or not exists(select 1 from sv_private.commercial_proposals p where (p.organization_id,p.client_id,p.id)=(p_org,p_client,p_proposal)) then raise exception 'Forbidden proposal' using errcode='42501';end if;
 if p_before is not null and p_before<=0 then raise exception 'Invalid cursor' using errcode='22023';end if;
 return query
 select v.version,v.created_at,v.valid_until,coalesce(d.decision,'draft'),
 sv_private.commercial_effective_state(p.current_version=v.version,r.retired_at is not null,v.valid_until,(statement_timestamp() at time zone 'UTC')::date,coalesce(d.decision,'draft')),
 p.current_version=v.version,r.retired_at is not null,true,true
 from sv_private.commercial_proposals p
 join sv_private.commercial_proposal_versions v on (v.organization_id,v.client_id,v.proposal_id)=(p.organization_id,p.client_id,p.id)
 join sv_private.commercial_service_references r on (r.organization_id,r.client_id,r.id)=(p.organization_id,p.client_id,p.reference_id)
 left join lateral(select x.decision from sv_private.commercial_proposal_decisions x where (x.organization_id,x.client_id,x.proposal_id,x.version)=(v.organization_id,v.client_id,v.proposal_id,v.version) order by x.step desc limit 1)d on true
 where (p.organization_id,p.client_id,p.id)=(p_org,p_client,p_proposal) and (p_before is null or v.version<p_before)
 order by v.version desc limit 51;
end $$;


create or replace function sv_private.commercial_report(p_org uuid,p_client uuid,p_observed_at timestamptz) returns jsonb
language plpgsql stable set search_path='' as $$
declare n integer;safe boolean;summary jsonb;privacy text;
begin
 if sv_private.commercial_access(p_org,p_client) is not true then raise exception 'Forbidden client' using errcode='42501';end if;
 if p_observed_at is null or not isfinite(p_observed_at) then raise exception 'Invalid report observation' using errcode='55000';end if;
 with heads as materialized (
  select p.organization_id,p.client_id,p.id,p.current_version,p.reference_id
  from sv_private.commercial_proposals p where (p.organization_id,p.client_id)=(p_org,p_client)
  order by p.id limit 1001
 ), rows as materialized (
  select h.id,v.currency,v.billing_unit,v.total_minor,
   sv_private.commercial_effective_state(true,r.retired_at is not null,v.valid_until,(p_observed_at at time zone 'UTC')::date,coalesce(d.decision,'draft')) effective_state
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

commit;
