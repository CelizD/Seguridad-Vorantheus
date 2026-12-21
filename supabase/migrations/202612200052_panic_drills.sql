-- F13.01: training records only. No live alert, delivery or external dispatch.
begin;
alter table public.organization_modules drop constraint organization_modules_module_key_check;
alter table public.organization_modules add constraint organization_modules_module_key_check
 check(module_key in ('visitors','monitoring','client_portal','equipment','supervision','forms','preregistration','vehicles','panic_drills'));
insert into public.organization_modules(organization_id,module_key,enabled)
 select id,'panic_drills',false from public.organizations on conflict do nothing;
create function sv_private.seed_panic_drills_module() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.organization_modules(organization_id,module_key,enabled) values(new.id,'panic_drills',false) on conflict do nothing;
 return new;
end $$;
create trigger organization_panic_drills_module after insert on public.organizations for each row execute function sv_private.seed_panic_drills_module();

create table sv_private.panic_drills(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,post_id uuid not null,
 shift_id uuid not null,actor_user_id uuid not null,request_id uuid not null,
 mode text not null default 'simulation' check(mode='simulation'),
 recorded_at timestamptz not null default clock_timestamp() check(isfinite(recorded_at)),
 unique(organization_id,actor_user_id,request_id),unique(organization_id,shift_id),
 foreign key(organization_id,site_id,post_id) references public.posts(organization_id,site_id,id),
 foreign key(organization_id,site_id,post_id,shift_id,actor_user_id) references sv_private.work_shifts(organization_id,site_id,post_id,id,user_id)
);
create index panic_drills_site_history on sv_private.panic_drills(organization_id,site_id,recorded_at desc,id);
alter table sv_private.panic_drills enable row level security;
revoke all on sv_private.panic_drills from public,anon,authenticated,service_role;
create function sv_private.guard_panic_drill() returns trigger language plpgsql set search_path='' as $$
begin
 raise exception 'Immutable drill' using errcode='55000';
end $$;
create trigger panic_drill_immutable before update or delete on sv_private.panic_drills for each row execute function sv_private.guard_panic_drill();

create function public.record_panic_drill(p_org uuid,p_shift uuid,p_request uuid,p_mode text,p_confirm boolean) returns jsonb
language plpgsql security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;d sv_private.panic_drills%rowtype;t timestamptz;
begin
 if p_shift is null or p_request is null or p_mode is distinct from 'simulation' or p_confirm is distinct from true then raise exception 'Explicit simulation required' using errcode='22023';end if;
 s:=sv_private.visitor_lock_shift(p_org,p_shift);
 perform 1 from public.organizations where id=p_org and status='active' for share;
 if not found then raise exception 'Forbidden drill' using errcode='42501';end if;
 perform 1 from public.organization_modules where organization_id=p_org and module_key='panic_drills' and enabled for share;
 if not found then raise exception 'Forbidden drill' using errcode='42501';end if;
 select * into d from sv_private.panic_drills x where x.organization_id=p_org and x.actor_user_id=auth.uid() and x.request_id=p_request;
 if found then
  if d.shift_id<>s.id then raise exception 'Request conflict' using errcode='22023';end if;
 else
  t:=clock_timestamp();
  if not sv_private.patrol_shift_open(s,t) then raise exception 'Shift closed' using errcode='55000';end if;
  if exists(select 1 from sv_private.panic_drills x where x.organization_id=p_org and x.shift_id=s.id) then raise exception 'Drill already recorded' using errcode='55000';end if;
  insert into sv_private.panic_drills(organization_id,site_id,post_id,shift_id,actor_user_id,request_id,recorded_at)
  values(p_org,s.site_id,s.post_id,s.id,auth.uid(),p_request,t) returning * into d;
  insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
  values(p_org,'tenant',auth.uid(),'record','panic_drill',d.id::text,jsonb_build_object('site_id',s.site_id,'post_id',s.post_id,'shift_id',s.id,'mode','simulation'));
 end if;
 return jsonb_build_object('drill_id',d.id,'mode',d.mode,'recorded_at',d.recorded_at,'dispatch','not_supported');
end $$;
create function public.list_panic_drills(p_org uuid,p_site uuid,p_offset integer)
returns table(drill_id uuid,post_id uuid,shift_id uuid,mode text,recorded_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.has_role(p_org,array['owner','admin','supervisor']) or not sv_private.can_read_site(p_org,p_site)
 or not exists(select 1 from public.organizations where id=p_org and status='active')
 or not exists(select 1 from public.sites where organization_id=p_org and id=p_site)
 or not exists(select 1 from public.organization_modules where organization_id=p_org and module_key='panic_drills' and enabled)
 then raise exception 'Forbidden drill history' using errcode='42501';end if;
 if p_offset is null or p_offset not between 0 and 100000 then raise exception 'Invalid page' using errcode='22023';end if;
 return query select d.id,d.post_id,d.shift_id,d.mode,d.recorded_at from sv_private.panic_drills d where d.organization_id=p_org and d.site_id=p_site order by d.recorded_at desc,d.id offset p_offset limit 51;
end $$;
revoke all on function sv_private.seed_panic_drills_module(),sv_private.guard_panic_drill(),public.record_panic_drill(uuid,uuid,uuid,text,boolean),public.list_panic_drills(uuid,uuid,integer) from public,anon,authenticated,service_role;
grant execute on function public.record_panic_drill(uuid,uuid,uuid,text,boolean),public.list_panic_drills(uuid,uuid,integer) to authenticated;
commit;
