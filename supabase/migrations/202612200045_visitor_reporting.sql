-- F11.04: scoped follow-up and bounded, privacy-minimized report export.
begin;
create function sv_private.visitor_preregistration_report(p_org uuid,p_site uuid,p_from date,p_until date,p_post uuid,p_state text,p_offset integer,p_limit integer,p_names boolean) returns jsonb
language plpgsql stable set search_path='' as $$
declare result jsonb;v_now timestamptz:=statement_timestamp();
begin
 if not sv_private.preregistration_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_from is null or p_until is null or not isfinite(p_from) or not isfinite(p_until) or p_from<date '2000-01-01' or p_until>date '2101-01-01' or p_until<=p_from or p_until-p_from>31
 or p_state is null or p_state not in ('all','planned','active','expired','cancelled','present','departed')
 or p_offset is null or p_offset not between 0 and 100000 or p_limit is null or p_limit not between 1 and 501 or p_names is null then raise exception 'Invalid report filters' using errcode='22023';end if;
 if p_post is not null and not exists(select 1 from public.posts p where p.organization_id=p_org and p.site_id=p_site and p.id=p_post) then raise exception 'Forbidden' using errcode='42501';end if;
 with scoped as materialized (
  select r.id as preregistration_id,r.visitor_name,r.purpose,r.post_id,p.name as post_name,r.starts_at,r.ends_at,r.time_zone,r.created_at,r.cancelled_at,
  v.id as visit_id,v.entered_at,v.exited_at,
  case when v.exited_at is not null then 'departed' when v.id is not null then 'present' when r.cancelled_at is not null then 'cancelled' when v_now>=r.ends_at then 'expired' when v_now>=r.starts_at then 'active' else 'planned' end as state
  from sv_private.visitor_preregistrations r join public.posts p on p.organization_id=r.organization_id and p.site_id=r.site_id and p.id=r.post_id
  left join sv_private.visitor_visits v on v.organization_id=r.organization_id and v.site_id=r.site_id and v.post_id=r.post_id and v.preregistration_id=r.id and v.id=r.arrival_visit_id
  where r.organization_id=p_org and r.site_id=p_site and (p_post is null or r.post_id=p_post)
  and r.starts_at>=p_from::timestamp at time zone 'UTC' and r.starts_at<p_until::timestamp at time zone 'UTC'
 ), totals as (
  select count(*) as total,count(*) filter(where state='planned') as planned,count(*) filter(where state='active') as active,
    count(*) filter(where state='expired') as expired,count(*) filter(where state='cancelled') as cancelled,
    count(*) filter(where state='present') as present,count(*) filter(where state='departed') as departed,
    count(*) filter(where p_state='all' or state=p_state) as matching from scoped
 ), slice as (
  select * from scoped where p_state='all' or state=p_state order by starts_at,preregistration_id offset p_offset limit p_limit
 )
 select jsonb_build_object('format','vorantheus-visitor-preregistration-v1','organization_id',p_org,'site_id',p_site,'from',p_from,'until',p_until,'post_id',p_post,'state',p_state,'as_of',v_now,'offset',p_offset,
 'summary',to_jsonb(t),'rows',coalesce((select jsonb_agg(case when p_names then to_jsonb(s) else to_jsonb(s)-'visitor_name' end order by s.starts_at,s.preregistration_id) from slice s),'[]'::jsonb))
 into result from totals t;
 return result;
end $$;
create function public.report_visitor_preregistrations(p_org uuid,p_site uuid,p_from date,p_until date,p_post uuid,p_state text,p_offset integer) returns jsonb
language sql stable security definer set search_path='' as $$
 select sv_private.visitor_preregistration_report(p_org,p_site,p_from,p_until,p_post,p_state,p_offset,51,true)
$$;
create function public.export_visitor_preregistrations(p_org uuid,p_site uuid,p_from date,p_until date,p_post uuid,p_state text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare result jsonb;n bigint;
begin
 perform sv_private.lock_preregistration_manager(p_org,p_site);
 result:=sv_private.visitor_preregistration_report(p_org,p_site,p_from,p_until,p_post,p_state,0,501,false);
 n:=(result->'summary'->>'matching')::bigint;
 if n>500 then raise exception 'Report exceeds 500 rows; narrow filters' using errcode='55000';end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'export','visitor_preregistration_report',p_site::text,jsonb_build_object('site_id',p_site,'from',p_from,'until',p_until,'post_id',p_post,'state',p_state,'rows',n));
 return result;
end $$;
revoke all on function sv_private.visitor_preregistration_report(uuid,uuid,date,date,uuid,text,integer,integer,boolean),public.report_visitor_preregistrations(uuid,uuid,date,date,uuid,text,integer),public.export_visitor_preregistrations(uuid,uuid,date,date,uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.report_visitor_preregistrations(uuid,uuid,date,date,uuid,text,integer),public.export_visitor_preregistrations(uuid,uuid,date,date,uuid,text) to authenticated;
commit;
