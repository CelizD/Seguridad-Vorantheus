-- F15.01: configuration only, simulation-only drafts, no execution engine.
begin;
alter table public.organization_modules drop constraint organization_modules_module_key_check;
alter table public.organization_modules add constraint organization_modules_module_key_check
 check(module_key in ('visitors','monitoring','client_portal','equipment','supervision','forms','preregistration','vehicles','panic_drills','communication','automation'));
insert into public.organization_modules(organization_id,module_key,enabled)
 select id,'automation',false from public.organizations on conflict do nothing;
create function sv_private.seed_automation_module() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.organization_modules(organization_id,module_key,enabled) values(new.id,'automation',false) on conflict do nothing;
 return new;
end $$;
create trigger organization_automation_module after insert on public.organizations for each row execute function sv_private.seed_automation_module();

create table sv_private.automation_rules(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,
 rule_code text not null check(rule_code ~ '^[A-Z0-9][A-Z0-9-]{0,31}$'),
 event_kind text not null check(event_kind in ('coverage_gap','form_pending_minutes','maintenance_open_minutes')),
 threshold integer not null check((event_kind='coverage_gap' and threshold between 1 and 1000) or
 (event_kind in ('form_pending_minutes','maintenance_open_minutes') and threshold between 1 and 43200)),
 action_kind text not null check(action_kind in ('review_preview','notice_preview')),
 mode text not null default 'simulation' check(mode='simulation'),
 created_at timestamptz not null default clock_timestamp() check(isfinite(created_at)),created_by uuid not null,request_id uuid not null,
 archived_at timestamptz,archived_by uuid,
 unique(organization_id,site_id,rule_code),unique(organization_id,created_by,request_id),unique(organization_id,site_id,id),
 foreign key(organization_id,site_id) references public.sites(organization_id,id),
 check((archived_at is null)=(archived_by is null)),check(archived_at is null or (isfinite(archived_at) and archived_at>=created_at))
);
alter table sv_private.automation_rules enable row level security;
revoke all on sv_private.automation_rules from public,anon,authenticated,service_role;
create function sv_private.guard_automation_rule() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then raise exception 'Immutable rule' using errcode='55000';end if;
 if (new.id,new.organization_id,new.site_id,new.rule_code,new.event_kind,new.threshold,new.action_kind,new.mode,new.created_at,new.created_by,new.request_id)
 is distinct from (old.id,old.organization_id,old.site_id,old.rule_code,old.event_kind,old.threshold,old.action_kind,old.mode,old.created_at,old.created_by,old.request_id)
 or old.archived_at is not null or new.archived_at is null or new.archived_by is null then raise exception 'Immutable rule' using errcode='55000';end if;
 return new;
end $$;
create trigger automation_rule_immutable before update or delete on sv_private.automation_rules for each row execute function sv_private.guard_automation_rule();

create function sv_private.automation_rule_access(p_org uuid,p_site uuid) returns boolean language sql stable set search_path='' as $$
 select sv_private.has_role(p_org,array['owner','admin','supervisor']) and sv_private.can_read_site(p_org,p_site)
 and exists(select 1 from public.organizations o where o.id=p_org and o.status='active')
 and exists(select 1 from public.sites s where s.organization_id=p_org and s.id=p_site)
 and exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='automation' and m.enabled)
$$;
create function sv_private.lock_automation_manager(p_org uuid,p_site uuid) returns void language plpgsql set search_path='' as $$
begin
 perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() and m.status='active' and m.role in ('owner','admin') for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organizations o where o.id=p_org and o.status='active' for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='automation' and m.enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.sites s where s.organization_id=p_org and s.id=p_site for share;
 if not found or not sv_private.automation_rule_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
end $$;
create function public.create_automation_rule(p_org uuid,p_site uuid,p_request uuid,p_code text,p_event text,p_threshold integer,p_action text,p_mode text) returns uuid
language plpgsql security definer set search_path='' as $$
declare r sv_private.automation_rules%rowtype;v_code text:=upper(btrim(p_code));
begin
 perform sv_private.lock_automation_manager(p_org,p_site);
 if p_request is null or p_code is null or char_length(p_code)>64 or btrim(p_code) !~ '^[A-Za-z0-9][A-Za-z0-9-]{0,31}$'
 or p_event is null or p_event not in ('coverage_gap','form_pending_minutes','maintenance_open_minutes')
 or p_threshold is null or (p_event='coverage_gap' and p_threshold not between 1 and 1000)
 or (p_event in ('form_pending_minutes','maintenance_open_minutes') and p_threshold not between 1 and 43200)
 or p_action is null or p_action not in ('review_preview','notice_preview') or p_mode is distinct from 'simulation' then raise exception 'Invalid simulation rule' using errcode='22023';end if;
 select * into r from sv_private.automation_rules x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 if not found then
  insert into sv_private.automation_rules(organization_id,site_id,rule_code,event_kind,threshold,action_kind,mode,created_by,request_id)
  values(p_org,p_site,v_code,p_event,p_threshold,p_action,'simulation',auth.uid(),p_request)
  on conflict(organization_id,created_by,request_id) do nothing returning * into r;
  if found then
   insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
   values(p_org,'tenant',auth.uid(),'create','automation_rule',r.id::text,jsonb_build_object('site_id',p_site,'event_kind',p_event,'action_kind',p_action,'mode','simulation'));
   return r.id;
  end if;
  select * into r from sv_private.automation_rules x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
  if not found then raise exception 'Request conflict' using errcode='23505';end if;
 end if;
 if (r.site_id,r.rule_code,r.event_kind,r.threshold,r.action_kind,r.mode) is distinct from (p_site,v_code,p_event,p_threshold,p_action,p_mode) then raise exception 'Request conflict' using errcode='23505';end if;
 return r.id;
end $$;
create function public.archive_automation_rule(p_org uuid,p_site uuid,p_rule uuid) returns void
language plpgsql security definer set search_path='' as $$
declare r sv_private.automation_rules%rowtype;
begin
 perform sv_private.lock_automation_manager(p_org,p_site);
 select * into r from sv_private.automation_rules x where x.organization_id=p_org and x.site_id=p_site and x.id=p_rule for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if r.archived_at is not null then return;end if;
 update sv_private.automation_rules set archived_at=clock_timestamp(),archived_by=auth.uid() where id=r.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'archive','automation_rule',r.id::text,jsonb_build_object('site_id',p_site,'mode','simulation'));
end $$;
create function public.list_automation_rules(p_org uuid,p_site uuid,p_after text)
returns table(rule_id uuid,rule_code text,event_kind text,threshold integer,action_kind text,mode text,created_at timestamptz,archived_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.automation_rule_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_after is not null and p_after !~ '^[A-Z0-9][A-Z0-9-]{0,31}$' then raise exception 'Invalid cursor' using errcode='22023';end if;
 return query select x.id,x.rule_code,x.event_kind,x.threshold,x.action_kind,x.mode,x.created_at,x.archived_at
 from sv_private.automation_rules x where x.organization_id=p_org and x.site_id=p_site and (p_after is null or x.rule_code>p_after)
 and (x.archived_at is null or sv_private.has_role(p_org,array['owner','admin']))
 order by x.rule_code limit 51;
end $$;
revoke all on function sv_private.seed_automation_module(),sv_private.guard_automation_rule(),sv_private.automation_rule_access(uuid,uuid),sv_private.lock_automation_manager(uuid,uuid),public.create_automation_rule(uuid,uuid,uuid,text,text,integer,text,text),public.archive_automation_rule(uuid,uuid,uuid),public.list_automation_rules(uuid,uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.create_automation_rule(uuid,uuid,uuid,text,text,integer,text,text),public.archive_automation_rule(uuid,uuid,uuid),public.list_automation_rules(uuid,uuid,text) to authenticated;
commit;
