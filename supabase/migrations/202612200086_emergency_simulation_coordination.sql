-- F20.03: append-only administrative coordination of synthetic scenarios.
begin;
create table sv_private.emergency_simulation_transitions(
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null,site_id uuid not null,event_id uuid not null,
 version integer not null,state text not null,simulation_only boolean not null default true check(simulation_only),
 actor_user_id uuid not null,request_id uuid not null,recorded_at timestamptz not null check(isfinite(recorded_at)),
 unique(organization_id,actor_user_id,request_id),unique(event_id,version),
 foreign key(organization_id,site_id,event_id) references sv_private.emergency_simulated_events(organization_id,site_id,id),
 check((version=1 and state='reviewed') or (version=2 and state='closed'))
);
alter table sv_private.emergency_simulation_transitions enable row level security;
revoke all on sv_private.emergency_simulation_transitions from public,anon,authenticated,service_role;
create function sv_private.guard_emergency_simulation_transition() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Immutable simulated transition' using errcode='55000';end $$;
create trigger emergency_simulation_transition_immutable before update or delete on sv_private.emergency_simulation_transitions for each row execute function sv_private.guard_emergency_simulation_transition();
create index emergency_simulation_event_site_cursor on sv_private.emergency_simulated_events(organization_id,site_id,id);
create function public.advance_emergency_simulation(p_org uuid,p_site uuid,p_event uuid,p_request uuid,p_expected_version integer,p_state text,p_confirm_simulation boolean) returns uuid
language plpgsql security definer set search_path='' as $$
declare e sv_private.emergency_simulated_events%rowtype;r sv_private.emergency_simulation_transitions%rowtype;n integer;t timestamptz;
begin
 perform sv_private.lock_emergency_manager(p_org,p_site);
 if p_event is null or p_request is null or p_expected_version is null or p_expected_version not in (0,1)
 or p_state is null or (p_expected_version=0 and p_state<>'reviewed') or (p_expected_version=1 and p_state<>'closed')
 or p_confirm_simulation is distinct from true then raise exception 'Invalid simulated transition' using errcode='22023';end if;
 select * into e from sv_private.emergency_simulated_events x where x.organization_id=p_org and x.site_id=p_site and x.id=p_event and x.simulation_only for update;
 if not found then raise exception 'Forbidden event' using errcode='42501';end if;
 select * into r from sv_private.emergency_simulation_transitions x where x.organization_id=p_org and x.actor_user_id=auth.uid() and x.request_id=p_request;
 if found then
  if (r.site_id,r.event_id,r.version,r.state) is distinct from (p_site,p_event,p_expected_version+1,p_state) then raise exception 'Request conflict' using errcode='23505';end if;
  return r.id;
 end if;
 select coalesce(max(x.version),0),greatest(e.recorded_at,coalesce(max(x.recorded_at),e.recorded_at),clock_timestamp()) into n,t
 from sv_private.emergency_simulation_transitions x where x.event_id=e.id;
 if n<>p_expected_version then raise exception 'Stale simulated state' using errcode='55000';end if;
 insert into sv_private.emergency_simulation_transitions(organization_id,site_id,event_id,version,state,actor_user_id,request_id,recorded_at)
 values(p_org,p_site,p_event,n+1,p_state,auth.uid(),p_request,t)
 on conflict(organization_id,actor_user_id,request_id) do nothing returning * into r;
 if not found then
  select * into r from sv_private.emergency_simulation_transitions x where x.organization_id=p_org and x.actor_user_id=auth.uid() and x.request_id=p_request;
  if not found or (r.site_id,r.event_id,r.version,r.state) is distinct from (p_site,p_event,p_expected_version+1,p_state) then raise exception 'Request conflict' using errcode='23505';end if;
  return r.id;
 end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'advance','emergency_simulation',r.id::text,jsonb_build_object('site_id',p_site,'event_id',p_event,'version',r.version,'state',r.state,'simulation_only',true));
 return r.id;
end $$;
create function public.list_emergency_simulation_coordination(p_org uuid,p_site uuid,p_after uuid,p_state text)
returns table(event_id uuid,scenario_kind text,exercise_mode text,documentation_kind text,simulation_only boolean,recorded_at timestamptz,state text,version integer,state_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if sv_private.has_role(p_org,array['owner','admin']) is not true or sv_private.emergency_coordination_point_access(p_org,p_site) is not true then raise exception 'Forbidden' using errcode='42501';end if;
 if p_state is null or p_state not in ('all','registered','reviewed','closed') then raise exception 'Invalid filter' using errcode='22023';end if;
 return query select e.id,e.scenario_kind,e.exercise_mode,e.documentation_kind,e.simulation_only,e.recorded_at,coalesce(t.state,'registered'),coalesce(t.version,0),coalesce(t.recorded_at,e.recorded_at)
 from sv_private.emergency_simulated_events e
 left join lateral (select x.state,x.version,x.recorded_at from sv_private.emergency_simulation_transitions x where x.event_id=e.id and x.organization_id=p_org and x.site_id=p_site order by x.version desc limit 1) t on true
 where e.organization_id=p_org and e.site_id=p_site and e.simulation_only and (p_after is null or e.id>p_after)
 and (p_state='all' or coalesce(t.state,'registered')=p_state) order by e.id limit 51;
end $$;
revoke all on function sv_private.guard_emergency_simulation_transition(),public.advance_emergency_simulation(uuid,uuid,uuid,uuid,integer,text,boolean),public.list_emergency_simulation_coordination(uuid,uuid,uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.advance_emergency_simulation(uuid,uuid,uuid,uuid,integer,text,boolean),public.list_emergency_simulation_coordination(uuid,uuid,uuid,text) to authenticated;
commit;
