-- F20.02: immutable synthetic exercise records, not a real emergency channel.
begin;
create table sv_private.emergency_simulated_events(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,post_id uuid not null,
 coordination_point_id uuid not null,shift_id uuid not null,actor_user_id uuid not null,request_id uuid not null,
 scenario_kind text not null check(scenario_kind in ('fire','medical','evacuation','service_disruption','other')),
 exercise_mode text not null check(exercise_mode in ('tabletop','synthetic')),
 documentation_kind text not null check(documentation_kind in ('none','checklist_declared')),
 simulation_only boolean not null default true check(simulation_only),
 recorded_at timestamptz not null default clock_timestamp() check(isfinite(recorded_at)),
 unique(organization_id,actor_user_id,request_id),unique(organization_id,site_id,id),
 foreign key(organization_id,site_id,post_id,coordination_point_id) references sv_private.emergency_coordination_points(organization_id,site_id,post_id,id),
 foreign key(organization_id,site_id,post_id,shift_id,actor_user_id) references sv_private.work_shifts(organization_id,site_id,post_id,id,user_id)

);
create index emergency_simulated_event_shift_recent on sv_private.emergency_simulated_events(organization_id,shift_id,recorded_at desc,id);
create index emergency_simulated_event_site_recent on sv_private.emergency_simulated_events(organization_id,site_id,recorded_at desc,id);
alter table sv_private.emergency_simulated_events enable row level security;
revoke all on sv_private.emergency_simulated_events from public,anon,authenticated,service_role;
create function sv_private.guard_emergency_simulated_event() returns trigger language plpgsql set search_path='' as $$
begin
 raise exception 'Immutable simulated event' using errcode='55000';
end $$;
create trigger emergency_simulated_event_immutable before update or delete on sv_private.emergency_simulated_events for each row execute function sv_private.guard_emergency_simulated_event();
create function sv_private.lock_emergency_operator_shift(p_org uuid,p_shift uuid) returns sv_private.work_shifts
language plpgsql set search_path='' as $$
declare s sv_private.work_shifts%rowtype;
begin
 s:=sv_private.visitor_lock_shift(p_org,p_shift);
 perform 1 from public.organizations where id=p_org and status='active' for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules where organization_id=p_org and module_key='emergencies' and enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.sites where organization_id=p_org and id=s.site_id for share;
 if not found or sv_private.patrol_is_operator(p_org) is not true then raise exception 'Forbidden' using errcode='42501';end if;
 return s;
end $$;
create function sv_private.read_emergency_operator_shift(p_org uuid,p_shift uuid) returns sv_private.work_shifts
language plpgsql stable set search_path='' as $$
declare s sv_private.work_shifts%rowtype;
begin
 if sv_private.patrol_is_operator(p_org) is not true or not exists(select 1 from public.organizations where id=p_org and status='active')
 or not exists(select 1 from public.organization_modules where organization_id=p_org and module_key='emergencies' and enabled) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into s from sv_private.work_shifts x where x.organization_id=p_org and x.id=p_shift and x.user_id=auth.uid();
 if not found or sv_private.patrol_has_assignment(s) is not true or sv_private.patrol_shift_open(s,statement_timestamp()) is not true then raise exception 'Forbidden shift' using errcode='42501';end if;
 return s;
end $$;
create function public.can_record_emergency_simulation(p_org uuid,p_shift uuid) returns boolean
language plpgsql stable security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;
begin
 s:=sv_private.read_emergency_operator_shift(p_org,p_shift);
 return exists(select 1 from sv_private.emergency_coordination_points p where p.organization_id=p_org and p.site_id=s.site_id and p.post_id=s.post_id and p.retired_at is null);
end $$;
create function public.record_emergency_simulated_event(p_org uuid,p_shift uuid,p_request uuid,p_scenario text,p_mode text,p_documentation_kind text,p_confirm_simulation boolean) returns uuid
language plpgsql security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;r sv_private.emergency_simulated_events%rowtype;p sv_private.emergency_coordination_points%rowtype;
 t timestamptz;
begin
 if p_shift is null or p_request is null or p_confirm_simulation is distinct from true
 or p_scenario is null or p_scenario not in ('fire','medical','evacuation','service_disruption','other')
 or p_mode is null or p_mode not in ('tabletop','synthetic')
 or p_documentation_kind is null or p_documentation_kind not in ('none','checklist_declared')
 then raise exception 'Invalid simulated event' using errcode='22023';end if;
 s:=sv_private.lock_emergency_operator_shift(p_org,p_shift);
 if sv_private.patrol_shift_open(s,clock_timestamp()) is not true then raise exception 'Simulation unavailable' using errcode='55000';end if;
 select * into r from sv_private.emergency_simulated_events x where x.organization_id=p_org and x.actor_user_id=auth.uid() and x.request_id=p_request;
 if found then
  if (r.shift_id,r.scenario_kind,r.exercise_mode,r.documentation_kind) is distinct from (s.id,p_scenario,p_mode,p_documentation_kind) then raise exception 'Request conflict' using errcode='23505';end if;
  return r.id;
 end if;
 select * into p from sv_private.emergency_coordination_points x where x.organization_id=p_org and x.site_id=s.site_id and x.post_id=s.post_id and x.retired_at is null for share;
 t:=clock_timestamp();
 if p.id is null or sv_private.patrol_shift_open(s,t) is not true then raise exception 'Simulation unavailable' using errcode='55000';end if;
 insert into sv_private.emergency_simulated_events(organization_id,site_id,post_id,coordination_point_id,shift_id,actor_user_id,request_id,scenario_kind,exercise_mode,documentation_kind,recorded_at)
 values(p_org,s.site_id,s.post_id,p.id,s.id,auth.uid(),p_request,p_scenario,p_mode,p_documentation_kind,t)
 on conflict(organization_id,actor_user_id,request_id) do nothing returning * into r;
 if not found then
  select * into r from sv_private.emergency_simulated_events x where x.organization_id=p_org and x.actor_user_id=auth.uid() and x.request_id=p_request;
  if not found or (r.shift_id,r.scenario_kind,r.exercise_mode,r.documentation_kind) is distinct from (s.id,p_scenario,p_mode,p_documentation_kind) then raise exception 'Request conflict' using errcode='23505';end if;
  return r.id;
 end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'record','emergency_simulated_event',r.id::text,jsonb_build_object('site_id',s.site_id,'post_id',s.post_id,'shift_id',s.id,'coordination_point_id',p.id,'scenario_kind',p_scenario,'documentation_kind',p_documentation_kind,'simulation_only',true));
 return r.id;
end $$;
create function public.list_shift_emergency_simulated_events(p_org uuid,p_shift uuid)
returns table(event_id uuid,scenario_kind text,exercise_mode text,documentation_kind text,simulation_only boolean,recorded_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;
begin
 s:=sv_private.read_emergency_operator_shift(p_org,p_shift);
 return query select r.id,r.scenario_kind,r.exercise_mode,r.documentation_kind,r.simulation_only,r.recorded_at
 from sv_private.emergency_simulated_events r
 where r.organization_id=p_org and r.site_id=s.site_id and r.post_id=s.post_id and r.shift_id=s.id and r.actor_user_id=auth.uid()
 order by r.recorded_at desc,r.id limit 20;
end $$;
revoke all on function sv_private.guard_emergency_simulated_event(),sv_private.lock_emergency_operator_shift(uuid,uuid),sv_private.read_emergency_operator_shift(uuid,uuid),public.can_record_emergency_simulation(uuid,uuid),public.record_emergency_simulated_event(uuid,uuid,uuid,text,text,text,boolean),public.list_shift_emergency_simulated_events(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.can_record_emergency_simulation(uuid,uuid),public.record_emergency_simulated_event(uuid,uuid,uuid,text,text,text,boolean),public.list_shift_emergency_simulated_events(uuid,uuid) to authenticated;
commit;
