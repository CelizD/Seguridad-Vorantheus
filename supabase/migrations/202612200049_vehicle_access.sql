-- F12.03: revalidation at physical confirmation, immutable scoped visitor link.
begin;
alter table sv_private.visitor_visits add constraint visitor_visit_vehicle_scope_key unique(organization_id,site_id,post_id,id);
alter table sv_private.vehicle_movements add column visitor_visit_id uuid,
 add column access_validation text not null default 'legacy_recorded',
 add constraint vehicle_visitor_scope foreign key(organization_id,site_id,post_id,visitor_visit_id) references sv_private.visitor_visits(organization_id,site_id,post_id,id),
 add constraint vehicle_access_link check((access_validation='visitor_confirmed' and visitor_visit_id is not null) or (access_validation in ('legacy_recorded','catalog_confirmed') and visitor_visit_id is null));
alter table sv_private.vehicle_movements alter column access_validation drop default;
create unique index visitor_one_open_vehicle on sv_private.vehicle_movements(organization_id,visitor_visit_id) where visitor_visit_id is not null and exited_at is null;
create or replace function sv_private.guard_vehicle_movement() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then raise exception 'Immutable vehicle movement' using errcode='55000';end if;
 if (new.id,new.organization_id,new.site_id,new.post_id,new.vehicle_id,new.entry_shift_id,new.entry_user_id,new.entry_request,new.entered_at,new.visitor_visit_id,new.access_validation)
 is distinct from (old.id,old.organization_id,old.site_id,old.post_id,old.vehicle_id,old.entry_shift_id,old.entry_user_id,old.entry_request,old.entered_at,old.visitor_visit_id,old.access_validation)
 or old.exited_at is not null or new.exited_at is null or new.exit_shift_id is null or new.exit_user_id is null or new.exit_request is null then raise exception 'Immutable vehicle movement' using errcode='55000';end if;
 return new;
end $$;
-- Shared write path; old RPC cannot bypass mandatory visitor validation.
create function sv_private.register_vehicle_entry_checked(p_org uuid,p_shift uuid,p_request uuid,p_plate text,p_country text,p_region text,p_confirm boolean,p_visit uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;c sv_private.vehicles%rowtype;m sv_private.vehicle_movements%rowtype;t timestamptz;visitor sv_private.visitor_visits%rowtype;
 plate_key text:=upper(replace(replace(btrim(p_plate),' ',''),'-',''));country_key text:=upper(btrim(p_country));region_key text:=upper(btrim(p_region));
begin
 if p_shift is null or p_request is null or p_confirm is distinct from true
 or p_plate is null or char_length(p_plate)>24 or btrim(p_plate) !~ '^[A-Za-z0-9 -]+$' or plate_key !~ '^[A-Z0-9]{1,12}$'
 or p_country is null or char_length(p_country)>8 or btrim(p_country) !~ '^[A-Za-z]{2}$'
 or p_region is null or char_length(p_region)>24 or btrim(p_region) !~ '^[A-Za-z0-9-]{1,12}$' or region_key !~ '[A-Z0-9]'
 then raise exception 'Invalid vehicle entry' using errcode='22023';end if;
 s:=sv_private.lock_vehicle_operator_shift(p_org,p_shift);
 select * into c from sv_private.vehicles v where v.organization_id=p_org and v.site_id=s.site_id and v.plate=plate_key and v.country_code=country_key and v.region_code=region_key for update;
 if not found then raise exception 'Vehicle unavailable' using errcode='55000';end if;
 select * into m from sv_private.vehicle_movements x where x.organization_id=p_org and x.entry_user_id=auth.uid() and x.entry_request=p_request;
 if found then
  if m.vehicle_id<>c.id or m.entry_shift_id<>s.id or m.visitor_visit_id is distinct from p_visit then raise exception 'Request conflict' using errcode='22023';end if;
  return m.id;
 end if;
 if c.usage_type='visitor' and p_visit is null then raise exception 'Visitor link required' using errcode='22023';end if;
 if p_visit is not null then
  select * into visitor from sv_private.visitor_visits v where v.organization_id=p_org and v.site_id=s.site_id and v.post_id=s.post_id and v.id=p_visit for update;
  if not found or visitor.exited_at is not null or exists(select 1 from sv_private.vehicle_movements x where x.organization_id=p_org and x.visitor_visit_id=p_visit and x.exited_at is null) then raise exception 'Visitor unavailable' using errcode='55000';end if;
 end if;
 t:=clock_timestamp();
 if not sv_private.patrol_shift_open(s,t) then raise exception 'Shift closed' using errcode='55000';end if;
 if c.retired_at is not null or c.open_movement_id is not null then raise exception 'Vehicle unavailable' using errcode='55000';end if;
 insert into sv_private.vehicle_movements(organization_id,site_id,post_id,vehicle_id,entry_shift_id,entry_user_id,entry_request,entered_at,visitor_visit_id,access_validation)
 values(p_org,s.site_id,s.post_id,c.id,s.id,auth.uid(),p_request,t,p_visit,case when p_visit is null then 'catalog_confirmed' else 'visitor_confirmed' end) on conflict(organization_id,entry_user_id,entry_request) do nothing returning * into m;
 if not found then
  select * into m from sv_private.vehicle_movements x where x.organization_id=p_org and x.entry_user_id=auth.uid() and x.entry_request=p_request;
  if not found or m.vehicle_id<>c.id or m.entry_shift_id<>s.id or m.visitor_visit_id is distinct from p_visit then raise exception 'Request conflict' using errcode='22023';end if;
  return m.id;
 end if;
 update sv_private.vehicles set open_movement_id=m.id where id=c.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'entry','vehicle_movement',m.id::text,jsonb_build_object('site_id',s.site_id,'post_id',s.post_id,'shift_id',s.id,'vehicle_id',c.id,'visitor_visit_id',p_visit,'access_validation',m.access_validation));
 return m.id;
end $$;
create or replace function public.register_vehicle_entry(p_org uuid,p_shift uuid,p_request uuid,p_plate text,p_country text,p_region text,p_confirm boolean) returns uuid
language sql security definer set search_path='' as $$
 select sv_private.register_vehicle_entry_checked(p_org,p_shift,p_request,p_plate,p_country,p_region,p_confirm,null)
$$;
create function public.register_vehicle_entry_linked(p_org uuid,p_shift uuid,p_request uuid,p_plate text,p_country text,p_region text,p_confirm boolean,p_visit uuid) returns uuid
language sql security definer set search_path='' as $$
 select sv_private.register_vehicle_entry_checked(p_org,p_shift,p_request,p_plate,p_country,p_region,p_confirm,p_visit)
$$;
create function public.validate_vehicle_access(p_org uuid,p_shift uuid,p_plate text,p_country text,p_region text,p_visit uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;c sv_private.vehicles%rowtype;
 plate_key text:=upper(replace(replace(btrim(p_plate),' ',''),'-',''));country_key text:=upper(btrim(p_country));region_key text:=upper(btrim(p_region));
begin
 if not sv_private.patrol_is_operator(p_org) or not exists(select 1 from public.organization_modules where organization_id=p_org and module_key='vehicles' and enabled) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into s from sv_private.work_shifts x where x.organization_id=p_org and x.id=p_shift and x.user_id=auth.uid();
 if not found or not sv_private.patrol_has_assignment(s) or not sv_private.patrol_shift_open(s,clock_timestamp()) then raise exception 'Forbidden shift' using errcode='42501';end if;
 if p_plate is null or char_length(p_plate)>24 or btrim(p_plate) !~ '^[A-Za-z0-9 -]+$' or plate_key !~ '^[A-Z0-9]{1,12}$'
 or p_country is null or char_length(p_country)>8 or btrim(p_country) !~ '^[A-Za-z]{2}$'
 or p_region is null or char_length(p_region)>24 or btrim(p_region) !~ '^[A-Za-z0-9-]{1,12}$' or region_key !~ '[A-Z0-9]' then raise exception 'Invalid vehicle' using errcode='22023';end if;
 select * into c from sv_private.vehicles v where v.organization_id=p_org and v.site_id=s.site_id and v.plate=plate_key and v.country_code=country_key and v.region_code=region_key and v.retired_at is null and v.open_movement_id is null;
 if not found then return jsonb_build_object('status','unavailable');end if;
 if c.usage_type='visitor' and p_visit is null then return jsonb_build_object('status','visitor_required');end if;
 if p_visit is not null and (not exists(select 1 from sv_private.visitor_visits x where x.organization_id=p_org and x.site_id=s.site_id and x.post_id=s.post_id and x.id=p_visit and x.exited_at is null)
 or exists(select 1 from sv_private.vehicle_movements m where m.organization_id=p_org and m.visitor_visit_id=p_visit and m.exited_at is null)) then return jsonb_build_object('status','unavailable');end if;
 return jsonb_build_object('status','eligible','vehicle_type',c.vehicle_type,'usage_type',c.usage_type,'visitor_linked',p_visit is not null);
end $$;
-- Display link status without disclosing visitor identity on the presence list.
create function public.list_shift_vehicle_links(p_org uuid,p_shift uuid,p_offset integer)
returns table(movement_id uuid,plate text,country_code text,region_code text,vehicle_type text,usage_type text,entered_at timestamptz,visitor_visit_id uuid,access_validation text)
language plpgsql stable security definer set search_path='' as $$
begin
 return query select p.movement_id,p.plate,p.country_code,p.region_code,p.vehicle_type,p.usage_type,p.entered_at,m.visitor_visit_id,m.access_validation
 from public.list_shift_vehicle_presence(p_org,p_shift,p_offset) p join sv_private.vehicle_movements m on m.id=p.movement_id order by p.entered_at desc,p.movement_id;
end $$;
revoke all on function sv_private.register_vehicle_entry_checked(uuid,uuid,uuid,text,text,text,boolean,uuid),public.register_vehicle_entry_linked(uuid,uuid,uuid,text,text,text,boolean,uuid),public.validate_vehicle_access(uuid,uuid,text,text,text,uuid),public.list_shift_vehicle_links(uuid,uuid,integer) from public,anon,authenticated,service_role;
grant execute on function public.register_vehicle_entry_linked(uuid,uuid,uuid,text,text,text,boolean,uuid),public.validate_vehicle_access(uuid,uuid,text,text,text,uuid),public.list_shift_vehicle_links(uuid,uuid,integer) to authenticated;
commit;
