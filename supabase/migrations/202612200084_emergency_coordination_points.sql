-- F20.01: opt-in emergency coordination references; no emergency dispatch, events or safety certification.
begin;
alter table public.organization_modules drop constraint organization_modules_module_key_check;
alter table public.organization_modules add constraint organization_modules_module_key_check
 check(module_key in ('visitors','monitoring','client_portal','equipment','supervision','forms','preregistration','vehicles','panic_drills','communication','automation','integrations','indicators','asset_goods','parcels','emergencies'));
insert into public.organization_modules(organization_id,module_key,enabled)
 select id,'emergencies',false from public.organizations on conflict do nothing;
create function sv_private.seed_emergencies_module() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.organization_modules(organization_id,module_key,enabled) values(new.id,'emergencies',false) on conflict do nothing;
 return new;
end $$;
create trigger organization_emergencies_module after insert on public.organizations for each row execute function sv_private.seed_emergencies_module();
create table sv_private.emergency_coordination_points(
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null,site_id uuid not null,post_id uuid not null,
 created_at timestamptz not null default clock_timestamp() check(isfinite(created_at)),created_by uuid not null,request_id uuid not null,
 retired_at timestamptz,retired_by uuid,
 unique(organization_id,created_by,request_id),unique(organization_id,site_id,post_id,id),
 foreign key(organization_id,site_id,post_id) references public.posts(organization_id,site_id,id),
 check((retired_at is null)=(retired_by is null)),check(retired_at is null or (isfinite(retired_at) and retired_at>=created_at))
);
create unique index emergency_coordination_point_active_post on sv_private.emergency_coordination_points(organization_id,site_id,post_id) where retired_at is null;
create index emergency_coordination_point_site_cursor on sv_private.emergency_coordination_points(organization_id,site_id,id);
alter table sv_private.emergency_coordination_points enable row level security;
revoke all on sv_private.emergency_coordination_points from public,anon,authenticated,service_role;
create function sv_private.guard_emergency_coordination_point() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then raise exception 'Immutable coordination point' using errcode='55000';end if;
 if (new.id,new.organization_id,new.site_id,new.post_id,new.created_at,new.created_by,new.request_id)
 is distinct from (old.id,old.organization_id,old.site_id,old.post_id,old.created_at,old.created_by,old.request_id)
 or old.retired_at is not null or new.retired_at is null or new.retired_by is null then raise exception 'Immutable coordination point' using errcode='55000';end if;
 return new;
end $$;
create trigger emergency_coordination_point_immutable before update or delete on sv_private.emergency_coordination_points for each row execute function sv_private.guard_emergency_coordination_point();
create function sv_private.emergency_coordination_point_access(p_org uuid,p_site uuid) returns boolean language sql stable set search_path='' as $$
 select sv_private.has_role(p_org,array['owner','admin','supervisor']) and sv_private.can_read_site(p_org,p_site)
 and exists(select 1 from public.organizations o where o.id=p_org and o.status='active')
 and exists(select 1 from public.sites s where s.organization_id=p_org and s.id=p_site)
 and exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='emergencies' and m.enabled)
$$;
create function sv_private.lock_emergency_manager(p_org uuid,p_site uuid) returns void language plpgsql set search_path='' as $$
begin
 perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() and m.status='active' and m.role in ('owner','admin') for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organizations o where o.id=p_org and o.status='active' for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='emergencies' and m.enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.sites s where s.organization_id=p_org and s.id=p_site for share;
 if not found or sv_private.emergency_coordination_point_access(p_org,p_site) is not true then raise exception 'Forbidden' using errcode='42501';end if;
end $$;
create function public.register_emergency_coordination_point(p_org uuid,p_site uuid,p_post uuid,p_request uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare r sv_private.emergency_coordination_points%rowtype;
begin
 perform sv_private.lock_emergency_manager(p_org,p_site);
 if p_post is null or p_request is null then raise exception 'Invalid coordination point' using errcode='22023';end if;
 perform 1 from public.posts p where p.organization_id=p_org and p.site_id=p_site and p.id=p_post for no key update;
 if not found then raise exception 'Forbidden post' using errcode='42501';end if;
 select * into r from sv_private.emergency_coordination_points x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 if not found then
  insert into sv_private.emergency_coordination_points(organization_id,site_id,post_id,created_by,request_id)
  values(p_org,p_site,p_post,auth.uid(),p_request) on conflict(organization_id,created_by,request_id) do nothing returning * into r;
  if found then
   insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
   values(p_org,'tenant',auth.uid(),'register','emergency_coordination_point',r.id::text,jsonb_build_object('site_id',p_site,'post_id',p_post));
   return r.id;
  end if;
  select * into r from sv_private.emergency_coordination_points x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 end if;
 if not found or (r.site_id,r.post_id) is distinct from (p_site,p_post) then raise exception 'Request conflict' using errcode='23505';end if;
 return r.id;
end $$;
create function public.retire_emergency_coordination_point(p_org uuid,p_site uuid,p_point uuid) returns void
language plpgsql security definer set search_path='' as $$
declare r sv_private.emergency_coordination_points%rowtype;
begin
 perform sv_private.lock_emergency_manager(p_org,p_site);
 select * into r from sv_private.emergency_coordination_points x where x.organization_id=p_org and x.site_id=p_site and x.id=p_point for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if r.retired_at is not null then return;end if;
 update sv_private.emergency_coordination_points set retired_at=greatest(clock_timestamp(),r.created_at),retired_by=auth.uid() where id=r.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'retire','emergency_coordination_point',r.id::text,jsonb_build_object('site_id',p_site,'post_id',r.post_id));
end $$;
create function public.list_emergency_coordination_points(p_org uuid,p_site uuid,p_after uuid,p_state text)
returns table(point_id uuid,post_id uuid,post_name text,created_at timestamptz,retired_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if sv_private.emergency_coordination_point_access(p_org,p_site) is not true then raise exception 'Forbidden' using errcode='42501';end if;
 if p_state is null or p_state not in ('all','active','retired') then raise exception 'Invalid filters' using errcode='22023';end if;
 return query select x.id,x.post_id,p.name,x.created_at,x.retired_at
 from sv_private.emergency_coordination_points x join public.posts p on (p.organization_id,p.site_id,p.id)=(x.organization_id,x.site_id,x.post_id)
 where x.organization_id=p_org and x.site_id=p_site and (p_after is null or x.id>p_after)
 and (p_state='all' or (p_state='active' and x.retired_at is null) or (p_state='retired' and x.retired_at is not null)) order by x.id limit 51;
end $$;
revoke all on function sv_private.seed_emergencies_module(),sv_private.guard_emergency_coordination_point(),sv_private.emergency_coordination_point_access(uuid,uuid),sv_private.lock_emergency_manager(uuid,uuid),public.register_emergency_coordination_point(uuid,uuid,uuid,uuid),public.retire_emergency_coordination_point(uuid,uuid,uuid),public.list_emergency_coordination_points(uuid,uuid,uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.register_emergency_coordination_point(uuid,uuid,uuid,uuid),public.retire_emergency_coordination_point(uuid,uuid,uuid),public.list_emergency_coordination_points(uuid,uuid,uuid,text) to authenticated;
commit;
