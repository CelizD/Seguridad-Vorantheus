-- F12.02: physically confirmed, shift-scoped vehicle entry/exit, no automatic access grant.
begin;
alter table sv_private.work_shifts add constraint work_shift_vehicle_scope_key unique(organization_id,site_id,post_id,id,user_id);
create table sv_private.vehicle_movements(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,post_id uuid not null,vehicle_id uuid not null,
 entry_shift_id uuid not null,entry_user_id uuid not null,entry_request uuid not null,entered_at timestamptz not null default clock_timestamp(),
 exit_shift_id uuid,exit_user_id uuid,exit_request uuid,exited_at timestamptz,
 open_vehicle_id uuid generated always as (case when exited_at is null then vehicle_id else null end) stored,
 unique(organization_id,entry_user_id,entry_request),unique(organization_id,exit_user_id,exit_request),unique(open_vehicle_id,id),
 foreign key(organization_id,site_id,vehicle_id) references sv_private.vehicles(organization_id,site_id,id),
 foreign key(organization_id,site_id,post_id) references public.posts(organization_id,site_id,id),
 foreign key(organization_id,site_id,post_id,entry_shift_id,entry_user_id) references sv_private.work_shifts(organization_id,site_id,post_id,id,user_id),
 foreign key(organization_id,site_id,post_id,exit_shift_id,exit_user_id) references sv_private.work_shifts(organization_id,site_id,post_id,id,user_id),
 check((exit_shift_id is null and exit_user_id is null and exit_request is null and exited_at is null) or (exit_shift_id is not null and exit_user_id is not null and exit_request is not null and exited_at is not null and exited_at>=entered_at)),
 check(isfinite(entered_at) and (exited_at is null or isfinite(exited_at)))
);
create unique index vehicle_one_open_movement on sv_private.vehicle_movements(organization_id,vehicle_id) where exited_at is null;
create index vehicle_open_post on sv_private.vehicle_movements(organization_id,site_id,post_id,entered_at desc,id) where exited_at is null;
create index vehicle_movement_history on sv_private.vehicle_movements(organization_id,site_id,entered_at desc,id);
alter table sv_private.vehicle_movements enable row level security;
revoke all on sv_private.vehicle_movements from public,anon,authenticated,service_role;
alter table sv_private.vehicles add column open_movement_id uuid,
 add constraint vehicle_open_movement_key unique(id,open_movement_id),
 add constraint vehicle_not_retired_while_present check(retired_at is null or open_movement_id is null),
 add constraint vehicle_open_receipt foreign key(id,open_movement_id) references sv_private.vehicle_movements(open_vehicle_id,id) deferrable initially deferred;
alter table sv_private.vehicle_movements add constraint vehicle_movement_reciprocal foreign key(open_vehicle_id,id) references sv_private.vehicles(id,open_movement_id) deferrable initially deferred;
create or replace function sv_private.guard_vehicle_catalog() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then raise exception 'Immutable vehicle' using errcode='55000';end if;
 if (new.id,new.organization_id,new.site_id,new.vehicle_code,new.plate,new.country_code,new.region_code,new.vehicle_type,new.usage_type,new.created_at,new.created_by,new.request_id)
 is distinct from (old.id,old.organization_id,old.site_id,old.vehicle_code,old.plate,old.country_code,old.region_code,old.vehicle_type,old.usage_type,old.created_at,old.created_by,old.request_id)
 then raise exception 'Immutable vehicle' using errcode='55000';end if;
 if old.retired_at is null and new.retired_at is null and new.retired_by is null and (old.open_movement_id is null)<>(new.open_movement_id is null) then return new;end if;
 if old.retired_at is not null or new.retired_at is null or new.retired_by is null or old.open_movement_id is not null or new.open_movement_id is not null then raise exception 'Immutable vehicle' using errcode='55000';end if;
 return new;
end $$;
create or replace function public.retire_vehicle(p_org uuid,p_site uuid,p_vehicle uuid) returns void
language plpgsql security definer set search_path='' as $$
declare r sv_private.vehicles%rowtype;
begin
 perform sv_private.lock_vehicle_catalog_manager(p_org,p_site);
 select * into r from sv_private.vehicles x where x.organization_id=p_org and x.site_id=p_site and x.id=p_vehicle for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if r.retired_at is not null then return;end if;
 if r.open_movement_id is not null then raise exception 'Vehicle present' using errcode='55000';end if;
 update sv_private.vehicles set retired_at=clock_timestamp(),retired_by=auth.uid() where id=r.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'retire','vehicle',r.id::text,jsonb_build_object('site_id',p_site));
end $$;
create function sv_private.guard_vehicle_movement() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then raise exception 'Immutable vehicle movement' using errcode='55000';end if;
 if (new.id,new.organization_id,new.site_id,new.post_id,new.vehicle_id,new.entry_shift_id,new.entry_user_id,new.entry_request,new.entered_at)
 is distinct from (old.id,old.organization_id,old.site_id,old.post_id,old.vehicle_id,old.entry_shift_id,old.entry_user_id,old.entry_request,old.entered_at)
 or old.exited_at is not null or new.exited_at is null or new.exit_shift_id is null or new.exit_user_id is null or new.exit_request is null then raise exception 'Immutable vehicle movement' using errcode='55000';end if;
 return new;
end $$;
create trigger vehicle_movement_immutable before update or delete on sv_private.vehicle_movements for each row execute function sv_private.guard_vehicle_movement();
create function sv_private.lock_vehicle_operator_shift(p_org uuid,p_shift uuid) returns sv_private.work_shifts language plpgsql set search_path='' as $$
declare s sv_private.work_shifts%rowtype;
begin
 s:=sv_private.visitor_lock_shift(p_org,p_shift);
 perform 1 from public.organization_modules where organization_id=p_org and module_key='vehicles' and enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 return s;
end $$;
create function public.register_vehicle_entry(p_org uuid,p_shift uuid,p_request uuid,p_plate text,p_country text,p_region text,p_confirm boolean) returns uuid
language plpgsql security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;c sv_private.vehicles%rowtype;m sv_private.vehicle_movements%rowtype;t timestamptz;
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
  if m.vehicle_id<>c.id or m.entry_shift_id<>s.id then raise exception 'Request conflict' using errcode='22023';end if;
  return m.id;
 end if;
 t:=clock_timestamp();
 if not sv_private.patrol_shift_open(s,t) then raise exception 'Shift closed' using errcode='55000';end if;
 if c.retired_at is not null or c.open_movement_id is not null then raise exception 'Vehicle unavailable' using errcode='55000';end if;
 insert into sv_private.vehicle_movements(organization_id,site_id,post_id,vehicle_id,entry_shift_id,entry_user_id,entry_request,entered_at)
 values(p_org,s.site_id,s.post_id,c.id,s.id,auth.uid(),p_request,t) on conflict(organization_id,entry_user_id,entry_request) do nothing returning * into m;
 if not found then
  select * into m from sv_private.vehicle_movements x where x.organization_id=p_org and x.entry_user_id=auth.uid() and x.entry_request=p_request;
  if not found or m.vehicle_id<>c.id or m.entry_shift_id<>s.id then raise exception 'Request conflict' using errcode='22023';end if;
  return m.id;
 end if;
 update sv_private.vehicles set open_movement_id=m.id where id=c.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'entry','vehicle_movement',m.id::text,jsonb_build_object('site_id',s.site_id,'post_id',s.post_id,'shift_id',s.id,'vehicle_id',c.id));
 return m.id;
end $$;
create function public.register_vehicle_exit(p_org uuid,p_shift uuid,p_movement uuid,p_request uuid,p_confirm boolean) returns timestamptz
language plpgsql security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;c sv_private.vehicles%rowtype;m sv_private.vehicle_movements%rowtype;t timestamptz;
begin
 if p_shift is null or p_movement is null or p_request is null or p_confirm is distinct from true then raise exception 'Invalid exit' using errcode='22023';end if;
 s:=sv_private.lock_vehicle_operator_shift(p_org,p_shift);
 select * into m from sv_private.vehicle_movements x where x.organization_id=p_org and x.site_id=s.site_id and x.post_id=s.post_id and x.id=p_movement;
 if not found then raise exception 'Forbidden movement' using errcode='42501';end if;
 select * into c from sv_private.vehicles v where v.id=m.vehicle_id and v.organization_id=p_org and v.site_id=s.site_id for update;
 select * into m from sv_private.vehicle_movements x where x.id=p_movement and x.organization_id=p_org and x.site_id=s.site_id and x.post_id=s.post_id for update;
 if not found then raise exception 'Forbidden movement' using errcode='42501';end if;
 if m.exited_at is not null then
  if m.exit_user_id=auth.uid() and m.exit_shift_id=s.id and m.exit_request=p_request then return m.exited_at;end if;
  raise exception 'Movement closed' using errcode='55000';
 end if;
 t:=clock_timestamp();
 if not sv_private.patrol_shift_open(s,t) or c.open_movement_id is distinct from m.id then raise exception 'Movement unavailable' using errcode='55000';end if;
 if exists(select 1 from sv_private.vehicle_movements x where x.organization_id=p_org and x.exit_user_id=auth.uid() and x.exit_request=p_request) then raise exception 'Request conflict' using errcode='22023';end if;
 update sv_private.vehicle_movements set exit_shift_id=s.id,exit_user_id=auth.uid(),exit_request=p_request,exited_at=t where id=m.id;
 update sv_private.vehicles set open_movement_id=null where id=c.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'exit','vehicle_movement',m.id::text,jsonb_build_object('site_id',s.site_id,'post_id',s.post_id,'shift_id',s.id,'vehicle_id',c.id));
 return t;
end $$;
create function public.list_shift_vehicle_presence(p_org uuid,p_shift uuid,p_offset integer)
returns table(movement_id uuid,plate text,country_code text,region_code text,vehicle_type text,usage_type text,entered_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;
begin
 if p_offset is null or p_offset<0 or p_offset>100000 then raise exception 'Invalid page' using errcode='22023';end if;
 if not sv_private.patrol_is_operator(p_org) or not exists(select 1 from public.organization_modules where organization_id=p_org and module_key='vehicles' and enabled) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into s from sv_private.work_shifts x where x.organization_id=p_org and x.id=p_shift and x.user_id=auth.uid();
 if not found or not sv_private.patrol_has_assignment(s) or not sv_private.patrol_shift_open(s,clock_timestamp()) then raise exception 'Forbidden shift' using errcode='42501';end if;
 return query select m.id,c.plate,c.country_code,c.region_code,c.vehicle_type,c.usage_type,m.entered_at from sv_private.vehicle_movements m
 join sv_private.vehicles c on c.organization_id=m.organization_id and c.site_id=m.site_id and c.id=m.vehicle_id and c.open_movement_id=m.id
 where m.organization_id=p_org and m.site_id=s.site_id and m.post_id=s.post_id and m.exited_at is null order by m.entered_at desc,m.id offset p_offset limit 21;
end $$;
revoke all on function sv_private.guard_vehicle_movement(),sv_private.lock_vehicle_operator_shift(uuid,uuid),public.register_vehicle_entry(uuid,uuid,uuid,text,text,text,boolean),public.register_vehicle_exit(uuid,uuid,uuid,uuid,boolean),public.list_shift_vehicle_presence(uuid,uuid,integer) from public,anon,authenticated,service_role;
grant execute on function public.register_vehicle_entry(uuid,uuid,uuid,text,text,text,boolean),public.register_vehicle_exit(uuid,uuid,uuid,uuid,boolean),public.list_shift_vehicle_presence(uuid,uuid,integer) to authenticated;
commit;
