-- F18.01: opt-in reference catalog, not inventory or movement authorization.
begin;
alter table public.organization_modules drop constraint organization_modules_module_key_check;
alter table public.organization_modules add constraint organization_modules_module_key_check
 check(module_key in ('visitors','monitoring','client_portal','equipment','supervision','forms','preregistration','vehicles','panic_drills','communication','automation','integrations','indicators','asset_goods'));
insert into public.organization_modules(organization_id,module_key,enabled)
 select id,'asset_goods',false from public.organizations on conflict do nothing;
create function sv_private.seed_asset_goods_module() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.organization_modules(organization_id,module_key,enabled) values(new.id,'asset_goods',false) on conflict do nothing;
 return new;
end $$;
create trigger organization_asset_goods_module after insert on public.organizations for each row execute function sv_private.seed_asset_goods_module();
create table sv_private.goods_catalog(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,
 item_code text not null check(item_code ~ '^[A-Z0-9][A-Z0-9-]{0,31}$'),
 item_label text not null check(char_length(item_label) between 1 and 80 and item_label=btrim(item_label) and item_label ~ '^[A-Za-z0-9ÁÉÍÓÚÜÑáéíóúüñ .,_()/+-]+$' and item_label ~ '[A-Za-z0-9ÁÉÍÓÚÜÑáéíóúüñ]'),
 item_kind text not null check(item_kind in ('asset','merchandise')),
 unit text not null check(unit in ('piece','box','pallet') and (item_kind<>'asset' or unit='piece')),
 created_at timestamptz not null default clock_timestamp() check(isfinite(created_at)),created_by uuid not null,request_id uuid not null,
 retired_at timestamptz,retired_by uuid,
 unique(organization_id,site_id,item_code),unique(organization_id,created_by,request_id),unique(organization_id,site_id,id),
 foreign key(organization_id,site_id) references public.sites(organization_id,id),
 check((retired_at is null)=(retired_by is null)),check(retired_at is null or (isfinite(retired_at) and retired_at>=created_at))
);
alter table sv_private.goods_catalog enable row level security;
revoke all on sv_private.goods_catalog from public,anon,authenticated,service_role;
create function sv_private.guard_goods_catalog() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then raise exception 'Immutable catalog entry' using errcode='55000';end if;
 if (new.id,new.organization_id,new.site_id,new.item_code,new.item_label,new.item_kind,new.unit,new.created_at,new.created_by,new.request_id)
 is distinct from (old.id,old.organization_id,old.site_id,old.item_code,old.item_label,old.item_kind,old.unit,old.created_at,old.created_by,old.request_id)
 or old.retired_at is not null or new.retired_at is null or new.retired_by is null then raise exception 'Immutable catalog entry' using errcode='55000';end if;
 return new;
end $$;
create trigger goods_catalog_immutable before update or delete on sv_private.goods_catalog for each row execute function sv_private.guard_goods_catalog();
create function sv_private.goods_catalog_access(p_org uuid,p_site uuid) returns boolean language sql stable set search_path='' as $$
 select sv_private.has_role(p_org,array['owner','admin','supervisor']) and sv_private.can_read_site(p_org,p_site)
 and exists(select 1 from public.organizations o where o.id=p_org and o.status='active')
 and exists(select 1 from public.sites s where s.organization_id=p_org and s.id=p_site)
 and exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='asset_goods' and m.enabled)
$$;
create function sv_private.lock_goods_catalog_manager(p_org uuid,p_site uuid) returns void language plpgsql set search_path='' as $$
begin
 perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() and m.status='active' and m.role in ('owner','admin') for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organizations o where o.id=p_org and o.status='active' for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='asset_goods' and m.enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.sites s where s.organization_id=p_org and s.id=p_site for share;
 if not found or sv_private.goods_catalog_access(p_org,p_site) is not true then raise exception 'Forbidden' using errcode='42501';end if;
end $$;
create function public.register_goods_item(p_org uuid,p_site uuid,p_request uuid,p_code text,p_label text,p_kind text,p_unit text) returns uuid
language plpgsql security definer set search_path='' as $$
declare r sv_private.goods_catalog%rowtype;v_code text:=upper(btrim(p_code));v_label text:=btrim(p_label);
begin
 perform sv_private.lock_goods_catalog_manager(p_org,p_site);
 if p_request is null or p_code is null or char_length(p_code)>64 or btrim(p_code)!~'^[A-Za-z0-9][A-Za-z0-9-]{0,31}$'
 or p_label is null or char_length(p_label)>100 or char_length(v_label) not between 1 and 80 or v_label!~'^[A-Za-z0-9ÁÉÍÓÚÜÑáéíóúüñ .,_()/+-]+$' or v_label!~'[A-Za-z0-9ÁÉÍÓÚÜÑáéíóúüñ]'
 or p_kind is null or p_kind not in ('asset','merchandise') or p_unit is null or p_unit not in ('piece','box','pallet') or (p_kind='asset' and p_unit<>'piece')
 then raise exception 'Invalid catalog entry' using errcode='22023';end if;
 select * into r from sv_private.goods_catalog x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 if not found then
  insert into sv_private.goods_catalog(organization_id,site_id,item_code,item_label,item_kind,unit,created_by,request_id)
  values(p_org,p_site,v_code,v_label,p_kind,p_unit,auth.uid(),p_request)
  on conflict(organization_id,created_by,request_id) do nothing returning * into r;
  if found then
   insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
   values(p_org,'tenant',auth.uid(),'register','goods_item',r.id::text,jsonb_build_object('site_id',p_site,'kind',p_kind,'unit',p_unit));
   return r.id;
  end if;
  select * into r from sv_private.goods_catalog x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
  if not found then raise exception 'Request conflict' using errcode='23505';end if;
 end if;
 if (r.site_id,r.item_code,r.item_label,r.item_kind,r.unit) is distinct from (p_site,v_code,v_label,p_kind,p_unit) then raise exception 'Request conflict' using errcode='23505';end if;
 return r.id;
end $$;
create function public.retire_goods_item(p_org uuid,p_site uuid,p_item uuid) returns void
language plpgsql security definer set search_path='' as $$
declare r sv_private.goods_catalog%rowtype;
begin
 perform sv_private.lock_goods_catalog_manager(p_org,p_site);
 select * into r from sv_private.goods_catalog x where x.organization_id=p_org and x.site_id=p_site and x.id=p_item for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if r.retired_at is not null then return;end if;
 update sv_private.goods_catalog set retired_at=greatest(clock_timestamp(),r.created_at),retired_by=auth.uid() where id=r.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'retire','goods_item',r.id::text,jsonb_build_object('site_id',p_site,'kind',r.item_kind,'unit',r.unit));
end $$;
create function public.list_goods_items(p_org uuid,p_site uuid,p_after text,p_state text,p_kind text)
returns table(item_id uuid,item_code text,item_label text,item_kind text,unit text,created_at timestamptz,retired_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if sv_private.goods_catalog_access(p_org,p_site) is not true then raise exception 'Forbidden' using errcode='42501';end if;
 if (p_after is not null and p_after!~'^[A-Z0-9][A-Z0-9-]{0,31}$') or p_state is null or p_state not in ('all','active','retired')
 or (p_kind is not null and p_kind not in ('asset','merchandise')) then raise exception 'Invalid filters' using errcode='22023';end if;
 return query select x.id,x.item_code,x.item_label,x.item_kind,x.unit,x.created_at,x.retired_at from sv_private.goods_catalog x
 where x.organization_id=p_org and x.site_id=p_site and (p_after is null or x.item_code>p_after)
 and (p_state='all' or (p_state='active' and x.retired_at is null) or (p_state='retired' and x.retired_at is not null))
 and (p_kind is null or x.item_kind=p_kind) order by x.item_code limit 51;
end $$;
revoke all on function sv_private.seed_asset_goods_module(),sv_private.guard_goods_catalog(),sv_private.goods_catalog_access(uuid,uuid),sv_private.lock_goods_catalog_manager(uuid,uuid),public.register_goods_item(uuid,uuid,uuid,text,text,text,text),public.retire_goods_item(uuid,uuid,uuid),public.list_goods_items(uuid,uuid,text,text,text) from public,anon,authenticated,service_role;
grant execute on function public.register_goods_item(uuid,uuid,uuid,text,text,text,text),public.retire_goods_item(uuid,uuid,uuid),public.list_goods_items(uuid,uuid,text,text,text) to authenticated;
commit;
