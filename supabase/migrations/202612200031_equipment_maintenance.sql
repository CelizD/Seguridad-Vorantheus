-- F08.03: maintenance and administrative availability; no automatic safety certification.
begin;
create table sv_private.equipment_maintenance(
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null,site_id uuid not null,asset_id uuid not null,request_id uuid not null,
 kind text not null check(kind in ('preventive','corrective')),
 opened_at timestamptz not null default clock_timestamp(),opened_by uuid not null,
 completed_at timestamptz,completed_by uuid,
 result_condition text check(result_condition in ('good','worn','damaged')),
 unique(organization_id,request_id),
 foreign key(organization_id,site_id,asset_id) references sv_private.equipment_assets(organization_id,site_id,id),
 check((completed_at is null and completed_by is null and result_condition is null)
   or (completed_at is not null and completed_by is not null and result_condition is not null and completed_at>=opened_at))
);
create unique index equipment_one_open_maintenance on sv_private.equipment_maintenance(organization_id,asset_id) where completed_at is null;
create index equipment_maintenance_history on sv_private.equipment_maintenance(organization_id,asset_id,opened_at desc,id desc);
alter table sv_private.equipment_maintenance enable row level security;
revoke all on sv_private.equipment_maintenance from public,anon,authenticated,service_role;

create function sv_private.last_equipment_condition(p_org uuid,p_asset uuid) returns text
language sql stable set search_path='' as $$
 select result.condition from (
  select coalesce(c.returned_condition,c.issued_condition) as condition,coalesce(c.returned_at,c.issued_at) as observed_at,c.id
  from sv_private.equipment_custodies c where c.organization_id=p_org and c.asset_id=p_asset
  union all
  select m.result_condition,m.completed_at,m.id from sv_private.equipment_maintenance m
  where m.organization_id=p_org and m.asset_id=p_asset and m.completed_at is not null
 ) result order by result.observed_at desc,result.id desc limit 1
$$;
revoke all on function sv_private.last_equipment_condition(uuid,uuid) from public,anon,authenticated,service_role;

create function public.open_equipment_maintenance(p_org uuid,p_asset uuid,p_request uuid,p_kind text) returns uuid
language plpgsql security definer set search_path='' as $$
declare a sv_private.equipment_assets%rowtype;m sv_private.equipment_maintenance%rowtype;v_id uuid;
begin
 perform sv_private.lock_equipment_manager(p_org);
 select * into a from sv_private.equipment_assets x where x.organization_id=p_org and x.id=p_asset for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if p_request is null or p_kind is null or p_kind not in ('preventive','corrective') then raise exception 'Invalid maintenance' using errcode='22023';end if;
 select * into m from sv_private.equipment_maintenance x where x.organization_id=p_org and x.request_id=p_request;
 if found then
  if (m.asset_id,m.kind) is not distinct from (p_asset,p_kind) then return m.id;end if;
  raise exception 'Request reused' using errcode='22023';
 end if;
 if a.retired_at is not null or exists(select 1 from sv_private.equipment_custodies x where x.organization_id=p_org and x.asset_id=p_asset and x.returned_at is null)
 or exists(select 1 from sv_private.equipment_maintenance x where x.organization_id=p_org and x.asset_id=p_asset and x.completed_at is null)
 then raise exception 'Equipment unavailable' using errcode='55000';end if;
 insert into sv_private.equipment_maintenance(organization_id,site_id,asset_id,request_id,kind,opened_by)
 values(p_org,a.site_id,p_asset,p_request,p_kind,auth.uid()) on conflict(organization_id,request_id) do nothing returning id into v_id;
 if v_id is null then
  select * into m from sv_private.equipment_maintenance x where x.organization_id=p_org and x.request_id=p_request;
  if (m.asset_id,m.kind) is not distinct from (p_asset,p_kind) then return m.id;end if;
  raise exception 'Request reused' using errcode='22023';
 end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'open','equipment_maintenance',v_id::text,jsonb_build_object('asset_id',p_asset,'site_id',a.site_id));
 return v_id;
end $$;

create function public.complete_equipment_maintenance(p_org uuid,p_asset uuid,p_maintenance uuid,p_condition text) returns void
language plpgsql security definer set search_path='' as $$
declare a sv_private.equipment_assets%rowtype;m sv_private.equipment_maintenance%rowtype;
begin
 perform sv_private.lock_equipment_manager(p_org);
 select * into a from sv_private.equipment_assets x where x.organization_id=p_org and x.id=p_asset for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if p_condition is null or p_condition not in ('good','worn','damaged') then raise exception 'Invalid result' using errcode='22023';end if;
 select * into m from sv_private.equipment_maintenance x where x.organization_id=p_org and x.asset_id=p_asset and x.id=p_maintenance for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if m.completed_at is not null then
  if m.result_condition=p_condition then return;end if;
  raise exception 'Maintenance already completed' using errcode='55000';
 end if;
 update sv_private.equipment_maintenance x set completed_at=clock_timestamp(),completed_by=auth.uid(),result_condition=p_condition
 where x.organization_id=p_org and x.id=p_maintenance;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'complete','equipment_maintenance',p_maintenance::text,jsonb_build_object('asset_id',p_asset,'site_id',a.site_id));
end $$;

create or replace function public.issue_equipment(p_org uuid,p_asset uuid,p_request uuid,p_guard uuid,p_post uuid,p_condition text) returns uuid
language plpgsql security definer set search_path='' as $$
declare a sv_private.equipment_assets%rowtype;c sv_private.equipment_custodies%rowtype;v_label text;v_id uuid;
begin
 perform sv_private.lock_equipment_manager(p_org);
 select * into a from sv_private.equipment_assets x where x.organization_id=p_org and x.id=p_asset for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if p_request is null or (p_guard is null)=(p_post is null) or p_condition is null or p_condition not in ('good','worn','damaged')
 then raise exception 'Invalid custody' using errcode='22023';end if;
 select * into c from sv_private.equipment_custodies x where x.organization_id=p_org and x.request_id=p_request;
 if found then
  if (c.asset_id,c.guard_user_id,c.post_id,c.issued_condition) is not distinct from (p_asset,p_guard,p_post,p_condition) then return c.id;end if;
  raise exception 'Request reused with different data' using errcode='22023';
 end if;
 if a.retired_at is not null or exists(select 1 from sv_private.equipment_custodies x where x.organization_id=p_org and x.asset_id=p_asset and x.returned_at is null)
 then raise exception 'Asset unavailable' using errcode='55000';end if;
 if p_condition='damaged' or sv_private.last_equipment_condition(p_org,p_asset)='damaged'
 or exists(select 1 from sv_private.equipment_maintenance x where x.organization_id=p_org and x.asset_id=p_asset and x.completed_at is null)
 then raise exception 'Equipment requires maintenance' using errcode='55000';end if;
 if p_guard is not null then
  perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=p_guard and m.role='guard' and m.status='active' for share;
  if not found or not sv_private.personnel_active(p_org,p_guard) then raise exception 'Invalid guard' using errcode='22023';end if;
  perform 1 from public.site_assignments s where s.organization_id=p_org and s.site_id=a.site_id and s.user_id=p_guard for share;
  if not found then raise exception 'Invalid guard site' using errcode='22023';end if;
  select p.display_name into v_label from sv_private.personnel_profiles p where p.organization_id=p_org and p.user_id=p_guard for share;
 else
  select p.name into v_label from public.posts p where p.organization_id=p_org and p.site_id=a.site_id and p.id=p_post for share;
 end if;
 if v_label is null then raise exception 'Invalid recipient' using errcode='22023';end if;
 insert into sv_private.equipment_custodies(organization_id,site_id,asset_id,request_id,guard_user_id,post_id,holder_label,issued_condition,issued_by)
 values(p_org,a.site_id,p_asset,p_request,p_guard,p_post,v_label,p_condition,auth.uid())
 on conflict(organization_id,request_id) do nothing returning id into v_id;
 if v_id is null then
  select * into c from sv_private.equipment_custodies x where x.organization_id=p_org and x.request_id=p_request;
  if (c.asset_id,c.guard_user_id,c.post_id,c.issued_condition) is not distinct from (p_asset,p_guard,p_post,p_condition) then return c.id;end if;
  raise exception 'Request reused with different data' using errcode='22023';
 end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'issue','equipment_custody',v_id::text,jsonb_build_object('asset_id',p_asset,'site_id',a.site_id));
 return v_id;
end $$;


create or replace function public.retire_equipment(p_org uuid,p_asset uuid) returns void
language plpgsql security definer set search_path='' as $$
declare r sv_private.equipment_assets%rowtype;
begin
 perform sv_private.lock_equipment_manager(p_org);
 select * into r from sv_private.equipment_assets e where e.organization_id=p_org and e.id=p_asset for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if r.retired_at is not null then return;end if;
 if exists(select 1 from sv_private.equipment_custodies c where c.organization_id=p_org and c.asset_id=p_asset and c.returned_at is null) then raise exception 'Active custody' using errcode='55000';end if;
 if exists(select 1 from sv_private.equipment_maintenance m where m.organization_id=p_org and m.asset_id=p_asset and m.completed_at is null) then raise exception 'Active maintenance' using errcode='55000';end if;
 update sv_private.equipment_assets e set retired_at=clock_timestamp(),retired_by=auth.uid() where e.organization_id=p_org and e.id=p_asset;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'retire','equipment_asset',p_asset::text,jsonb_build_object('site_id',r.site_id));
end $$;



create or replace function public.get_equipment_asset(p_org uuid,p_asset uuid)
returns table(asset_id uuid,site_id uuid,asset_code text,name text,retired boolean,current_custody_id uuid,holder_kind text,holder_label text,last_condition text)
language plpgsql stable security definer set search_path='' as $$
declare a sv_private.equipment_assets%rowtype;
begin
 select * into a from sv_private.equipment_assets x where x.organization_id=p_org and x.id=p_asset;
 if not found or not sv_private.equipment_access(p_org,a.site_id) then raise exception 'Forbidden' using errcode='42501';end if;
 return query select a.id,a.site_id,a.asset_code,a.name,a.retired_at is not null,
 case when c.returned_at is null then c.id end,
 case when c.id is not null and c.returned_at is null then case when c.guard_user_id is not null then 'guard' else 'post' end end,
 case when c.returned_at is null then c.holder_label end,sv_private.last_equipment_condition(p_org,p_asset)
 from (select 1) t left join lateral (select x.* from sv_private.equipment_custodies x where x.organization_id=p_org and x.asset_id=p_asset order by (x.returned_at is null) desc,x.issued_at desc,x.id desc limit 1) c on true;
end $$;


create function public.get_equipment_maintenance(p_org uuid,p_asset uuid)
returns table(maintenance_id uuid,availability text,last_condition text)
language plpgsql stable security definer set search_path='' as $$
declare a sv_private.equipment_assets%rowtype;v_id uuid;v_condition text;
begin
 select * into a from sv_private.equipment_assets x where x.organization_id=p_org and x.id=p_asset;
 if not found or not sv_private.equipment_access(p_org,a.site_id) then raise exception 'Forbidden' using errcode='42501';end if;
 select m.id into v_id from sv_private.equipment_maintenance m where m.organization_id=p_org and m.asset_id=p_asset and m.completed_at is null;
 v_condition:=sv_private.last_equipment_condition(p_org,p_asset);
 return query select v_id,case when a.retired_at is not null then 'retired' when v_id is not null then 'maintenance'
 when exists(select 1 from sv_private.equipment_custodies c where c.organization_id=p_org and c.asset_id=p_asset and c.returned_at is null) then 'in_custody'
 when v_condition='damaged' then 'damaged' else 'available' end,v_condition;
end $$;

create function public.list_equipment_maintenance(p_org uuid,p_asset uuid,p_before uuid)
returns table(maintenance_id uuid,kind text,opened_at timestamptz,completed_at timestamptz,result_condition text)
language plpgsql stable security definer set search_path='' as $$
declare a sv_private.equipment_assets%rowtype;v_before timestamptz;
begin
 select * into a from sv_private.equipment_assets x where x.organization_id=p_org and x.id=p_asset;
 if not found or not sv_private.equipment_access(p_org,a.site_id) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_before is not null then
  select m.opened_at into v_before from sv_private.equipment_maintenance m where m.organization_id=p_org and m.asset_id=p_asset and m.id=p_before;
  if not found then raise exception 'Invalid cursor' using errcode='22023';end if;
 end if;
 return query select m.id,m.kind,m.opened_at,m.completed_at,m.result_condition from sv_private.equipment_maintenance m
 where m.organization_id=p_org and m.asset_id=p_asset and (p_before is null or (m.opened_at,m.id)<(v_before,p_before))
 order by m.opened_at desc,m.id desc limit 100;
end $$;

revoke all on function public.open_equipment_maintenance(uuid,uuid,uuid,text),public.complete_equipment_maintenance(uuid,uuid,uuid,text),
public.get_equipment_maintenance(uuid,uuid),public.list_equipment_maintenance(uuid,uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.open_equipment_maintenance(uuid,uuid,uuid,text),public.complete_equipment_maintenance(uuid,uuid,uuid,text),
public.get_equipment_maintenance(uuid,uuid),public.list_equipment_maintenance(uuid,uuid,uuid) to authenticated;
commit;
