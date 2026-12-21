-- F08.02: atomic custody movements, condition observations and history.
begin;
alter table sv_private.equipment_assets add constraint equipment_asset_site_unique unique(organization_id,site_id,id);
create table sv_private.equipment_custodies(
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null,site_id uuid not null,asset_id uuid not null,request_id uuid not null,
 guard_user_id uuid,post_id uuid,holder_label text not null,
 issued_condition text not null check(issued_condition in ('good','worn','damaged')),
 issued_at timestamptz not null default clock_timestamp(),issued_by uuid not null,
 returned_condition text check(returned_condition in ('good','worn','damaged')),
 returned_at timestamptz,returned_by uuid,
 unique(organization_id,request_id),
 foreign key(organization_id,site_id,asset_id) references sv_private.equipment_assets(organization_id,site_id,id),
 foreign key(organization_id,guard_user_id) references sv_private.personnel_profiles(organization_id,user_id),
 foreign key(organization_id,site_id,post_id) references public.posts(organization_id,site_id,id),
 check((guard_user_id is null)<>(post_id is null)),
 check((returned_at is null and returned_by is null and returned_condition is null)
    or (returned_at is not null and returned_by is not null and returned_condition is not null and returned_at>=issued_at))
);
create unique index equipment_one_open_custody on sv_private.equipment_custodies(organization_id,asset_id) where returned_at is null;
create index equipment_custody_history on sv_private.equipment_custodies(organization_id,asset_id,issued_at desc,id desc);
alter table sv_private.equipment_custodies enable row level security;
revoke all on sv_private.equipment_custodies from public,anon,authenticated,service_role;

create function public.issue_equipment(p_org uuid,p_asset uuid,p_request uuid,p_guard uuid,p_post uuid,p_condition text) returns uuid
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

create function public.return_equipment(p_org uuid,p_asset uuid,p_custody uuid,p_condition text) returns void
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
 update sv_private.equipment_custodies x set returned_at=clock_timestamp(),returned_by=auth.uid(),returned_condition=p_condition
 where x.organization_id=p_org and x.id=p_custody;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'return','equipment_custody',p_custody::text,jsonb_build_object('asset_id',p_asset,'site_id',a.site_id));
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
 update sv_private.equipment_assets e set retired_at=clock_timestamp(),retired_by=auth.uid() where e.organization_id=p_org and e.id=p_asset;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'retire','equipment_asset',p_asset::text,jsonb_build_object('site_id',r.site_id));
end $$;


create function public.get_equipment_asset(p_org uuid,p_asset uuid)
returns table(asset_id uuid,site_id uuid,asset_code text,name text,retired boolean,current_custody_id uuid,holder_kind text,holder_label text,last_condition text)
language plpgsql stable security definer set search_path='' as $$
declare a sv_private.equipment_assets%rowtype;
begin
 select * into a from sv_private.equipment_assets x where x.organization_id=p_org and x.id=p_asset;
 if not found or not sv_private.equipment_access(p_org,a.site_id) then raise exception 'Forbidden' using errcode='42501';end if;
 return query select a.id,a.site_id,a.asset_code,a.name,a.retired_at is not null,
 case when c.returned_at is null then c.id end,
 case when c.id is not null and c.returned_at is null then case when c.guard_user_id is not null then 'guard' else 'post' end end,
 case when c.returned_at is null then c.holder_label end,coalesce(c.returned_condition,c.issued_condition)
 from (select 1) t left join lateral (select x.* from sv_private.equipment_custodies x where x.organization_id=p_org and x.asset_id=p_asset order by (x.returned_at is null) desc,x.issued_at desc,x.id desc limit 1) c on true;
end $$;

create function public.list_equipment_custodies(p_org uuid,p_asset uuid,p_before uuid)
returns table(custody_id uuid,holder_kind text,holder_label text,issued_at timestamptz,issued_condition text,returned_at timestamptz,returned_condition text)
language plpgsql stable security definer set search_path='' as $$
declare a sv_private.equipment_assets%rowtype;v_before timestamptz;
begin
 select * into a from sv_private.equipment_assets x where x.organization_id=p_org and x.id=p_asset;
 if not found or not sv_private.equipment_access(p_org,a.site_id) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_before is not null then
  select c.issued_at into v_before from sv_private.equipment_custodies c where c.organization_id=p_org and c.asset_id=p_asset and c.id=p_before;
  if not found then raise exception 'Invalid cursor' using errcode='22023';end if;
 end if;
 return query select c.id,case when c.guard_user_id is not null then 'guard' else 'post' end,c.holder_label,c.issued_at,c.issued_condition,c.returned_at,c.returned_condition
 from sv_private.equipment_custodies c where c.organization_id=p_org and c.asset_id=p_asset
 and (p_before is null or (c.issued_at,c.id)<(v_before,p_before)) order by c.issued_at desc,c.id desc limit 100;
end $$;

create function public.list_equipment_guards(p_org uuid,p_site uuid,p_search text)
returns table(user_id uuid,display_name text,employee_number text)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.personnel_admin(p_org) or not sv_private.equipment_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_search is not null and char_length(p_search)>80 then raise exception 'Invalid search' using errcode='22023';end if;
 return query select p.user_id,p.display_name,p.employee_number
 from sv_private.personnel_profiles p join public.organization_members m on m.organization_id=p.organization_id and m.user_id=p.user_id
 join public.site_assignments s on s.organization_id=p.organization_id and s.user_id=p.user_id and s.site_id=p_site
 where p.organization_id=p_org and m.role='guard' and m.status='active' and sv_private.personnel_active(p_org,p.user_id)
 and (p_search is null or position(lower(p_search) in lower(p.display_name))>0 or position(lower(p_search) in lower(p.employee_number))>0)
 order by p.display_name,p.user_id limit 100;
end $$;

revoke all on function public.issue_equipment(uuid,uuid,uuid,uuid,uuid,text),public.return_equipment(uuid,uuid,uuid,text),
public.get_equipment_asset(uuid,uuid),public.list_equipment_custodies(uuid,uuid,uuid),public.list_equipment_guards(uuid,uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.issue_equipment(uuid,uuid,uuid,uuid,uuid,text),public.return_equipment(uuid,uuid,uuid,text),
public.get_equipment_asset(uuid,uuid),public.list_equipment_custodies(uuid,uuid,uuid),public.list_equipment_guards(uuid,uuid,text) to authenticated;
commit;
