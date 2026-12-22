-- F22.03: internal nonbinding review of immutable simulated proposal versions.
begin;
create table sv_private.commercial_proposal_decisions(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,client_id uuid not null,proposal_id uuid not null,
 version integer not null check(version between 1 and 1000),
 step integer not null check(step in (1,2)),
 decision text not null check((step=1 and decision in ('reviewed','changes_requested')) or (step=2 and decision in ('authorized_internal','changes_requested'))),
 actor_id uuid not null,request_id uuid not null,
 created_at timestamptz not null default clock_timestamp() check(isfinite(created_at)),
 simulation_only boolean not null default true check(simulation_only),
 unique(organization_id,client_id,proposal_id,version,step),unique(organization_id,actor_id,request_id),
 foreign key(organization_id,client_id,proposal_id,version) references sv_private.commercial_proposal_versions(organization_id,client_id,proposal_id,version)
);
alter table sv_private.commercial_proposal_decisions enable row level security;
revoke all on sv_private.commercial_proposal_decisions from public,anon,authenticated,service_role;
create function sv_private.guard_commercial_proposal_decision() returns trigger
language plpgsql set search_path='' as $$
declare p sv_private.commercial_proposals%rowtype;v sv_private.commercial_proposal_versions%rowtype;
 r sv_private.commercial_proposal_decisions%rowtype;
begin
 if tg_op<>'INSERT' then raise exception 'Immutable commercial decision' using errcode='55000';end if;
 if new.actor_id is distinct from auth.uid() or sv_private.commercial_access(new.organization_id,new.client_id) is not true then raise exception 'Forbidden actor' using errcode='42501';end if;
 select * into p from sv_private.commercial_proposals x where (x.organization_id,x.client_id,x.id)=(new.organization_id,new.client_id,new.proposal_id);
 if not found or not exists(select 1 from sv_private.commercial_service_references s where (s.organization_id,s.client_id,s.id)=(p.organization_id,p.client_id,p.reference_id) and s.retired_at is null) then raise exception 'Forbidden active proposal' using errcode='42501';end if;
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
create trigger commercial_proposal_decision_immutable before insert or update or delete
on sv_private.commercial_proposal_decisions for each row execute function sv_private.guard_commercial_proposal_decision();

create function public.decide_commercial_proposal(p_org uuid,p_client uuid,p_proposal uuid,p_version integer,p_step integer,p_decision text,p_request uuid) returns uuid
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
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),p_decision,'commercial_proposal',p_proposal::text,jsonb_build_object('sandbox_only',true,'version',p_version,'step',p_step));
 return d.id;
end $$;

create function public.get_commercial_proposal_review(p_org uuid,p_client uuid,p_proposal uuid,p_version integer) returns jsonb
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
 v_effective:=case when p.current_version<>p_version then 'superseded' when v_retired then 'reference_retired' when (statement_timestamp() at time zone 'UTC')::date>v.valid_until then 'expired' else v_decision end;
 return jsonb_build_object('proposal_id',p_proposal,'version',p_version,'current_version',p.current_version,'valid_until',v.valid_until,'as_of',statement_timestamp(),'decision_state',v_decision,'effective_state',v_effective,'reference_retired',v_retired,'simulation_only',true,'nonbinding',true);
end $$;
revoke all on function sv_private.guard_commercial_proposal_decision(),public.decide_commercial_proposal(uuid,uuid,uuid,integer,integer,text,uuid),public.get_commercial_proposal_review(uuid,uuid,uuid,integer) from public,anon,authenticated,service_role;
grant execute on function public.decide_commercial_proposal(uuid,uuid,uuid,integer,integer,text,uuid),public.get_commercial_proposal_review(uuid,uuid,uuid,integer) to authenticated;
commit;
