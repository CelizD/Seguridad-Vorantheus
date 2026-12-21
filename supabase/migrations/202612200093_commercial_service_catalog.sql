-- F22.01: optional internal commercial references only; no prices, contracts, payments or fiscal data.
begin;
alter table public.organization_modules drop constraint organization_modules_module_key_check;
alter table public.organization_modules add constraint organization_modules_module_key_check
 check(module_key in ('visitors','monitoring','client_portal','equipment','supervision','forms','preregistration','vehicles','panic_drills','communication','automation','integrations','indicators','asset_goods','parcels','emergencies','prepayroll','commercial'));
insert into public.organization_modules(organization_id,module_key,enabled)
 select id,'commercial',false from public.organizations on conflict do nothing;
create function sv_private.seed_commercial_module() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.organization_modules(organization_id,module_key,enabled) values(new.id,'commercial',false) on conflict do nothing;
 return new;
end $$;
create trigger organization_commercial_module after insert on public.organizations for each row execute function sv_private.seed_commercial_module();


create table sv_private.commercial_service_references(
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null,client_id uuid not null,
 service_code text not null check(char_length(service_code) between 2 and 32 and service_code collate "C" ~ '^[A-Z0-9][A-Z0-9_-]{1,31}$'),
 service_kind text not null check(service_kind in ('guarding','patrol','supervision','monitoring','other')),
 created_at timestamptz not null default clock_timestamp() check(isfinite(created_at)),
 created_by uuid not null,request_id uuid not null,
 retired_at timestamptz,retired_by uuid,
 unique(organization_id,id),unique(organization_id,created_by,request_id),
 unique(organization_id,client_id,service_code),
 foreign key(organization_id,client_id) references public.clients(organization_id,id),
 check((retired_at is null)=(retired_by is null)),
 check(retired_at is null or (isfinite(retired_at) and retired_at>=created_at))
);
create index commercial_reference_client_cursor on sv_private.commercial_service_references(organization_id,client_id,id);
alter table sv_private.commercial_service_references enable row level security;
revoke all on sv_private.commercial_service_references from public,anon,authenticated,service_role;

create function sv_private.guard_commercial_service_reference() returns trigger
language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then raise exception 'Immutable commercial reference' using errcode='55000';end if;
 if (new.id,new.organization_id,new.client_id,new.service_code,new.service_kind,new.created_at,new.created_by,new.request_id)
 is distinct from (old.id,old.organization_id,old.client_id,old.service_code,old.service_kind,old.created_at,old.created_by,old.request_id)
 or old.retired_at is not null or new.retired_at is null or new.retired_by is null
 or new.retired_by is distinct from auth.uid() then raise exception 'Immutable commercial reference' using errcode='55000';end if;
 return new;
end $$;
create trigger commercial_service_reference_immutable before update or delete on sv_private.commercial_service_references
for each row execute function sv_private.guard_commercial_service_reference();

create function sv_private.commercial_access(p_org uuid,p_client uuid) returns boolean
language sql stable set search_path='' as $$
 select sv_private.has_role(p_org,array['owner','admin'])
 and exists(select 1 from public.organizations o where o.id=p_org and o.status='active')
 and exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='commercial' and m.enabled)
 and exists(select 1 from public.clients c where c.organization_id=p_org and c.id=p_client)
$$;
create function sv_private.lock_commercial_manager(p_org uuid,p_client uuid) returns void
language plpgsql set search_path='' as $$
begin
 perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() and m.status='active' and m.role in ('owner','admin') for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organizations o where o.id=p_org and o.status='active' for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='commercial' and m.enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.clients c where c.organization_id=p_org and c.id=p_client for key share;
 if not found or sv_private.commercial_access(p_org,p_client) is not true then raise exception 'Forbidden' using errcode='42501';end if;
end $$;

create function public.register_commercial_service_reference(p_org uuid,p_client uuid,p_code text,p_kind text,p_request uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare r sv_private.commercial_service_references%rowtype;
begin
 perform sv_private.lock_commercial_manager(p_org,p_client);
 if p_code is null or char_length(p_code) not between 2 and 32 or p_code collate "C" !~ '^[A-Z0-9][A-Z0-9_-]{1,31}$'
 or p_kind is null or p_kind not in ('guarding','patrol','supervision','monitoring','other') or p_request is null then
  raise exception 'Invalid commercial reference' using errcode='22023';
 end if;
 select * into r from sv_private.commercial_service_references x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 if not found then
  insert into sv_private.commercial_service_references(organization_id,client_id,service_code,service_kind,created_by,request_id)
  values(p_org,p_client,p_code,p_kind,auth.uid(),p_request)
  -- Both the request key and permanent business code can collide concurrently.
  -- Re-read the receipt and return a uniform conflict, not raw unique-key details.
  on conflict do nothing returning * into r;
  if found then
   insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
   values(p_org,'tenant',auth.uid(),'register','commercial_service_reference',r.id::text,jsonb_build_object('sandbox_only',true));
   return r.id;
  end if;
  select * into r from sv_private.commercial_service_references x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 end if;
 if not found or (r.client_id,r.service_code,r.service_kind) is distinct from (p_client,p_code,p_kind) then
  raise exception 'Request conflict' using errcode='23505';
 end if;
 return r.id;
end $$;
create function public.retire_commercial_service_reference(p_org uuid,p_client uuid,p_reference uuid) returns void
language plpgsql security definer set search_path='' as $$
declare r sv_private.commercial_service_references%rowtype;
begin
 perform sv_private.lock_commercial_manager(p_org,p_client);
 select * into r from sv_private.commercial_service_references x where x.organization_id=p_org and x.client_id=p_client and x.id=p_reference for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if r.retired_at is not null then return;end if;
 update sv_private.commercial_service_references set retired_at=greatest(clock_timestamp(),r.created_at),retired_by=auth.uid() where id=r.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'retire','commercial_service_reference',r.id::text,jsonb_build_object('sandbox_only',true));
end $$;
create function public.list_commercial_service_references(p_org uuid,p_client uuid,p_after uuid,p_state text)
returns table(reference_id uuid,service_code text,service_kind text,created_at timestamptz,retired_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if sv_private.commercial_access(p_org,p_client) is not true then raise exception 'Forbidden' using errcode='42501';end if;
 if p_state is null or p_state not in ('all','active','retired') then raise exception 'Invalid filters' using errcode='22023';end if;
 return query select x.id,x.service_code,x.service_kind,x.created_at,x.retired_at
 from sv_private.commercial_service_references x
 where x.organization_id=p_org and x.client_id=p_client and (p_after is null or x.id>p_after)
 and (p_state='all' or (p_state='active' and x.retired_at is null) or (p_state='retired' and x.retired_at is not null))
 order by x.id limit 51;
end $$;
revoke all on function sv_private.seed_commercial_module(),sv_private.guard_commercial_service_reference(),sv_private.commercial_access(uuid,uuid),sv_private.lock_commercial_manager(uuid,uuid),
 public.register_commercial_service_reference(uuid,uuid,text,text,uuid),public.retire_commercial_service_reference(uuid,uuid,uuid),public.list_commercial_service_references(uuid,uuid,uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.register_commercial_service_reference(uuid,uuid,text,text,uuid),public.retire_commercial_service_reference(uuid,uuid,uuid),public.list_commercial_service_references(uuid,uuid,uuid,text) to authenticated;
commit;
