-- F15.02: manual, aggregate, side-effect-free operational evaluation.
begin;
create table sv_private.automation_simulations(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,rule_id uuid not null,
 actor_user_id uuid not null,request_id uuid not null,evaluated_at timestamptz not null check(isfinite(evaluated_at)),
 examined_count bigint not null check(examined_count>=0),matched_count bigint not null check(matched_count between 0 and examined_count),
 status text generated always as (case when examined_count=0 then 'no_data' when matched_count=0 then 'not_matched' else 'matched' end) stored,
 mode text not null default 'simulation' check(mode='simulation'),effect text not null default 'none' check(effect='none'),
 unique(organization_id,actor_user_id,request_id),
 foreign key(organization_id,site_id,rule_id) references sv_private.automation_rules(organization_id,site_id,id)
);
create index automation_simulations_rule_idx on sv_private.automation_simulations(organization_id,site_id,rule_id,evaluated_at);
alter table sv_private.automation_simulations enable row level security;
revoke all on sv_private.automation_simulations from public,anon,authenticated,service_role;
create function sv_private.guard_automation_simulation() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Immutable simulation' using errcode='55000';end $$;
create trigger automation_simulation_immutable before update or delete on sv_private.automation_simulations for each row execute function sv_private.guard_automation_simulation();
create function public.evaluate_automation_rule(p_org uuid,p_site uuid,p_rule uuid,p_request uuid)
returns table(run_id uuid,evaluated_at timestamptz,examined_count bigint,matched_count bigint,status text,mode text,effect text)
language plpgsql security definer set search_path='' as $$
declare r sv_private.automation_rules%rowtype;v sv_private.automation_simulations%rowtype;source_module text;
 t timestamptz;n bigint;m bigint;
begin
 perform sv_private.lock_automation_manager(p_org,p_site);
 if p_request is null then raise exception 'Invalid request' using errcode='22023';end if;
 select * into r from sv_private.automation_rules x where x.organization_id=p_org and x.site_id=p_site and x.id=p_rule for update;
 if not found or r.archived_at is not null then raise exception 'Forbidden' using errcode='42501';end if;
 source_module:=case r.event_kind when 'coverage_gap' then 'monitoring' when 'form_pending_minutes' then 'forms' when 'maintenance_open_minutes' then 'equipment' end;
 perform 1 from public.organization_modules x where x.organization_id=p_org and x.module_key=source_module and x.enabled for share;
 if not found then raise exception 'Source disabled' using errcode='42501';end if;
 select * into v from sv_private.automation_simulations x where x.organization_id=p_org and x.actor_user_id=auth.uid() and x.request_id=p_request;
 if not found then
  t:=clock_timestamp();
  if r.event_kind='coverage_gap' then
   -- Confirmed coverage, identical eligibility to monitoring_overview, without UI pagination.
   select count(*),count(*) filter(where gap>=r.threshold) into n,m from (
    select greatest(c.required_count-(select count(*) from sv_private.work_shifts s
     join sv_private.attendance_events i on i.organization_id=s.organization_id and i.shift_id=s.id and i.kind='in'
     where s.organization_id=p_org and s.site_id=p_site and s.post_id=c.post_id and s.cancelled_at is null
     and s.starts_at<=t and s.ends_at>t and sv_private.personnel_active(p_org,s.user_id) and sv_private.patrol_has_assignment(s)
     and not exists(select 1 from sv_private.attendance_events o where o.organization_id=s.organization_id and o.shift_id=s.id and o.kind='out')),0) as gap
    from sv_private.coverage_targets c where c.organization_id=p_org and c.site_id=p_site
   ) q;
  elsif r.event_kind='form_pending_minutes' then
   select count(*),count(*) filter(where a.assigned_at<=t-make_interval(mins=>r.threshold)) into n,m
   from sv_private.form_assignments a where a.organization_id=p_org and a.site_id=p_site and a.cancelled_at is null and a.assigned_at<=t
   and not exists(select 1 from sv_private.form_responses f where f.organization_id=p_org and f.site_id=p_site and f.assignment_id=a.id);
  elsif r.event_kind='maintenance_open_minutes' then
   select count(*),count(*) filter(where x.opened_at<=t-make_interval(mins=>r.threshold)) into n,m
   from sv_private.equipment_maintenance x where x.organization_id=p_org and x.site_id=p_site and x.completed_at is null and x.opened_at<=t;
  else raise exception 'Invalid event' using errcode='22023';end if;
  insert into sv_private.automation_simulations(organization_id,site_id,rule_id,actor_user_id,request_id,evaluated_at,examined_count,matched_count)
  values(p_org,p_site,p_rule,auth.uid(),p_request,t,n,m)
  on conflict(organization_id,actor_user_id,request_id) do nothing returning * into v;
  if found then
   insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
   values(p_org,'tenant',auth.uid(),'evaluate','automation_simulation',v.id::text,jsonb_build_object('site_id',p_site,'rule_id',p_rule,'status',v.status,'mode','simulation','effect','none'));
  else
   select * into v from sv_private.automation_simulations x where x.organization_id=p_org and x.actor_user_id=auth.uid() and x.request_id=p_request;
   if not found then raise exception 'Request conflict' using errcode='23505';end if;
  end if;
 end if;
 if (v.site_id,v.rule_id) is distinct from (p_site,p_rule) then raise exception 'Request conflict' using errcode='23505';end if;
 return query select v.id,v.evaluated_at,v.examined_count,v.matched_count,v.status,v.mode,v.effect;
end $$;
revoke all on function sv_private.guard_automation_simulation(),public.evaluate_automation_rule(uuid,uuid,uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.evaluate_automation_rule(uuid,uuid,uuid,uuid) to authenticated;
commit;
