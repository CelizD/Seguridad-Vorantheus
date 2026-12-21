-- F09.01: immutable site supervision reports, opt-in, online only.
begin;
alter table public.organization_modules drop constraint organization_modules_module_key_check;
alter table public.organization_modules add constraint organization_modules_module_key_check
 check(module_key in ('visitors','monitoring','client_portal','equipment','supervision'));
insert into public.organization_modules(organization_id,module_key,enabled)
 select id,'supervision',false from public.organizations on conflict do nothing;
create function sv_private.seed_supervision_module() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 insert into public.organization_modules(organization_id,module_key,enabled) values(new.id,'supervision',false) on conflict do nothing;
 return new;
end $$;
revoke all on function sv_private.seed_supervision_module() from public,anon,authenticated,service_role;
create trigger organization_supervision_module after insert on public.organizations
 for each row execute function sv_private.seed_supervision_module();

create table sv_private.supervision_records(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,
 request_id uuid not null,actor_user_id uuid not null,actor_role text not null check(actor_role in ('owner','admin','supervisor')),
 presence text not null check(presence in ('ok','issue','not_checked')),
 uniform text not null check(uniform in ('ok','issue','not_checked')),
 logbook text not null check(logbook in ('ok','issue','not_checked')),
 equipment text not null check(equipment in ('ok','issue','not_checked')),
 site_condition text not null check(site_condition in ('ok','issue','not_checked')),
 created_at timestamptz not null default clock_timestamp(),
 foreign key(organization_id,site_id) references public.sites(organization_id,id),
 unique(organization_id,request_id),
 check('not_checked'<>presence or 'not_checked'<>uniform or 'not_checked'<>logbook or 'not_checked'<>equipment or 'not_checked'<>site_condition)
);
create index supervision_by_site on sv_private.supervision_records(organization_id,site_id,created_at desc,id desc);
alter table sv_private.supervision_records enable row level security;
revoke all on sv_private.supervision_records from public,anon,authenticated,service_role;

create function sv_private.supervision_access(p_org uuid,p_site uuid) returns boolean
language sql stable set search_path='' as $$
 select sv_private.has_role(p_org,array['owner','admin','supervisor'])
 and sv_private.can_read_site(p_org,p_site)
 and exists(select 1 from public.organizations o where o.id=p_org and o.status='active')
 and exists(select 1 from public.sites s where s.organization_id=p_org and s.id=p_site)
 and exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='supervision' and m.enabled)
$$;
create function public.submit_supervision(p_org uuid,p_site uuid,p_request uuid,p_presence text,p_uniform text,p_logbook text,p_equipment text,p_site_condition text) returns uuid
language plpgsql security definer set search_path='' as $$
declare v_role text;v_id uuid;r sv_private.supervision_records%rowtype;
begin
 select m.role into v_role from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() and m.status='active' for share;
 perform 1 from public.organizations o where o.id=p_org and o.status='active' for share;
 if not found or v_role is null or v_role not in ('owner','admin','supervisor') then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='supervision' and m.enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.sites s where s.organization_id=p_org and s.id=p_site for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if v_role='supervisor' then
  perform 1 from public.site_assignments a where a.organization_id=p_org and a.site_id=p_site and a.user_id=auth.uid() for share;
  if not found then raise exception 'Forbidden' using errcode='42501';end if;
 end if;
 if not sv_private.supervision_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_request is null or exists(select 1 from unnest(array[p_presence,p_uniform,p_logbook,p_equipment,p_site_condition]) x where x is null or x not in ('ok','issue','not_checked'))
 or array[p_presence,p_uniform,p_logbook,p_equipment,p_site_condition]=array['not_checked','not_checked','not_checked','not_checked','not_checked']
 then raise exception 'Invalid checklist' using errcode='22023';end if;
 insert into sv_private.supervision_records(organization_id,site_id,request_id,actor_user_id,actor_role,presence,uniform,logbook,equipment,site_condition)
 values(p_org,p_site,p_request,auth.uid(),v_role,p_presence,p_uniform,p_logbook,p_equipment,p_site_condition)
 on conflict(organization_id,request_id) do nothing returning id into v_id;
 if v_id is null then
  select * into r from sv_private.supervision_records s where s.organization_id=p_org and s.request_id=p_request;
  if (r.site_id,r.actor_user_id,r.presence,r.uniform,r.logbook,r.equipment,r.site_condition) is not distinct from
     (p_site,auth.uid(),p_presence,p_uniform,p_logbook,p_equipment,p_site_condition) then return r.id;end if;
  raise exception 'Request already used' using errcode='22023';
 end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'submit','supervision_record',v_id::text,jsonb_build_object('site_id',p_site));
 return v_id;
end $$;
create function public.list_supervisions(p_org uuid,p_site uuid,p_after uuid)
returns table(supervision_id uuid,created_at timestamptz,actor_user_id uuid,actor_role text,presence text,uniform text,logbook text,equipment text,site_condition text)
language plpgsql stable security definer set search_path='' as $$
declare cursor_at timestamptz;
begin
 if not sv_private.supervision_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_after is not null then
  select s.created_at into cursor_at from sv_private.supervision_records s where s.organization_id=p_org and s.site_id=p_site and s.id=p_after;
  if not found then raise exception 'Invalid cursor' using errcode='22023';end if;
 end if;
 return query select s.id,s.created_at,s.actor_user_id,s.actor_role,s.presence,s.uniform,s.logbook,s.equipment,s.site_condition
 from sv_private.supervision_records s where s.organization_id=p_org and s.site_id=p_site
 and (p_after is null or (s.created_at,s.id)<(cursor_at,p_after))
 order by s.created_at desc,s.id desc limit 100;
end $$;
revoke all on function sv_private.supervision_access(uuid,uuid),public.submit_supervision(uuid,uuid,uuid,text,text,text,text,text),public.list_supervisions(uuid,uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.submit_supervision(uuid,uuid,uuid,text,text,text,text,text),public.list_supervisions(uuid,uuid,uuid) to authenticated;
commit;
