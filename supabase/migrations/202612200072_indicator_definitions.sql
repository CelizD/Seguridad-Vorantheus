-- F17.01: opt-in, read-only indicator definitions; no operational values.
begin;
alter table public.organization_modules drop constraint organization_modules_module_key_check;
alter table public.organization_modules add constraint organization_modules_module_key_check
 check(module_key in ('visitors','monitoring','client_portal','equipment','supervision','forms','preregistration','vehicles','panic_drills','communication','automation','integrations','indicators'));
insert into public.organization_modules(organization_id,module_key,enabled)
 select id,'indicators',false from public.organizations on conflict do nothing;
create function sv_private.seed_indicators_module() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.organization_modules(organization_id,module_key,enabled) values(new.id,'indicators',false) on conflict do nothing;
 return new;
end $$;
create trigger organization_indicators_module after insert on public.organizations for each row execute function sv_private.seed_indicators_module();
create function public.list_indicator_definitions(p_org uuid,p_site uuid)
returns table(metric_key text,definition_version integer,source_module text,unit text,temporal_kind text,source_enabled boolean)
language plpgsql stable security definer set search_path='' as $$
begin
 if sv_private.has_role(p_org,array['owner','admin']) is not true or sv_private.can_read_site(p_org,p_site) is not true
 or not exists(select 1 from public.organizations o where o.id=p_org and o.status='active')
 or not exists(select 1 from public.sites s where s.organization_id=p_org and s.id=p_site)
 or not exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='indicators' and m.enabled)
 then raise exception 'Forbidden' using errcode='42501';end if;
 return query select d.key,1,d.source,d.unit,d.kind,
 exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key=d.source and m.enabled)
 from (values ('patrol_completion_pct','monitoring','percent','period'),
 ('coverage_gap_posts','monitoring','count','snapshot'),
 ('maintenance_open_count','equipment','count','snapshot')) as d(key,source,unit,kind)
 order by d.key;
end $$;
revoke all on function sv_private.seed_indicators_module(),public.list_indicator_definitions(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.list_indicator_definitions(uuid,uuid) to authenticated;
commit;
