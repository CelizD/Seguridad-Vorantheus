-- F16.01: optional local integration intent, never an external connection.
begin;
alter table public.organization_modules drop constraint organization_modules_module_key_check;
alter table public.organization_modules add constraint organization_modules_module_key_check
 check(module_key in ('visitors','monitoring','client_portal','equipment','supervision','forms','preregistration','vehicles','panic_drills','communication','automation','integrations'));
insert into public.organization_modules(organization_id,module_key,enabled)
 select id,'integrations',false from public.organizations on conflict do nothing;
create function sv_private.seed_integrations_module() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.organization_modules(organization_id,module_key,enabled) values(new.id,'integrations',false) on conflict do nothing;
 return new;
end $$;
create trigger organization_integrations_module after insert on public.organizations for each row execute function sv_private.seed_integrations_module();
create table sv_private.integration_drafts(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,
 integration_code text not null check(integration_code ~ '^[A-Z0-9][A-Z0-9-]{0,31}$'),
 provider text not null check(provider='qss'),
 purpose text not null check(purpose='maintenance_reference'),
 mode text not null default 'sandbox' check(mode='sandbox'),
 connection_state text not null default 'not_connected' check(connection_state='not_connected'),
 created_at timestamptz not null default clock_timestamp() check(isfinite(created_at)),created_by uuid not null,request_id uuid not null,
 archived_at timestamptz,archived_by uuid,
 unique(organization_id,site_id,integration_code),unique(organization_id,created_by,request_id),unique(organization_id,site_id,id),
 foreign key(organization_id,site_id) references public.sites(organization_id,id),
 check((archived_at is null)=(archived_by is null)),check(archived_at is null or (isfinite(archived_at) and archived_at>=created_at))
);
create unique index integration_one_open_draft on sv_private.integration_drafts(organization_id,site_id,provider) where archived_at is null;
alter table sv_private.integration_drafts enable row level security;
revoke all on sv_private.integration_drafts from public,anon,authenticated,service_role;
create function sv_private.guard_integration_draft() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then raise exception 'Immutable integration draft' using errcode='55000';end if;
 if (new.id,new.organization_id,new.site_id,new.integration_code,new.provider,new.purpose,new.mode,new.connection_state,new.created_at,new.created_by,new.request_id)
 is distinct from (old.id,old.organization_id,old.site_id,old.integration_code,old.provider,old.purpose,old.mode,old.connection_state,old.created_at,old.created_by,old.request_id)
 or old.archived_at is not null or new.archived_at is null or new.archived_by is null then raise exception 'Immutable integration draft' using errcode='55000';end if;
 return new;
end $$;
create trigger integration_draft_immutable before update or delete on sv_private.integration_drafts for each row execute function sv_private.guard_integration_draft();
create function sv_private.integration_draft_access(p_org uuid,p_site uuid) returns boolean language sql stable set search_path='' as $$
 select sv_private.has_role(p_org,array['owner','admin']) and sv_private.can_read_site(p_org,p_site)
 and exists(select 1 from public.organizations o where o.id=p_org and o.status='active')
 and exists(select 1 from public.sites s where s.organization_id=p_org and s.id=p_site)
 and exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='integrations' and m.enabled)
$$;
create function sv_private.lock_integration_owner(p_org uuid,p_site uuid) returns void language plpgsql set search_path='' as $$
begin
 perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() and m.status='active' and m.role='owner' for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organizations o where o.id=p_org and o.status='active' for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='integrations' and m.enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.sites s where s.organization_id=p_org and s.id=p_site for share;
 if not found or not sv_private.integration_draft_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
end $$;
create function public.create_integration_draft(p_org uuid,p_site uuid,p_request uuid,p_code text,p_provider text,p_purpose text,p_mode text) returns uuid
language plpgsql security definer set search_path='' as $$
declare r sv_private.integration_drafts%rowtype;v_code text:=upper(btrim(p_code));
begin
 perform sv_private.lock_integration_owner(p_org,p_site);
 if p_request is null or p_code is null or char_length(p_code)>64 or btrim(p_code)!~'^[A-Za-z0-9][A-Za-z0-9-]{0,31}$'
 or p_provider is distinct from 'qss' or p_purpose is distinct from 'maintenance_reference' or p_mode is distinct from 'sandbox' then raise exception 'Invalid integration draft' using errcode='22023';end if;
 select * into r from sv_private.integration_drafts x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 if not found then
  insert into sv_private.integration_drafts(organization_id,site_id,integration_code,provider,purpose,created_by,request_id)
  values(p_org,p_site,v_code,'qss','maintenance_reference',auth.uid(),p_request)
  on conflict(organization_id,created_by,request_id) do nothing returning * into r;
  if found then
   insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
   values(p_org,'tenant',auth.uid(),'create','integration_draft',r.id::text,jsonb_build_object('site_id',p_site,'provider','qss','purpose','maintenance_reference','mode','sandbox','connection_state','not_connected'));
   return r.id;
  end if;
  select * into r from sv_private.integration_drafts x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
  if not found then raise exception 'Request conflict' using errcode='23505';end if;
 end if;
 if (r.site_id,r.integration_code,r.provider,r.purpose,r.mode) is distinct from (p_site,v_code,p_provider,p_purpose,p_mode) then raise exception 'Request conflict' using errcode='23505';end if;
 return r.id;
end $$;
create function public.archive_integration_draft(p_org uuid,p_site uuid,p_draft uuid) returns void
language plpgsql security definer set search_path='' as $$
declare r sv_private.integration_drafts%rowtype;
begin
 perform sv_private.lock_integration_owner(p_org,p_site);
 select * into r from sv_private.integration_drafts x where x.organization_id=p_org and x.site_id=p_site and x.id=p_draft for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if r.archived_at is not null then return;end if;
 update sv_private.integration_drafts set archived_at=greatest(clock_timestamp(),r.created_at),archived_by=auth.uid() where id=r.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'archive','integration_draft',r.id::text,jsonb_build_object('site_id',p_site,'provider','qss','mode','sandbox','connection_state','not_connected'));
end $$;
create function public.list_integration_drafts(p_org uuid,p_site uuid,p_after text)
returns table(draft_id uuid,integration_code text,provider text,purpose text,mode text,connection_state text,created_at timestamptz,archived_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.integration_draft_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_after is not null and p_after!~'^[A-Z0-9][A-Z0-9-]{0,31}$' then raise exception 'Invalid cursor' using errcode='22023';end if;
 return query select x.id,x.integration_code,x.provider,x.purpose,x.mode,x.connection_state,x.created_at,x.archived_at
 from sv_private.integration_drafts x where x.organization_id=p_org and x.site_id=p_site and (p_after is null or x.integration_code>p_after)
 order by x.integration_code limit 51;
end $$;
revoke all on function sv_private.seed_integrations_module(),sv_private.guard_integration_draft(),sv_private.integration_draft_access(uuid,uuid),sv_private.lock_integration_owner(uuid,uuid),public.create_integration_draft(uuid,uuid,uuid,text,text,text,text),public.archive_integration_draft(uuid,uuid,uuid),public.list_integration_drafts(uuid,uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.create_integration_draft(uuid,uuid,uuid,text,text,text,text),public.archive_integration_draft(uuid,uuid,uuid),public.list_integration_drafts(uuid,uuid,text) to authenticated;
commit;
