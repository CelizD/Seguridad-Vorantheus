-- F16.02: immutable local mappings, synthetic QSS references, versioned contract only.
begin;
create table sv_private.integration_site_mappings(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,draft_id uuid not null,
 plant_ref text not null check(plant_ref~'^SIM-PLANT-[A-Z0-9][A-Z0-9-]{0,21}$'),
 contract_version integer not null default 1 check(contract_version=1),
 created_at timestamptz not null default clock_timestamp() check(isfinite(created_at)),created_by uuid not null,request_id uuid not null,
 unique(organization_id,site_id,draft_id),unique(organization_id,created_by,request_id),unique(organization_id,site_id,draft_id,id),
 foreign key(organization_id,site_id,draft_id) references sv_private.integration_drafts(organization_id,site_id,id)
);
create table sv_private.integration_asset_mappings(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,draft_id uuid not null,site_mapping_id uuid not null,asset_id uuid not null,
 asset_ref text not null check(asset_ref~'^SIM-ASSET-[A-Z0-9][A-Z0-9-]{0,21}$'),
 contract_version integer not null default 1 check(contract_version=1),
 created_at timestamptz not null default clock_timestamp() check(isfinite(created_at)),created_by uuid not null,request_id uuid not null,
 unique(organization_id,site_id,draft_id,asset_id),unique(organization_id,site_id,draft_id,asset_ref),unique(organization_id,created_by,request_id),
 foreign key(organization_id,site_id,draft_id,site_mapping_id) references sv_private.integration_site_mappings(organization_id,site_id,draft_id,id),
 foreign key(organization_id,site_id,asset_id) references sv_private.equipment_assets(organization_id,site_id,id)
);
create index integration_asset_mapping_page on sv_private.integration_asset_mappings(organization_id,site_id,draft_id,id);
alter table sv_private.integration_site_mappings enable row level security;
alter table sv_private.integration_asset_mappings enable row level security;
revoke all on sv_private.integration_site_mappings,sv_private.integration_asset_mappings from public,anon,authenticated,service_role;
create function sv_private.guard_integration_mapping() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Immutable integration mapping' using errcode='55000';end $$;
create trigger integration_site_mapping_immutable before update or delete on sv_private.integration_site_mappings for each row execute function sv_private.guard_integration_mapping();
create trigger integration_asset_mapping_immutable before update or delete on sv_private.integration_asset_mappings for each row execute function sv_private.guard_integration_mapping();

create function public.create_integration_site_mapping(p_org uuid,p_site uuid,p_draft uuid,p_request uuid,p_plant text,p_version integer) returns uuid
language plpgsql security definer set search_path='' as $$
declare d sv_private.integration_drafts%rowtype;r sv_private.integration_site_mappings%rowtype;
begin
 perform sv_private.lock_integration_owner(p_org,p_site);
 if p_request is null or p_plant is null or p_plant!~'^SIM-PLANT-[A-Z0-9][A-Z0-9-]{0,21}$' or p_version is distinct from 1 then raise exception 'Invalid mapping contract' using errcode='22023';end if;
 select * into d from sv_private.integration_drafts x where (x.organization_id,x.site_id,x.id)=(p_org,p_site,p_draft) for update;
 if not found or d.archived_at is not null then raise exception 'Forbidden' using errcode='42501';end if;
 select * into r from sv_private.integration_site_mappings x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 if not found then
  insert into sv_private.integration_site_mappings(organization_id,site_id,draft_id,plant_ref,created_by,request_id)
  values(p_org,p_site,p_draft,p_plant,auth.uid(),p_request)
  on conflict(organization_id,created_by,request_id) do nothing returning * into r;
  if found then
   insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
   values(p_org,'tenant',auth.uid(),'create','integration_site_mapping',r.id::text,jsonb_build_object('site_id',p_site,'draft_id',p_draft,'contract_version',1,'mode','sandbox'));
   return r.id;
  end if;
  select * into r from sv_private.integration_site_mappings x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
  if not found then raise exception 'Request conflict' using errcode='23505';end if;
 end if;
 if (r.site_id,r.draft_id,r.plant_ref,r.contract_version) is distinct from (p_site,p_draft,p_plant,p_version) then raise exception 'Request conflict' using errcode='23505';end if;
 return r.id;
end $$;
create function public.create_integration_asset_mapping(p_org uuid,p_site uuid,p_draft uuid,p_request uuid,p_asset_code text,p_asset_ref text,p_version integer) returns uuid
language plpgsql security definer set search_path='' as $$
declare d sv_private.integration_drafts%rowtype;plant sv_private.integration_site_mappings%rowtype;asset sv_private.equipment_assets%rowtype;r sv_private.integration_asset_mappings%rowtype;code text:=upper(btrim(p_asset_code));
begin
 perform sv_private.lock_integration_owner(p_org,p_site);
 if p_request is null or p_asset_code is null or char_length(p_asset_code)>64 or btrim(p_asset_code)!~'^[A-Za-z0-9-]{1,32}$'
 or p_asset_ref is null or p_asset_ref!~'^SIM-ASSET-[A-Z0-9][A-Z0-9-]{0,21}$' or p_version is distinct from 1 then raise exception 'Invalid mapping contract' using errcode='22023';end if;
 select * into d from sv_private.integration_drafts x where (x.organization_id,x.site_id,x.id)=(p_org,p_site,p_draft) for update;
 if not found or d.archived_at is not null then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='equipment' and m.enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 select * into plant from sv_private.integration_site_mappings x where (x.organization_id,x.site_id,x.draft_id)=(p_org,p_site,p_draft);
 if not found then raise exception 'Plant mapping required' using errcode='55000';end if;
 select * into asset from sv_private.equipment_assets x where x.organization_id=p_org and x.site_id=p_site and x.asset_code=code and x.retired_at is null for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 select * into r from sv_private.integration_asset_mappings x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 if not found then
  insert into sv_private.integration_asset_mappings(organization_id,site_id,draft_id,site_mapping_id,asset_id,asset_ref,created_by,request_id)
  values(p_org,p_site,p_draft,plant.id,asset.id,p_asset_ref,auth.uid(),p_request)
  on conflict(organization_id,created_by,request_id) do nothing returning * into r;
  if found then
   insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
   values(p_org,'tenant',auth.uid(),'create','integration_asset_mapping',r.id::text,jsonb_build_object('site_id',p_site,'draft_id',p_draft,'contract_version',1,'mode','sandbox'));
   return r.id;
  end if;
  select * into r from sv_private.integration_asset_mappings x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
  if not found then raise exception 'Request conflict' using errcode='23505';end if;
 end if;
 if (r.site_id,r.draft_id,r.site_mapping_id,r.asset_id,r.asset_ref,r.contract_version) is distinct from (p_site,p_draft,plant.id,asset.id,p_asset_ref,p_version) then raise exception 'Request conflict' using errcode='23505';end if;
 return r.id;
end $$;
create function public.get_integration_mappings(p_org uuid,p_site uuid,p_draft uuid,p_after uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare d sv_private.integration_drafts%rowtype;plant jsonb;assets jsonb:='[]'::jsonb;enabled boolean;
begin
 if not sv_private.integration_draft_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into d from sv_private.integration_drafts x where (x.organization_id,x.site_id,x.id)=(p_org,p_site,p_draft);
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 select jsonb_build_object('mapping_id',x.id,'plant_ref',x.plant_ref,'contract_version',x.contract_version,'created_at',x.created_at)
 into plant from sv_private.integration_site_mappings x where (x.organization_id,x.site_id,x.draft_id)=(p_org,p_site,p_draft);
 enabled:=exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='equipment' and m.enabled);
 if p_after is not null and (not enabled or not exists(select 1 from sv_private.integration_asset_mappings x where (x.organization_id,x.site_id,x.draft_id,x.id)=(p_org,p_site,p_draft,p_after))) then raise exception 'Invalid cursor' using errcode='22023';end if;
 if enabled then
  select coalesce(jsonb_agg(to_jsonb(q) order by q.mapping_id),'[]'::jsonb) into assets
  from (select x.id mapping_id,e.asset_code,x.asset_ref,x.contract_version,x.created_at,(e.retired_at is not null) retired
   from sv_private.integration_asset_mappings x join sv_private.equipment_assets e on (e.organization_id,e.site_id,e.id)=(x.organization_id,x.site_id,x.asset_id)
   where (x.organization_id,x.site_id,x.draft_id)=(p_org,p_site,p_draft) and (p_after is null or x.id>p_after)
   order by x.id limit 51) q;
 end if;
 return jsonb_build_object('draft_id',d.id,'draft_code',d.integration_code,'archived',d.archived_at is not null,'connection_state','not_connected','equipment_enabled',enabled,'site_mapping',plant,'assets',assets);
end $$;
revoke all on function sv_private.guard_integration_mapping(),public.create_integration_site_mapping(uuid,uuid,uuid,uuid,text,integer),public.create_integration_asset_mapping(uuid,uuid,uuid,uuid,text,text,integer),public.get_integration_mappings(uuid,uuid,uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.create_integration_site_mapping(uuid,uuid,uuid,uuid,text,integer),public.create_integration_asset_mapping(uuid,uuid,uuid,uuid,text,text,integer),public.get_integration_mappings(uuid,uuid,uuid,uuid) to authenticated;
commit;

 or p_asset_ref is null or p_asset_ref!~'^SIM-ASSET-[A-Z0-9][A-Z0-9-]{0,21}$' or p_version is distinct from 1 then raise exception 'Invalid mapping contract' using errcode='22023';end if;
 select * into d from sv_private.integration_drafts x where (x.organization_id,x.site_id,x.id)=(p_org,p_site,p_draft) for update;
 if not found or d.archived_at is not null then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='equipment' and m.enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 select * into plant from sv_private.integration_site_mappings x where (x.organization_id,x.site_id,x.draft_id)=(p_org,p_site,p_draft);
 if not found then raise exception 'Plant mapping required' using errcode='55000';end if;
 select * into asset from sv_private.equipment_assets x where x.organization_id=p_org and x.site_id=p_site and x.asset_code=code and x.retired_at is null for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 select * into r from sv_private.integration_asset_mappings x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 if not found then
  insert into sv_private.integration_asset_mappings(organization_id,site_id,draft_id,site_mapping_id,asset_id,asset_ref,created_by,request_id)
  values(p_org,p_site,p_draft,plant.id,asset.id,p_asset_ref,auth.uid(),p_request)
  on conflict(organization_id,created_by,request_id) do nothing returning * into r;
  if found then
   insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
   values(p_org,'tenant',auth.uid(),'create','integration_asset_mapping',r.id::text,jsonb_build_object('site_id',p_site,'draft_id',p_draft,'contract_version',1,'mode','sandbox'));
   return r.id;
  end if;
  select * into r from sv_private.integration_asset_mappings x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
  if not found then raise exception 'Request conflict' using errcode='23505';end if;
 end if;
 if (r.site_id,r.draft_id,r.site_mapping_id,r.asset_id,r.asset_ref,r.contract_version) is distinct from (p_site,p_draft,plant.id,asset.id,p_asset_ref,p_version) then raise exception 'Request conflict' using errcode='23505';end if;
 return r.id;
end $$;
create function public.get_integration_mappings(p_org uuid,p_site uuid,p_draft uuid,p_after uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare d sv_private.integration_drafts%rowtype;plant jsonb;assets jsonb:='[]'::jsonb;enabled boolean;
begin
 if not sv_private.integration_draft_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into d from sv_private.integration_drafts x where (x.organization_id,x.site_id,x.id)=(p_org,p_site,p_draft);
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 select jsonb_build_object('mapping_id',x.id,'plant_ref',x.plant_ref,'contract_version',x.contract_version,'created_at',x.created_at)
 into plant from sv_private.integration_site_mappings x where (x.organization_id,x.site_id,x.draft_id)=(p_org,p_site,p_draft);
 enabled:=exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='equipment' and m.enabled);
 if p_after is not null and (not enabled or not exists(select 1 from sv_private.integration_asset_mappings x where (x.organization_id,x.site_id,x.draft_id,x.id)=(p_org,p_site,p_draft,p_after))) then raise exception 'Invalid cursor' using errcode='22023';end if;
 if enabled then
  select coalesce(jsonb_agg(to_jsonb(q) order by q.mapping_id),'[]'::jsonb) into assets
  from (select x.id mapping_id,e.asset_code,x.asset_ref,x.contract_version,x.created_at,(e.retired_at is not null) retired
   from sv_private.integration_asset_mappings x join sv_private.equipment_assets e on (e.organization_id,e.site_id,e.id)=(x.organization_id,x.site_id,x.asset_id)
   where (x.organization_id,x.site_id,x.draft_id)=(p_org,p_site,p_draft) and (p_after is null or x.id>p_after)
   order by x.id limit 51) q;
 end if;
 return jsonb_build_object('draft_id',d.id,'draft_code',d.integration_code,'archived',d.archived_at is not null,'connection_state','not_connected','equipment_enabled',enabled,'site_mapping',plant,'assets',assets);
end $$;
revoke all on function sv_private.guard_integration_mapping(),public.create_integration_site_mapping(uuid,uuid,uuid,uuid,text,integer),public.create_integration_asset_mapping(uuid,uuid,uuid,uuid,text,text,integer),public.get_integration_mappings(uuid,uuid,uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.create_integration_site_mapping(uuid,uuid,uuid,uuid,text,integer),public.create_integration_asset_mapping(uuid,uuid,uuid,uuid,text,text,integer),public.get_integration_mappings(uuid,uuid,uuid,uuid) to authenticated;
commit;
