-- F14.01: opt-in internal channel catalog; no messaging or external delivery.
begin;
alter table public.organization_modules drop constraint organization_modules_module_key_check;
alter table public.organization_modules add constraint organization_modules_module_key_check
 check(module_key in ('visitors','monitoring','client_portal','equipment','supervision','forms','preregistration','vehicles','panic_drills','communication'));
insert into public.organization_modules(organization_id,module_key,enabled)
 select id,'communication',false from public.organizations on conflict do nothing;
create function sv_private.seed_communication_module() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.organization_modules(organization_id,module_key,enabled) values(new.id,'communication',false) on conflict do nothing;
 return new;
end $$;
create trigger organization_communication_module after insert on public.organizations for each row execute function sv_private.seed_communication_module();

create table sv_private.communication_channels(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,
 channel_code text not null check(channel_code ~ '^[A-Z0-9][A-Z0-9-]{0,31}$'),
 channel_kind text not null check(channel_kind in ('operations','handover','announcements')),
 created_at timestamptz not null default clock_timestamp() check(isfinite(created_at)),created_by uuid not null,request_id uuid not null,
 archived_at timestamptz,archived_by uuid,
 unique(organization_id,site_id,channel_code),unique(organization_id,created_by,request_id),unique(organization_id,site_id,id),
 foreign key(organization_id,site_id) references public.sites(organization_id,id),
 check((archived_at is null)=(archived_by is null)),check(archived_at is null or (isfinite(archived_at) and archived_at>=created_at))
);
alter table sv_private.communication_channels enable row level security;
revoke all on sv_private.communication_channels from public,anon,authenticated,service_role;
create function sv_private.guard_communication_channel() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then raise exception 'Immutable channel' using errcode='55000';end if;
 if (new.id,new.organization_id,new.site_id,new.channel_code,new.channel_kind,new.created_at,new.created_by,new.request_id)
 is distinct from (old.id,old.organization_id,old.site_id,old.channel_code,old.channel_kind,old.created_at,old.created_by,old.request_id)
 or old.archived_at is not null or new.archived_at is null or new.archived_by is null then raise exception 'Immutable channel' using errcode='55000';end if;
 return new;
end $$;
create trigger communication_channel_immutable before update or delete on sv_private.communication_channels for each row execute function sv_private.guard_communication_channel();

create function sv_private.communication_channel_access(p_org uuid,p_site uuid) returns boolean language sql stable set search_path='' as $$
 select sv_private.has_role(p_org,array['owner','admin','supervisor','monitor','guard']) and sv_private.can_read_site(p_org,p_site)
 and exists(select 1 from public.organizations o where o.id=p_org and o.status='active')
 and exists(select 1 from public.sites s where s.organization_id=p_org and s.id=p_site)
 and exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='communication' and m.enabled)
$$;
create function sv_private.lock_communication_manager(p_org uuid,p_site uuid) returns void language plpgsql set search_path='' as $$
begin
 perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() and m.status='active' and m.role in ('owner','admin') for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organizations o where o.id=p_org and o.status='active' for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='communication' and m.enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.sites s where s.organization_id=p_org and s.id=p_site for share;
 if not found or not sv_private.communication_channel_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
end $$;
create function public.create_communication_channel(p_org uuid,p_site uuid,p_request uuid,p_code text,p_kind text) returns uuid
language plpgsql security definer set search_path='' as $$
declare r sv_private.communication_channels%rowtype;v_code text:=upper(btrim(p_code));
begin
 perform sv_private.lock_communication_manager(p_org,p_site);
 if p_request is null or p_code is null or char_length(p_code)>64 or btrim(p_code) !~ '^[A-Za-z0-9][A-Za-z0-9-]{0,31}$'
 or p_kind is null or p_kind not in ('operations','handover','announcements') then raise exception 'Invalid channel' using errcode='22023';end if;
 select * into r from sv_private.communication_channels x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 if not found then
  insert into sv_private.communication_channels(organization_id,site_id,channel_code,channel_kind,created_by,request_id)
  values(p_org,p_site,v_code,p_kind,auth.uid(),p_request)
  on conflict(organization_id,created_by,request_id) do nothing returning * into r;
  if found then
   insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
   values(p_org,'tenant',auth.uid(),'create','communication_channel',r.id::text,jsonb_build_object('site_id',p_site,'kind',p_kind));
   return r.id;
  end if;
  select * into r from sv_private.communication_channels x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
  if not found then raise exception 'Request conflict' using errcode='23505';end if;
 end if;
 if (r.site_id,r.channel_code,r.channel_kind) is distinct from (p_site,v_code,p_kind) then raise exception 'Request conflict' using errcode='23505';end if;
 return r.id;
end $$;
create function public.archive_communication_channel(p_org uuid,p_site uuid,p_channel uuid) returns void
language plpgsql security definer set search_path='' as $$
declare r sv_private.communication_channels%rowtype;
begin
 perform sv_private.lock_communication_manager(p_org,p_site);
 select * into r from sv_private.communication_channels x where x.organization_id=p_org and x.site_id=p_site and x.id=p_channel for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if r.archived_at is not null then return;end if;
 update sv_private.communication_channels set archived_at=clock_timestamp(),archived_by=auth.uid() where id=r.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'archive','communication_channel',r.id::text,jsonb_build_object('site_id',p_site));
end $$;
create function public.list_communication_channels(p_org uuid,p_site uuid,p_after text)
returns table(channel_id uuid,channel_code text,channel_kind text,created_at timestamptz,archived_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.communication_channel_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_after is not null and p_after !~ '^[A-Z0-9][A-Z0-9-]{0,31}$' then raise exception 'Invalid cursor' using errcode='22023';end if;
 return query select c.id,c.channel_code,c.channel_kind,c.created_at,c.archived_at
 from sv_private.communication_channels c where c.organization_id=p_org and c.site_id=p_site and (p_after is null or c.channel_code>p_after)
 and (c.archived_at is null or sv_private.has_role(p_org,array['owner','admin']))
 order by c.channel_code limit 51;
end $$;
revoke all on function sv_private.seed_communication_module(),sv_private.guard_communication_channel(),sv_private.communication_channel_access(uuid,uuid),sv_private.lock_communication_manager(uuid,uuid),public.create_communication_channel(uuid,uuid,uuid,text,text),public.archive_communication_channel(uuid,uuid,uuid),public.list_communication_channels(uuid,uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.create_communication_channel(uuid,uuid,uuid,text,text),public.archive_communication_channel(uuid,uuid,uuid),public.list_communication_channels(uuid,uuid,text) to authenticated;
commit;
