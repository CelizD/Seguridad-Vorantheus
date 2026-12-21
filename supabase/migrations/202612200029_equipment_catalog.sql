-- F08.01: tenant/site equipment catalog; no custody, transfer or geolocation.
begin;
alter table public.organization_modules drop constraint organization_modules_module_key_check;
alter table public.organization_modules add constraint organization_modules_module_key_check
 check(module_key in ('visitors','monitoring','client_portal','equipment'));

-- Existing and future organizations are opt-in; only the owner can enable the module.
insert into public.organization_modules(organization_id,module_key,enabled)
 select id,'equipment',false from public.organizations on conflict do nothing;
create function sv_private.seed_equipment_module() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 insert into public.organization_modules(organization_id,module_key,enabled) values(new.id,'equipment',false) on conflict do nothing;
 return new;
end $$;
revoke all on function sv_private.seed_equipment_module() from public,anon,authenticated,service_role;
create trigger organization_equipment_module after insert on public.organizations
 for each row execute function sv_private.seed_equipment_module();

create table sv_private.equipment_assets(
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null,site_id uuid not null,
 asset_code text not null check(asset_code ~ '^[A-Z0-9-]{1,32}$'),
 name text not null check(char_length(name) between 1 and 120 and name=btrim(name) and name !~ '[[:cntrl:]]'),
 category text not null check(category in ('radio','flashlight','phone','uniform','protective','other')),
 created_at timestamptz not null default clock_timestamp(),created_by uuid not null,
 retired_at timestamptz,retired_by uuid,
 unique(organization_id,asset_code),
 foreign key(organization_id,site_id) references public.sites(organization_id,id),
 check((retired_at is null)=(retired_by is null))
);
create index equipment_by_site_code on sv_private.equipment_assets(organization_id,site_id,asset_code);
alter table sv_private.equipment_assets enable row level security;
revoke all on sv_private.equipment_assets from public,anon,authenticated,service_role;

create function sv_private.equipment_access(p_org uuid,p_site uuid) returns boolean
language sql stable set search_path='' as $$
 select sv_private.has_role(p_org,array['owner','admin','supervisor'])
 and sv_private.can_read_site(p_org,p_site)
 and exists(select 1 from public.sites s where s.organization_id=p_org and s.id=p_site)
 and exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='equipment' and m.enabled)
$$;
-- Lock the effective authority before writes; no direct table grants to callers.
create function sv_private.lock_equipment_manager(p_org uuid) returns void
language plpgsql set search_path='' as $$
begin
 perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() for share;
 perform 1 from public.organizations o where o.id=p_org and o.status='active' for share;
 if not sv_private.has_role(p_org,array['owner','admin']) then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='equipment' and m.enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
end $$;

create function public.register_equipment(p_org uuid,p_site uuid,p_code text,p_name text,p_category text) returns uuid
language plpgsql security definer set search_path='' as $$
declare v_code text:=upper(btrim(p_code));v_name text:=btrim(p_name);v_id uuid;r sv_private.equipment_assets%rowtype;
begin
 perform sv_private.lock_equipment_manager(p_org);
 perform 1 from public.sites s where s.organization_id=p_org and s.id=p_site for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if v_code is null or v_code !~ '^[A-Z0-9-]{1,32}$' or v_name is null or char_length(v_name) not between 1 and 120
 or v_name ~ '[[:cntrl:]]' or p_category is null or p_category not in ('radio','flashlight','phone','uniform','protective','other')
 then raise exception 'Invalid equipment' using errcode='22023';end if;
 insert into sv_private.equipment_assets(organization_id,site_id,asset_code,name,category,created_by)
 values(p_org,p_site,v_code,v_name,p_category,auth.uid()) on conflict(organization_id,asset_code) do nothing returning id into v_id;
 if v_id is null then
  select * into r from sv_private.equipment_assets e where e.organization_id=p_org and e.asset_code=v_code for update;
  if r.retired_at is null and (r.site_id,r.name,r.category) is not distinct from (p_site,v_name,p_category) then return r.id;end if;
  raise exception 'Asset code already used' using errcode='23505';
 end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'register','equipment_asset',v_id::text,jsonb_build_object('site_id',p_site));
 return v_id;
end $$;

create function public.retire_equipment(p_org uuid,p_asset uuid) returns void
language plpgsql security definer set search_path='' as $$
declare r sv_private.equipment_assets%rowtype;
begin
 perform sv_private.lock_equipment_manager(p_org);
 select * into r from sv_private.equipment_assets e where e.organization_id=p_org and e.id=p_asset for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if r.retired_at is not null then return;end if;
 update sv_private.equipment_assets e set retired_at=clock_timestamp(),retired_by=auth.uid() where e.organization_id=p_org and e.id=p_asset;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'retire','equipment_asset',p_asset::text,jsonb_build_object('site_id',r.site_id));
end $$;

create function public.list_equipment(p_org uuid,p_site uuid,p_after text,p_include_retired boolean)
returns table(asset_id uuid,asset_code text,name text,category text,retired boolean)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.equipment_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 if (p_after is not null and p_after !~ '^[A-Z0-9-]{1,32}$') or p_include_retired is null
 then raise exception 'Invalid page' using errcode='22023';end if;
 return query select e.id,e.asset_code,e.name,e.category,e.retired_at is not null
 from sv_private.equipment_assets e where e.organization_id=p_org and e.site_id=p_site
 and (p_include_retired or e.retired_at is null) and (p_after is null or e.asset_code>p_after)
 order by e.asset_code limit 100;
end $$;
revoke all on function sv_private.equipment_access(uuid,uuid),sv_private.lock_equipment_manager(uuid) from public,anon,authenticated,service_role;
revoke all on function public.register_equipment(uuid,uuid,text,text,text),public.retire_equipment(uuid,uuid),public.list_equipment(uuid,uuid,text,boolean) from public,anon,authenticated,service_role;
grant execute on function public.register_equipment(uuid,uuid,text,text,text),public.retire_equipment(uuid,uuid),public.list_equipment(uuid,uuid,text,boolean) to authenticated;
commit;
