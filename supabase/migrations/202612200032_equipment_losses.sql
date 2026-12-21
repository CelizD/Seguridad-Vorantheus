-- F08.04: administrative reports of missing equipment and verified-by-operator recovery.
begin;
create table sv_private.equipment_losses(
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null,site_id uuid not null,asset_id uuid not null,request_id uuid not null,
 kind text not null check(kind in ('missing','suspected_theft')),
 reported_at timestamptz not null default clock_timestamp(),reported_by uuid not null,
 recovered_at timestamptz,recovered_by uuid,recovered_condition text check(recovered_condition in ('good','worn','damaged')),
 unique(organization_id,request_id),
 foreign key(organization_id,site_id,asset_id) references sv_private.equipment_assets(organization_id,site_id,id),
 check((recovered_at is null and recovered_by is null and recovered_condition is null)
 or (recovered_at is not null and recovered_by is not null and recovered_condition is not null and recovered_at>=reported_at))
);
create unique index equipment_one_unresolved_loss on sv_private.equipment_losses(organization_id,asset_id) where recovered_at is null;
create index equipment_loss_history on sv_private.equipment_losses(organization_id,asset_id,reported_at desc,id desc);
alter table sv_private.equipment_losses enable row level security;
revoke all on sv_private.equipment_losses from public,anon,authenticated,service_role;
create function sv_private.equipment_is_missing(p_org uuid,p_asset uuid) returns boolean
language sql stable set search_path='' as $$
 select exists(select 1 from sv_private.equipment_losses l where l.organization_id=p_org and l.asset_id=p_asset and l.recovered_at is null)
$$;
revoke all on function sv_private.equipment_is_missing(uuid,uuid) from public,anon,authenticated,service_role;

create function public.report_equipment_loss(p_org uuid,p_asset uuid,p_request uuid,p_kind text) returns uuid
language plpgsql security definer set search_path='' as $$
declare a sv_private.equipment_assets%rowtype;l sv_private.equipment_losses%rowtype;v_id uuid;
begin
 perform sv_private.lock_equipment_manager(p_org);
 select * into a from sv_private.equipment_assets x where x.organization_id=p_org and x.id=p_asset for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if p_request is null or p_kind is null or p_kind not in ('missing','suspected_theft') then raise exception 'Invalid report' using errcode='22023';end if;
 select * into l from sv_private.equipment_losses x where x.organization_id=p_org and x.request_id=p_request;
 if found then
  if (l.asset_id,l.kind) is not distinct from (p_asset,p_kind) then return l.id;end if;
  raise exception 'Request reused' using errcode='22023';
 end if;
 if a.retired_at is not null or sv_private.equipment_is_missing(p_org,p_asset) then raise exception 'Equipment unavailable' using errcode='55000';end if;
 insert into sv_private.equipment_losses(organization_id,site_id,asset_id,request_id,kind,reported_by)
 values(p_org,a.site_id,p_asset,p_request,p_kind,auth.uid()) on conflict(organization_id,request_id) do nothing returning id into v_id;
 if v_id is null then
  select * into l from sv_private.equipment_losses x where x.organization_id=p_org and x.request_id=p_request;
  if (l.asset_id,l.kind) is not distinct from (p_asset,p_kind) then return l.id;end if;
  raise exception 'Request reused' using errcode='22023';
 end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'report','equipment_loss',v_id::text,jsonb_build_object('asset_id',p_asset,'site_id',a.site_id));
 return v_id;
end $$;

create function public.recover_equipment(p_org uuid,p_asset uuid,p_loss uuid,p_condition text) returns void
language plpgsql security definer set search_path='' as $$
declare a sv_private.equipment_assets%rowtype;l sv_private.equipment_losses%rowtype;
begin
 perform sv_private.lock_equipment_manager(p_org);
 select * into a from sv_private.equipment_assets x where x.organization_id=p_org and x.id=p_asset for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if p_condition is null or p_condition not in ('good','worn','damaged') then raise exception 'Invalid condition' using errcode='22023';end if;
 select * into l from sv_private.equipment_losses x where x.organization_id=p_org and x.asset_id=p_asset and x.id=p_loss for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if l.recovered_at is not null then
  if l.recovered_condition=p_condition then return;end if;
  raise exception 'Recovery already recorded' using errcode='55000';
 end if;
 update sv_private.equipment_losses x set recovered_at=clock_timestamp(),recovered_by=auth.uid(),recovered_condition=p_condition
 where x.organization_id=p_org and x.id=p_loss;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'recover','equipment_loss',p_loss::text,jsonb_build_object('asset_id',p_asset,'site_id',a.site_id));
end $$;

create or replace function sv_private.last_equipment_condition(p_org uuid,p_asset uuid) returns text
language sql stable set search_path='' as $$
 select result.condition from (
  select coalesce(c.returned_condition,c.issued_condition) as condition,coalesce(c.returned_at,c.issued_at) as observed_at,c.id
  from sv_private.equipment_custodies c where c.organization_id=p_org and c.asset_id=p_asset
  union all
  select m.result_condition,m.completed_at,m.id from sv_private.equipment_maintenance m
  where m.organization_id=p_org and m.asset_id=p_asset and m.completed_at is not null
  union all
  select l.recovered_condition,l.recovered_at,l.id from sv_private.equipment_losses l
  where l.organization_id=p_org and l.asset_id=p_asset and l.recovered_at is not null
 ) result order by result.observed_at desc,result.id desc limit 1
$$;

create or replace function public.open_equipment_maintenance(p_org uuid,p_asset uuid,p_request uuid,p_kind text) returns uuid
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
 if a.retired_at is not null or sv_private.equipment_is_missing(p_org,p_asset) or exists(select 1 from sv_private.equipment_custodies x where x.organization_id=p_org and x.asset_id=p_asset and x.returned_at is null)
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


create or replace function public.complete_equipment_maintenance(p_org uuid,p_asset uuid,p_maintenance uuid,p_condition text) returns void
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
 if sv_private.equipment_is_missing(p_org,p_asset) then raise exception 'Equipment missing' using errcode='55000';end if;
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
 if a.retired_at is not null or sv_private.equipment_is_missing(p_org,p_asset) or exists(select 1 from sv_private.equipment_custodies x where x.organization_id=p_org and x.asset_id=p_asset and x.returned_at is null)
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
 if sv_private.equipment_is_missing(p_org,p_asset) then raise exception 'Equipment missing' using errcode='55000';end if;
 if exists(select 1 from sv_private.equipment_custodies c where c.organization_id=p_org and c.asset_id=p_asset and c.returned_at is null) then raise exception 'Active custody' using errcode='55000';end if;
 if exists(select 1 from sv_private.equipment_maintenance m where m.organization_id=p_org and m.asset_id=p_asset and m.completed_at is null) then raise exception 'Active maintenance' using errcode='55000';end if;
 update sv_private.equipment_assets e set retired_at=clock_timestamp(),retired_by=auth.uid() where e.organization_id=p_org and e.id=p_asset;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'retire','equipment_asset',p_asset::text,jsonb_build_object('site_id',r.site_id));
end $$;




create or replace function public.return_equipment(p_org uuid,p_asset uuid,p_custody uuid,p_condition text) returns void
language plpgsql security definer set search_path='' as $$
declare a sv_private.equipment_assets%rowtype;c sv_private.equipment_custodies%rowtype;
begin
 perform sv_private.lock_equipment_manager(p_org);
 select * into a from sv_private.equipment_assets x where x.organization_id=p_org and x.id=p_asset for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if p_condition is null or p_condition not in ('good','worn','damaged') then raise exception 'Invalid condition' using errcode='22023';end if;
 select * into c from sv_private.equipment_custodies x where x.organization_id=p_org and x.asset_id=p_asset and x.id=p_custody for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if c.returned_at is not null then
  if c.returned_condition=p_condition then return;end if;
  raise exception 'Return already recorded' using errcode='55000';
 end if;
 if sv_private.equipment_is_missing(p_org,p_asset) then raise exception 'Equipment missing' using errcode='55000';end if;
 update sv_private.equipment_custodies x set returned_at=clock_timestamp(),returned_by=auth.uid(),returned_condition=p_condition
 where x.organization_id=p_org and x.id=p_custody;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'return','equipment_custody',p_custody::text,jsonb_build_object('asset_id',p_asset,'site_id',a.site_id));
end $$;


create or replace function public.get_equipment_maintenance(p_org uuid,p_asset uuid)
returns table(maintenance_id uuid,availability text,last_condition text)
language plpgsql stable security definer set search_path='' as $$
declare a sv_private.equipment_assets%rowtype;v_id uuid;v_condition text;
begin
 select * into a from sv_private.equipment_assets x where x.organization_id=p_org and x.id=p_asset;
 if not found or not sv_private.equipment_access(p_org,a.site_id) then raise exception 'Forbidden' using errcode='42501';end if;
 select m.id into v_id from sv_private.equipment_maintenance m where m.organization_id=p_org and m.asset_id=p_asset and m.completed_at is null;
 v_condition:=sv_private.last_equipment_condition(p_org,p_asset);
 return query select v_id,case when a.retired_at is not null then 'retired' when sv_private.equipment_is_missing(p_org,p_asset) then 'missing' when v_id is not null then 'maintenance'
 when exists(select 1 from sv_private.equipment_custodies c where c.organization_id=p_org and c.asset_id=p_asset and c.returned_at is null) then 'in_custody'
 when v_condition='damaged' then 'damaged' else 'available' end,v_condition;
end $$;


create function public.get_equipment_loss(p_org uuid,p_asset uuid)
returns table(loss_id uuid,kind text,reported_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
declare a sv_private.equipment_assets%rowtype;
begin
 select * into a from sv_private.equipment_assets x where x.organization_id=p_org and x.id=p_asset;
 if not found or not sv_private.equipment_access(p_org,a.site_id) then raise exception 'Forbidden' using errcode='42501';end if;
 return query select l.id,l.kind,l.reported_at from sv_private.equipment_losses l where l.organization_id=p_org and l.asset_id=p_asset and l.recovered_at is null;
end $$;
create function public.list_equipment_losses(p_org uuid,p_asset uuid,p_before uuid)
returns table(loss_id uuid,kind text,reported_at timestamptz,recovered_at timestamptz,recovered_condition text)
language plpgsql stable security definer set search_path='' as $$
declare a sv_private.equipment_assets%rowtype;v_before timestamptz;
begin
 select * into a from sv_private.equipment_assets x where x.organization_id=p_org and x.id=p_asset;
 if not found or not sv_private.equipment_access(p_org,a.site_id) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_before is not null then
  select l.reported_at into v_before from sv_private.equipment_losses l where l.organization_id=p_org and l.asset_id=p_asset and l.id=p_before;
  if not found then raise exception 'Invalid cursor' using errcode='22023';end if;
 end if;
 return query select l.id,l.kind,l.reported_at,l.recovered_at,l.recovered_condition from sv_private.equipment_losses l
 where l.organization_id=p_org and l.asset_id=p_asset and (p_before is null or (l.reported_at,l.id)<(v_before,p_before))
 order by l.reported_at desc,l.id desc limit 100;
end $$;
revoke all on function public.report_equipment_loss(uuid,uuid,uuid,text),public.recover_equipment(uuid,uuid,uuid,text),
public.get_equipment_loss(uuid,uuid),public.list_equipment_losses(uuid,uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.report_equipment_loss(uuid,uuid,uuid,text),public.recover_equipment(uuid,uuid,uuid,text),
public.get_equipment_loss(uuid,uuid),public.list_equipment_losses(uuid,uuid,uuid) to authenticated;
commit;
