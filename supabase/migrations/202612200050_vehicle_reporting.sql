-- F12.04: installation-scoped history and privacy-minimized audited exports.
begin;
create function sv_private.vehicle_movement_report(p_org uuid,p_site uuid,p_from date,p_until date,p_post uuid,p_state text,p_type text,p_usage text,p_offset integer,p_limit integer,p_identifiers boolean) returns jsonb
language plpgsql stable set search_path='' as $$
declare result jsonb;v_now timestamptz:=statement_timestamp();
begin
 if not sv_private.vehicle_catalog_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_from is null or p_until is null or not isfinite(p_from) or not isfinite(p_until) or p_from<date '2000-01-01' or p_until>date '2101-01-01' or p_until<=p_from or p_until-p_from>31
 or p_state is null or p_state not in ('all','present','departed')
 or (p_type is not null and p_type not in ('car','motorcycle','van','pickup','truck','bus','other'))
 or (p_usage is not null and p_usage not in ('company','employee','visitor','supplier','contractor','other'))
 or p_offset is null or p_offset not between 0 and 100000 or p_limit is null or p_limit not between 1 and 501 or p_identifiers is null then raise exception 'Invalid report filters' using errcode='22023';end if;
 if p_post is not null and not exists(select 1 from public.posts p where p.organization_id=p_org and p.site_id=p_site and p.id=p_post) then raise exception 'Forbidden' using errcode='42501';end if;
 with scoped as materialized (
  select m.id as movement_id,c.id as vehicle_id,c.vehicle_code,c.plate,c.country_code,c.region_code,c.vehicle_type,c.usage_type,
  m.post_id,p.name as post_name,m.entered_at,m.exited_at,m.visitor_visit_id,m.visitor_visit_id is not null as linked,m.access_validation,
  case when m.exited_at is null then 'present' else 'departed' end as state,
  greatest(0,extract(epoch from (coalesce(m.exited_at,v_now)-m.entered_at)))::bigint as duration_seconds
  from sv_private.vehicle_movements m join sv_private.vehicles c on c.organization_id=m.organization_id and c.site_id=m.site_id and c.id=m.vehicle_id
  join public.posts p on p.organization_id=m.organization_id and p.site_id=m.site_id and p.id=m.post_id
  where m.organization_id=p_org and m.site_id=p_site and (p_post is null or m.post_id=p_post)
  and (p_type is null or c.vehicle_type=p_type) and (p_usage is null or c.usage_type=p_usage)
  and m.entered_at>=p_from::timestamp at time zone 'UTC' and m.entered_at<p_until::timestamp at time zone 'UTC'
 ), totals as (
  select count(*) as total,count(*) filter(where state='present') as present,count(*) filter(where state='departed') as departed,
  count(*) filter(where linked) as linked,count(*) filter(where access_validation='legacy_recorded') as legacy,
  count(*) filter(where p_state='all' or state=p_state) as matching from scoped
 ), current_presence as (
  select count(*) as current_present from sv_private.vehicle_movements m join sv_private.vehicles c on c.organization_id=m.organization_id and c.site_id=m.site_id and c.id=m.vehicle_id and c.open_movement_id=m.id
  where m.organization_id=p_org and m.site_id=p_site and m.exited_at is null and (p_post is null or m.post_id=p_post)
  and (p_type is null or c.vehicle_type=p_type) and (p_usage is null or c.usage_type=p_usage)
 ), slice as (
  select * from scoped where p_state='all' or state=p_state order by entered_at desc,movement_id offset p_offset limit p_limit
 )
 select jsonb_build_object('format','vorantheus-vehicle-movements-v1','organization_id',p_org,'site_id',p_site,'from',p_from,'until',p_until,'post_id',p_post,'state',p_state,'vehicle_type',p_type,'usage_type',p_usage,'as_of',v_now,'offset',p_offset,
 'summary',to_jsonb(t)||to_jsonb(cp),'rows',coalesce((select jsonb_agg(case when p_identifiers then to_jsonb(s) else to_jsonb(s)-'plate'-'vehicle_code'-'country_code'-'region_code'-'visitor_visit_id' end order by s.entered_at desc,s.movement_id) from slice s),'[]'::jsonb))
 into result from totals t cross join current_presence cp;
 return result;
end $$;
create function public.report_vehicle_movements(p_org uuid,p_site uuid,p_from date,p_until date,p_post uuid,p_state text,p_type text,p_usage text,p_offset integer) returns jsonb
language sql stable security definer set search_path='' as $$
 select sv_private.vehicle_movement_report(p_org,p_site,p_from,p_until,p_post,p_state,p_type,p_usage,p_offset,51,true)
$$;
create function public.export_vehicle_movements(p_org uuid,p_site uuid,p_from date,p_until date,p_post uuid,p_state text,p_type text,p_usage text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare result jsonb;n bigint;
begin
 perform sv_private.lock_vehicle_catalog_manager(p_org,p_site);
 result:=sv_private.vehicle_movement_report(p_org,p_site,p_from,p_until,p_post,p_state,p_type,p_usage,0,501,false);
 n:=(result->'summary'->>'matching')::bigint;
 if n>500 then raise exception 'Report exceeds 500 rows; narrow filters' using errcode='55000';end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'export','vehicle_movement_report',p_site::text,jsonb_build_object('site_id',p_site,'from',p_from,'until',p_until,'post_id',p_post,'state',p_state,'vehicle_type',p_type,'usage_type',p_usage,'rows',n));
 return result;
end $$;
revoke all on function sv_private.vehicle_movement_report(uuid,uuid,date,date,uuid,text,text,text,integer,integer,boolean),public.report_vehicle_movements(uuid,uuid,date,date,uuid,text,text,text,integer),public.export_vehicle_movements(uuid,uuid,date,date,uuid,text,text,text) from public,anon,authenticated,service_role;
grant execute on function public.report_vehicle_movements(uuid,uuid,date,date,uuid,text,text,text,integer),public.export_vehicle_movements(uuid,uuid,date,date,uuid,text,text,text) to authenticated;
commit;
