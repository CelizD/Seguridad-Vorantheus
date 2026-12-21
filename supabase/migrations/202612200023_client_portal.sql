-- F06.03: client relationships are independent of internal memberships.
begin;
create table sv_private.client_portal_grants (
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,
 client_id uuid not null,user_id uuid not null references auth.users(id),
 active boolean not null default true,
 created_at timestamptz not null default clock_timestamp(),changed_at timestamptz not null default clock_timestamp(),
 unique(organization_id,client_id,user_id),
 foreign key(organization_id,client_id) references public.clients(organization_id,id)
);
create index client_portal_grants_user on sv_private.client_portal_grants(user_id,id) where active;
alter table sv_private.client_portal_grants enable row level security;
revoke all on sv_private.client_portal_grants from public,anon,authenticated,service_role;
create function sv_private.audit_client_portal_grant() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if tg_op='UPDATE' and old.active is not distinct from new.active then return new;end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(new.organization_id,'tenant',auth.uid(),case when new.active then 'grant' else 'revoke' end,'client_portal_grant',new.id::text,
 jsonb_build_object('client_id',new.client_id,'active',new.active));
 return new;
end $$;
revoke all on function sv_private.audit_client_portal_grant() from public,anon,authenticated,service_role;
create trigger audit_client_portal_grant after insert or update on sv_private.client_portal_grants for each row execute function sv_private.audit_client_portal_grant();

create function public.grant_client_portal(p_org uuid,p_client uuid,p_email text) returns uuid
language plpgsql security definer set search_path='' as $$
declare v_id uuid;v_user uuid;v_count bigint;
begin
 -- Serialize against concurrent changes to the owner's membership and module.
 perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() for share;
 if not sv_private.has_role(p_org,array['owner'])
 or not exists(select 1 from public.clients c where c.organization_id=p_org and c.id=p_client)
 then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='client_portal' and m.enabled for share;
 if not found then raise exception 'Portal disabled' using errcode='42501';end if;
 if p_email is null or char_length(btrim(p_email)) not between 3 and 254 then raise exception 'Invalid account' using errcode='22023';end if;
 select count(*) into v_count from auth.users u where lower(btrim(u.email))=lower(btrim(p_email));
 if v_count<>1 then raise exception 'Account unavailable' using errcode='22023';end if;
 select u.id into v_user from auth.users u where lower(btrim(u.email))=lower(btrim(p_email)) and u.email_confirmed_at is not null;
 if not found then raise exception 'Account unavailable' using errcode='22023';end if;
 insert into sv_private.client_portal_grants(organization_id,client_id,user_id)
 values(p_org,p_client,v_user)
 on conflict(organization_id,client_id,user_id) do update set active=true,changed_at=clock_timestamp()
 where not client_portal_grants.active returning id into v_id;
 if v_id is null then select g.id into v_id from sv_private.client_portal_grants g where g.organization_id=p_org and g.client_id=p_client and g.user_id=v_user;end if;
 return v_id;
end $$;

create function public.revoke_client_portal(p_org uuid,p_client uuid,p_grant uuid) returns boolean
language plpgsql security definer set search_path='' as $$
begin
 perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() for share;
 if not sv_private.has_role(p_org,array['owner']) then raise exception 'Forbidden' using errcode='42501';end if;
 if not exists(select 1 from sv_private.client_portal_grants g where g.organization_id=p_org and g.client_id=p_client and g.id=p_grant) then raise exception 'Forbidden' using errcode='42501';end if;
 update sv_private.client_portal_grants g set active=false,changed_at=clock_timestamp()
 where g.organization_id=p_org and g.client_id=p_client and g.id=p_grant and g.active;
 return true;
end $$;

create function public.list_client_portal_grants(p_org uuid,p_client uuid,p_offset integer)
returns table(grant_id uuid,email text,active boolean,changed_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.has_role(p_org,array['owner']) or not exists(select 1 from public.clients c where c.organization_id=p_org and c.id=p_client) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_offset is null or p_offset<0 or p_offset>100000 or p_offset%50<>0 then raise exception 'Invalid offset' using errcode='22023';end if;
 return query select g.id,u.email::text,g.active,g.changed_at from sv_private.client_portal_grants g join auth.users u on u.id=g.user_id
 where g.organization_id=p_org and g.client_id=p_client order by g.changed_at desc,g.id limit 51 offset p_offset;
end $$;

create function public.my_client_portals(p_offset integer)
returns table(grant_id uuid,organization_name text,client_name text)
language plpgsql stable security definer set search_path='' as $$
begin
 if p_offset is null or p_offset<0 or p_offset>100000 or p_offset%50<>0 then raise exception 'Invalid offset' using errcode='22023';end if;
 return query select g.id,o.name,c.name from sv_private.client_portal_grants g
 join auth.users u on u.id=g.user_id
 join public.organizations o on o.id=g.organization_id
 join public.clients c on c.organization_id=g.organization_id and c.id=g.client_id
 join public.organization_modules m on m.organization_id=g.organization_id and m.module_key='client_portal' and m.enabled
 where g.user_id=auth.uid() and g.active and o.status='active' and u.email is not null and u.email_confirmed_at is not null
 order by o.name,c.name,g.id limit 51 offset p_offset;
end $$;

create function public.client_portal_overview(p_grant uuid,p_offset integer)
returns table(site_id uuid,site_name text,as_of timestamptz,posts bigint,scheduled_now bigint,confirmed_now bigint,
 completed_patrols_24h bigint,incomplete_patrols_24h bigint,open_incidents bigint,present_visitors bigint)
language plpgsql stable security definer set search_path='' as $$
declare v_org uuid;v_client uuid;v_now timestamptz:=statement_timestamp();v_visitors boolean;
begin
 select g.organization_id,g.client_id into v_org,v_client from sv_private.client_portal_grants g
 join auth.users u on u.id=g.user_id join public.organizations o on o.id=g.organization_id
 join public.organization_modules m on m.organization_id=g.organization_id and m.module_key='client_portal' and m.enabled
 where g.id=p_grant and g.user_id=auth.uid() and g.active and o.status='active' and u.email is not null and u.email_confirmed_at is not null;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if p_offset is null or p_offset<0 or p_offset>100000 or p_offset%50<>0 then raise exception 'Invalid offset' using errcode='22023';end if;
 select coalesce((select m.enabled from public.organization_modules m where m.organization_id=v_org and m.module_key='visitors'),false) into v_visitors;
 return query
 with page as(select s.id,s.name from public.sites s where s.organization_id=v_org and s.client_id=v_client order by s.name,s.id limit 51 offset p_offset)
 select s.id,s.name,v_now,
 (select count(*) from public.posts p where p.organization_id=v_org and p.site_id=s.id),
 (select count(*) from sv_private.work_shifts w where w.organization_id=v_org and w.site_id=s.id and w.cancelled_at is null and w.starts_at<=v_now and w.ends_at>v_now),
 (select count(*) from sv_private.work_shifts w where w.organization_id=v_org and w.site_id=s.id and sv_private.patrol_shift_open(w,v_now) and sv_private.personnel_active(v_org,w.user_id) and sv_private.patrol_has_assignment(w)),
 (select count(*) from sv_private.patrol_runs r where r.organization_id=v_org and r.site_id=s.id and r.started_at>=v_now-interval '24 hours' and r.started_at<=v_now and r.status='completed'),
 (select count(*) from sv_private.patrol_runs r join sv_private.work_shifts w on w.organization_id=r.organization_id and w.id=r.shift_id
 where r.organization_id=v_org and r.site_id=s.id and r.started_at>=v_now-interval '24 hours' and r.started_at<=v_now
 and (r.status='incomplete' or (r.status='in_progress' and not sv_private.patrol_shift_open(w,v_now)))),
 (select count(*) from sv_private.incidents x where x.organization_id=v_org and x.site_id=s.id and x.status in ('open','in_review')),
 case when v_visitors then (select count(*) from sv_private.visitor_visits x where x.organization_id=v_org and x.site_id=s.id and x.exited_at is null) else null end
 from page s order by s.name,s.id;
end $$;
revoke all on function public.grant_client_portal(uuid,uuid,text),public.revoke_client_portal(uuid,uuid,uuid),public.list_client_portal_grants(uuid,uuid,integer),public.my_client_portals(integer),public.client_portal_overview(uuid,integer) from public,anon,authenticated,service_role;
grant execute on function public.grant_client_portal(uuid,uuid,text),public.revoke_client_portal(uuid,uuid,uuid),public.list_client_portal_grants(uuid,uuid,integer),public.my_client_portals(integer),public.client_portal_overview(uuid,integer) to authenticated;
commit;
