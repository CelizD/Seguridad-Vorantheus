-- F11.01: bounded, scoped preregistration; not an admission authorization.
begin;
alter table public.organization_modules drop constraint organization_modules_module_key_check;
alter table public.organization_modules add constraint organization_modules_module_key_check
 check(module_key in ('visitors','monitoring','client_portal','equipment','supervision','forms','preregistration'));
insert into public.organization_modules(organization_id,module_key,enabled)
 select id,'preregistration',false from public.organizations on conflict do nothing;
create function sv_private.seed_preregistration_module() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.organization_modules(organization_id,module_key,enabled) values(new.id,'preregistration',false) on conflict do nothing;
 return new;
end $$;
create trigger organization_preregistration_module after insert on public.organizations for each row execute function sv_private.seed_preregistration_module();
create table sv_private.visitor_preregistrations(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,post_id uuid not null,
 visitor_name text not null check(char_length(visitor_name) between 1 and 120 and visitor_name=btrim(visitor_name) and visitor_name !~ '[[:cntrl:]]'),
 purpose text not null check(purpose in ('meeting','delivery','service','other')),
 starts_at timestamptz not null,ends_at timestamptz not null,time_zone text not null,
 created_by uuid not null,request_id uuid not null,created_at timestamptz not null default clock_timestamp(),
 cancelled_at timestamptz,cancelled_by uuid,
 foreign key(organization_id,site_id,post_id) references public.posts(organization_id,site_id,id),
 unique(organization_id,created_by,request_id),unique(organization_id,site_id,post_id,id),
 check(isfinite(starts_at) and isfinite(ends_at) and ends_at>starts_at and ends_at<=starts_at+interval '24 hours'),
 check((cancelled_at is null)=(cancelled_by is null))
);
create index preregistrations_by_site on sv_private.visitor_preregistrations(organization_id,site_id,starts_at,id);
alter table sv_private.visitor_preregistrations enable row level security;
revoke all on sv_private.visitor_preregistrations from public,anon,authenticated,service_role;
create function sv_private.guard_preregistration() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then raise exception 'Immutable preregistration' using errcode='55000';end if;
 if (new.id,new.organization_id,new.site_id,new.post_id,new.visitor_name,new.purpose,new.starts_at,new.ends_at,new.time_zone,new.created_by,new.request_id,new.created_at)
 is distinct from (old.id,old.organization_id,old.site_id,old.post_id,old.visitor_name,old.purpose,old.starts_at,old.ends_at,old.time_zone,old.created_by,old.request_id,old.created_at)
 or old.cancelled_at is not null or new.cancelled_at is null or new.cancelled_by is null then raise exception 'Immutable preregistration' using errcode='55000';end if;
 return new;
end $$;
create trigger preregistration_immutable before update or delete on sv_private.visitor_preregistrations for each row execute function sv_private.guard_preregistration();

create function sv_private.preregistration_access(p_org uuid,p_site uuid) returns boolean language sql stable set search_path='' as $$
 select sv_private.has_role(p_org,array['owner','admin','supervisor']) and sv_private.can_read_site(p_org,p_site)
 and exists(select 1 from public.organizations o where o.id=p_org and o.status='active')
 and exists(select 1 from public.sites s where s.organization_id=p_org and s.id=p_site)
 and exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='preregistration' and m.enabled)
$$;
create function sv_private.lock_preregistration_manager(p_org uuid,p_site uuid) returns void language plpgsql set search_path='' as $$
begin
 perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() and m.status='active' and m.role in ('owner','admin') for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organizations o where o.id=p_org and o.status='active' for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='preregistration' and m.enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.sites s where s.organization_id=p_org and s.id=p_site for share;
 if not found or not sv_private.preregistration_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
end $$;
create function public.create_visitor_preregistration(p_org uuid,p_site uuid,p_post uuid,p_request uuid,p_name text,p_purpose text,p_start timestamp,p_end timestamp,p_zone text) returns uuid
language plpgsql security definer set search_path='' as $$
declare r sv_private.visitor_preregistrations%rowtype;v_name text:=btrim(p_name);v_start timestamptz;v_end timestamptz;v_now timestamptz;
begin
 perform sv_private.lock_preregistration_manager(p_org,p_site);
 perform 1 from public.posts p where p.organization_id=p_org and p.site_id=p_site and p.id=p_post for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if p_request is null or v_name is null or char_length(v_name) not between 1 and 120 or v_name ~ '[[:cntrl:]]' or p_purpose is null or p_purpose not in ('meeting','delivery','service','other') then raise exception 'Invalid visitor' using errcode='22023';end if;
 v_start:=sv_private.shift_instant(p_start,p_zone);v_end:=sv_private.shift_instant(p_end,p_zone);
 if v_end<=v_start or v_end>v_start+interval '24 hours' then raise exception 'Invalid window' using errcode='22023';end if;
 select * into r from sv_private.visitor_preregistrations x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 if found then
  if (r.site_id,r.post_id,r.visitor_name,r.purpose,r.starts_at,r.ends_at,r.time_zone) is distinct from (p_site,p_post,v_name,p_purpose,v_start,v_end,p_zone) then raise exception 'Request conflict' using errcode='23505';end if;
  return r.id;
 end if;
 v_now:=clock_timestamp();
 if v_start<v_now-interval '15 minutes' or v_end<=v_now or v_start>v_now+interval '90 days' or v_end>v_now+interval '91 days' then raise exception 'Invalid window' using errcode='22023';end if;
 insert into sv_private.visitor_preregistrations(organization_id,site_id,post_id,visitor_name,purpose,starts_at,ends_at,time_zone,created_by,request_id)
 values(p_org,p_site,p_post,v_name,p_purpose,v_start,v_end,p_zone,auth.uid(),p_request)
 on conflict(organization_id,created_by,request_id) do nothing returning * into r;
 if found then
  insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
  values(p_org,'tenant',auth.uid(),'create','visitor_preregistration',r.id::text,jsonb_build_object('site_id',p_site,'post_id',p_post));
 else
  select * into r from sv_private.visitor_preregistrations x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
  if not found or (r.site_id,r.post_id,r.visitor_name,r.purpose,r.starts_at,r.ends_at,r.time_zone) is distinct from (p_site,p_post,v_name,p_purpose,v_start,v_end,p_zone) then raise exception 'Request conflict' using errcode='23505';end if;
 end if;
 return r.id;
end $$;
create function public.cancel_visitor_preregistration(p_org uuid,p_site uuid,p_preregistration uuid) returns void
language plpgsql security definer set search_path='' as $$
declare r sv_private.visitor_preregistrations%rowtype;
begin
 perform sv_private.lock_preregistration_manager(p_org,p_site);
 select * into r from sv_private.visitor_preregistrations x where x.organization_id=p_org and x.site_id=p_site and x.id=p_preregistration for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if r.cancelled_at is not null then return;end if;
 if r.ends_at<=clock_timestamp() then raise exception 'Window expired' using errcode='55000';end if;
 update sv_private.visitor_preregistrations x set cancelled_at=clock_timestamp(),cancelled_by=auth.uid() where x.id=r.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'cancel','visitor_preregistration',r.id::text,jsonb_build_object('site_id',p_site,'post_id',r.post_id));
end $$;
create function public.list_visitor_preregistrations(p_org uuid,p_site uuid,p_state text,p_after uuid)
returns table(preregistration_id uuid,visitor_name text,purpose text,post_name text,starts_at timestamptz,ends_at timestamptz,time_zone text,state text,created_at timestamptz,cancelled_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
declare cursor_at timestamptz;
begin
 if not sv_private.preregistration_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_state is null or p_state not in ('all','planned','active','expired','cancelled') then raise exception 'Invalid filter' using errcode='22023';end if;
 if p_after is not null then
  select x.starts_at into cursor_at from sv_private.visitor_preregistrations x where x.organization_id=p_org and x.site_id=p_site and x.id=p_after;
  if not found then raise exception 'Invalid cursor' using errcode='22023';end if;
 end if;
 return query select x.id,x.visitor_name,x.purpose,p.name,x.starts_at,x.ends_at,x.time_zone,s.state,x.created_at,x.cancelled_at
 from sv_private.visitor_preregistrations x join public.posts p on p.organization_id=x.organization_id and p.site_id=x.site_id and p.id=x.post_id
 cross join lateral(select case when x.cancelled_at is not null then 'cancelled' when statement_timestamp()>=x.ends_at then 'expired' when statement_timestamp()>=x.starts_at then 'active' else 'planned' end as state) s
 where x.organization_id=p_org and x.site_id=p_site and (p_state='all' or s.state=p_state)
 and (p_after is null or (x.starts_at,x.id)>(cursor_at,p_after)) order by x.starts_at,x.id limit 100;
end $$;
revoke all on function sv_private.seed_preregistration_module(),sv_private.guard_preregistration(),sv_private.preregistration_access(uuid,uuid),sv_private.lock_preregistration_manager(uuid,uuid),
 public.create_visitor_preregistration(uuid,uuid,uuid,uuid,text,text,timestamp,timestamp,text),public.cancel_visitor_preregistration(uuid,uuid,uuid),public.list_visitor_preregistrations(uuid,uuid,text,uuid)
 from public,anon,authenticated,service_role;
grant execute on function public.create_visitor_preregistration(uuid,uuid,uuid,uuid,text,text,timestamp,timestamp,text),public.cancel_visitor_preregistration(uuid,uuid,uuid),public.list_visitor_preregistrations(uuid,uuid,text,uuid) to authenticated;
commit;
