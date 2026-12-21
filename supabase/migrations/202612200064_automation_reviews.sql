-- F15.03: explicit human review of simulated results; no operational action.
begin;
alter table sv_private.automation_simulations add unique(organization_id,site_id,rule_id,id);
drop index sv_private.automation_simulations_rule_idx;
create index automation_simulations_rule_idx on sv_private.automation_simulations(organization_id,site_id,rule_id,evaluated_at desc,id desc);
create table sv_private.automation_reviews(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,rule_id uuid not null,run_id uuid not null,
 actor_user_id uuid not null,request_id uuid not null,
 decision text not null check(decision in ('acknowledged','dismissed')),
 reviewed_at timestamptz not null check(isfinite(reviewed_at)),
 effect text not null default 'none' check(effect='none'),
 unique(organization_id,site_id,rule_id,run_id),unique(organization_id,actor_user_id,request_id),
 foreign key(organization_id,site_id,rule_id,run_id) references sv_private.automation_simulations(organization_id,site_id,rule_id,id)
);
alter table sv_private.automation_reviews enable row level security;
revoke all on sv_private.automation_reviews from public,anon,authenticated,service_role;
create function sv_private.guard_automation_review() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Immutable simulation review' using errcode='55000';end $$;
create trigger automation_review_immutable before update or delete on sv_private.automation_reviews for each row execute function sv_private.guard_automation_review();

create function public.list_automation_results(p_org uuid,p_site uuid,p_rule uuid,p_after uuid)
returns table(run_id uuid,evaluated_at timestamptz,examined_count bigint,matched_count bigint,status text,mode text,effect text,review_id uuid,decision text,reviewed_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
declare src text;c_time timestamptz;
begin
 if not sv_private.has_role(p_org,array['owner','admin']) or not sv_private.automation_rule_access(p_org,p_site)
 then raise exception 'Forbidden' using errcode='42501';end if;
 select case r.event_kind when 'coverage_gap' then 'monitoring' when 'form_pending_minutes' then 'forms' when 'maintenance_open_minutes' then 'equipment' end into src
 from sv_private.automation_rules r where r.organization_id=p_org and r.site_id=p_site and r.id=p_rule;
 if not found or not exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key=src and m.enabled)
 then raise exception 'Forbidden' using errcode='42501';end if;
 if p_after is not null then
  select x.evaluated_at into c_time from sv_private.automation_simulations x where x.organization_id=p_org and x.site_id=p_site and x.rule_id=p_rule and x.id=p_after;
  if not found then raise exception 'Invalid cursor' using errcode='22023';end if;
 end if;
 return query select x.id,x.evaluated_at,x.examined_count,x.matched_count,x.status,x.mode,x.effect,v.id,v.decision,v.reviewed_at
 from sv_private.automation_simulations x left join sv_private.automation_reviews v
 on (v.organization_id,v.site_id,v.rule_id,v.run_id)=(x.organization_id,x.site_id,x.rule_id,x.id)
 where x.organization_id=p_org and x.site_id=p_site and x.rule_id=p_rule
 and (p_after is null or (x.evaluated_at,x.id)<(c_time,p_after))
 order by x.evaluated_at desc,x.id desc limit 51;
end $$;

create function public.review_automation_result(p_org uuid,p_site uuid,p_rule uuid,p_run uuid,p_request uuid,p_decision text)
returns uuid language plpgsql security definer set search_path='' as $$
declare r sv_private.automation_rules%rowtype;x sv_private.automation_simulations%rowtype;v sv_private.automation_reviews%rowtype;src text;
begin
 perform sv_private.lock_automation_manager(p_org,p_site);
 if p_request is null or p_decision is null or p_decision not in ('acknowledged','dismissed') then raise exception 'Invalid review' using errcode='22023';end if;
 select * into r from sv_private.automation_rules a where a.organization_id=p_org and a.site_id=p_site and a.id=p_rule for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 src:=case r.event_kind when 'coverage_gap' then 'monitoring' when 'form_pending_minutes' then 'forms' when 'maintenance_open_minutes' then 'equipment' end;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key=src and m.enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 select * into x from sv_private.automation_simulations a where a.organization_id=p_org and a.site_id=p_site and a.rule_id=p_rule and a.id=p_run for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 select * into v from sv_private.automation_reviews a where a.organization_id=p_org and a.site_id=p_site and a.rule_id=p_rule and a.run_id=p_run;
 if not found then
  insert into sv_private.automation_reviews(organization_id,site_id,rule_id,run_id,actor_user_id,request_id,decision,reviewed_at)
  values(p_org,p_site,p_rule,p_run,auth.uid(),p_request,p_decision,greatest(clock_timestamp(),x.evaluated_at))
  on conflict do nothing returning * into v;
  if found then
   insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
   values(p_org,'tenant',auth.uid(),'review','automation_review',v.id::text,jsonb_build_object('site_id',p_site,'rule_id',p_rule,'run_id',p_run,'decision',p_decision,'mode','simulation','effect','none'));
   return v.id;
  end if;
  select * into v from sv_private.automation_reviews a where a.organization_id=p_org and a.site_id=p_site and a.rule_id=p_rule and a.run_id=p_run;
  if not found then raise exception 'Request conflict' using errcode='23505';end if;
 end if;
 if (v.actor_user_id,v.request_id,v.decision) is distinct from (auth.uid(),p_request,p_decision) then raise exception 'Review conflict' using errcode='23505';end if;
 return v.id;
end $$;
revoke all on function sv_private.guard_automation_review(),public.list_automation_results(uuid,uuid,uuid,uuid),public.review_automation_result(uuid,uuid,uuid,uuid,uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.list_automation_results(uuid,uuid,uuid,uuid),public.review_automation_result(uuid,uuid,uuid,uuid,uuid,text) to authenticated;
commit;
