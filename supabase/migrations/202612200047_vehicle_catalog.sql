-- F12.01: opt-in tenant/site vehicle catalog. No physical access authorization.
begin;
alter table public.organization_modules drop constraint organization_modules_module_key_check;
alter table public.organization_modules add constraint organization_modules_module_key_check
 check(module_key in ('visitors','monitoring','client_portal','equipment','supervision','forms','preregistration','vehicles'));
insert into public.organization_modules(organization_id,module_key,enabled)
 select id,'vehicles',false from public.organizations on conflict do nothing;
create function sv_private.seed_vehicle_module() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.organization_modules(organization_id,module_key,enabled) values(new.id,'vehicles',false) on conflict do nothing;
 return new;
end $$;
create trigger organization_vehicle_module after insert on public.organizations for each row execute function sv_private.seed_vehicle_module();
create table sv_private.vehicles(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,
 vehicle_code text not null check(vehicle_code ~ '^[A-Z0-9-]{1,32}$' and vehicle_code ~ '[A-Z0-9]'),
 plate text not null check(plate ~ '^[A-Z0-9]{1,12}$'),
 country_code text not null check(country_code ~ '^[A-Z]{2}$'),
 region_code text not null check(region_code ~ '^[A-Z0-9-]{1,12}$' and region_code ~ '[A-Z0-9]'),
 vehicle_type text not null check(vehicle_type in ('car','motorcycle','van','pickup','truck','bus','other')),
 usage_type text not null check(usage_type in ('company','employee','visitor','supplier','contractor','other')),
 created_at timestamptz not null default clock_timestamp(),created_by uuid not null,request_id uuid not null,
 retired_at timestamptz,retired_by uuid,
 unique(organization_id,vehicle_code),unique(organization_id,country_code,region_code,plate),
 unique(organization_id,created_by,request_id),unique(organization_id,site_id,id),
 foreign key(organization_id,site_id) references public.sites(organization_id,id),
 check((retired_at is null)=(retired_by is null)),check(retired_at is null or retired_at>=created_at)
);
create index vehicle_catalog_site_code on sv_private.vehicles(organization_id,site_id,vehicle_code);
alter table sv_private.vehicles enable row level security;
revoke all on sv_private.vehicles from public,anon,authenticated,service_role;
create function sv_private.guard_vehicle_catalog() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then raise exception 'Immutable vehicle' using errcode='55000';end if;
 if (new.id,new.organization_id,new.site_id,new.vehicle_code,new.plate,new.country_code,new.region_code,new.vehicle_type,new.usage_type,new.created_at,new.created_by,new.request_id)
 is distinct from (old.id,old.organization_id,old.site_id,old.vehicle_code,old.plate,old.country_code,old.region_code,old.vehicle_type,old.usage_type,old.created_at,old.created_by,old.request_id)
 or old.retired_at is not null or new.retired_at is null or new.retired_by is null then raise exception 'Immutable vehicle' using errcode='55000';end if;
 return new;
end $$;
create trigger vehicle_catalog_immutable before update or delete on sv_private.vehicles for each row execute function sv_private.guard_vehicle_catalog();
create function sv_private.vehicle_catalog_access(p_org uuid,p_site uuid) returns boolean language sql stable set search_path='' as $$
 select sv_private.has_role(p_org,array['owner','admin','supervisor']) and sv_private.can_read_site(p_org,p_site)
 and exists(select 1 from public.organizations o where o.id=p_org and o.status='active')
 and exists(select 1 from public.sites s where s.organization_id=p_org and s.id=p_site)
 and exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='vehicles' and m.enabled)
$$;
create function sv_private.lock_vehicle_catalog_manager(p_org uuid,p_site uuid) returns void language plpgsql set search_path='' as $$
begin
 perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() and m.status='active' and m.role in ('owner','admin') for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organizations o where o.id=p_org and o.status='active' for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='vehicles' and m.enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.sites s where s.organization_id=p_org and s.id=p_site for share;
 if not found or not sv_private.vehicle_catalog_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
end $$;
create function public.register_vehicle(p_org uuid,p_site uuid,p_request uuid,p_code text,p_plate text,p_country text,p_region text,p_type text,p_usage text) returns uuid
language plpgsql security definer set search_path='' as $$
declare r sv_private.vehicles%rowtype;v_code text:=upper(btrim(p_code));v_plate text:=upper(replace(replace(btrim(p_plate),' ',''),'-',''));v_country text:=upper(btrim(p_country));v_region text:=upper(btrim(p_region));
begin
 perform sv_private.lock_vehicle_catalog_manager(p_org,p_site);
 if p_request is null or p_code is null or char_length(p_code)>64 or btrim(p_code) !~ '^[A-Za-z0-9-]{1,32}$' or v_code !~ '[A-Z0-9]'
 or p_plate is null or char_length(p_plate)>24 or btrim(p_plate) !~ '^[A-Za-z0-9 -]+$' or v_plate !~ '^[A-Z0-9]{1,12}$'
 or p_country is null or char_length(p_country)>8 or btrim(p_country) !~ '^[A-Za-z]{2}$'
 or p_region is null or char_length(p_region)>24 or btrim(p_region) !~ '^[A-Za-z0-9-]{1,12}$' or v_region !~ '[A-Z0-9]'
 or p_type is null or p_type not in ('car','motorcycle','van','pickup','truck','bus','other')
 or p_usage is null or p_usage not in ('company','employee','visitor','supplier','contractor','other') then raise exception 'Invalid vehicle' using errcode='22023';end if;
 select * into r from sv_private.vehicles x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 if not found then
  insert into sv_private.vehicles(organization_id,site_id,vehicle_code,plate,country_code,region_code,vehicle_type,usage_type,created_by,request_id)
  values(p_org,p_site,v_code,v_plate,v_country,v_region,p_type,p_usage,auth.uid(),p_request)
  on conflict(organization_id,created_by,request_id) do nothing returning * into r;
  if found then
   insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
   values(p_org,'tenant',auth.uid(),'register','vehicle',r.id::text,jsonb_build_object('site_id',p_site));
   return r.id;
  end if;
  select * into r from sv_private.vehicles x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
  if not found then raise exception 'Request conflict' using errcode='23505';end if;
 end if;
 if (r.site_id,r.vehicle_code,r.plate,r.country_code,r.region_code,r.vehicle_type,r.usage_type) is distinct from (p_site,v_code,v_plate,v_country,v_region,p_type,p_usage) then raise exception 'Request conflict' using errcode='23505';end if;
 return r.id;
end $$;
create function public.retire_vehicle(p_org uuid,p_site uuid,p_vehicle uuid) returns void
language plpgsql security definer set search_path='' as $$
declare r sv_private.vehicles%rowtype;
begin
 perform sv_private.lock_vehicle_catalog_manager(p_org,p_site);
 select * into r from sv_private.vehicles x where x.organization_id=p_org and x.site_id=p_site and x.id=p_vehicle for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if r.retired_at is not null then return;end if;
 update sv_private.vehicles set retired_at=clock_timestamp(),retired_by=auth.uid() where id=r.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'retire','vehicle',r.id::text,jsonb_build_object('site_id',p_site));
end $$;
create function public.list_vehicles(p_org uuid,p_site uuid,p_after text,p_state text,p_type text,p_usage text)
returns table(vehicle_id uuid,vehicle_code text,plate text,country_code text,region_code text,vehicle_type text,usage_type text,created_at timestamptz,retired_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.vehicle_catalog_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 if (p_after is not null and p_after !~ '^[A-Z0-9-]{1,32}$') or p_state is null or p_state not in ('all','active','retired')
 or (p_type is not null and p_type not in ('car','motorcycle','van','pickup','truck','bus','other'))
 or (p_usage is not null and p_usage not in ('company','employee','visitor','supplier','contractor','other')) then raise exception 'Invalid filters' using errcode='22023';end if;
 return query select v.id,v.vehicle_code,v.plate,v.country_code,v.region_code,v.vehicle_type,v.usage_type,v.created_at,v.retired_at
 from sv_private.vehicles v where v.organization_id=p_org and v.site_id=p_site and (p_after is null or v.vehicle_code>p_after)
 and (p_state='all' or (p_state='active' and v.retired_at is null) or (p_state='retired' and v.retired_at is not null))
 and (p_type is null or v.vehicle_type=p_type) and (p_usage is null or v.usage_type=p_usage)
 order by v.vehicle_code limit 51;
end $$;
revoke all on function sv_private.seed_vehicle_module(),sv_private.guard_vehicle_catalog(),sv_private.vehicle_catalog_access(uuid,uuid),sv_private.lock_vehicle_catalog_manager(uuid,uuid),public.register_vehicle(uuid,uuid,uuid,text,text,text,text,text,text),public.retire_vehicle(uuid,uuid,uuid),public.list_vehicles(uuid,uuid,text,text,text,text) from public,anon,authenticated,service_role;
grant execute on function public.register_vehicle(uuid,uuid,uuid,text,text,text,text,text,text),public.retire_vehicle(uuid,uuid,uuid),public.list_vehicles(uuid,uuid,text,text,text,text) to authenticated;
commit;
