-- F17.04: minimize small cells for report/export; dashboard remains internal and scoped.
begin;
create function sv_private.project_indicator_report_row(p_row jsonb) returns jsonb
language plpgsql immutable set search_path='' as $$
declare st text:=p_row->>'status';n bigint:=(p_row->>'numerator')::bigint;d bigint:=(p_row->>'denominator')::bigint;
begin
 if st='ok' and ((p_row->>'metric_key'='maintenance_open_count' and n between 1 and 4)
 or (p_row->>'metric_key' in ('patrol_completion_pct','coverage_gap_posts') and (d<5 or n between 1 and 4 or d-n between 1 and 4))) then st:='suppressed';end if;
 -- Withhold all related fields together; no reconstruction from the report row.
 return jsonb_build_object('metric_key',p_row->'metric_key','definition_version',p_row->'definition_version',
 'source_module',p_row->'source_module','unit',p_row->'unit','temporal_kind',p_row->'temporal_kind','source_enabled',p_row->'source_enabled',
 'status',st,'value',case when st='ok' then p_row->'value' end,
 'numerator',case when st='ok' then p_row->'numerator' end,'denominator',case when st='ok' then p_row->'denominator' end);
end $$;
create function sv_private.indicator_report(p_org uuid,p_site uuid,p_days integer) returns jsonb
language plpgsql stable set search_path='' as $$
declare s jsonb;rows jsonb;
begin
 -- Authorized scope, active sources and bounded UTC window are inherited from F17.03.
 s:=sv_private.calculate_indicator_dashboard(p_org,p_site,p_days)->'snapshot';
 select coalesce(jsonb_agg(sv_private.project_indicator_report_row(x.item) order by x.item->>'metric_key'),'[]'::jsonb) into rows
 from jsonb_array_elements(s->'rows') x(item);
 return jsonb_build_object('format','vorantheus-indicator-report-v1','privacy_threshold',5,'organization_id',p_org,'site_id',p_site,
 'as_of',s->'as_of','from_day',s->'from_day','to_day',s->'to_day','days',s->'days','rows',rows);
end $$;
create function public.get_indicator_report(p_org uuid,p_site uuid,p_days integer) returns jsonb
language sql stable security definer set search_path='' as $$
 select sv_private.indicator_report(p_org,p_site,p_days)
$$;
create function public.export_indicator_report(p_org uuid,p_site uuid,p_days integer) returns jsonb
language plpgsql security definer set search_path='' as $$
declare result jsonb;
begin
 -- Lock authorization and source state through the audit commit; no cached or client-supplied values.
 perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() and m.status='active' and m.role in ('owner','admin') for share;
 if not found then raise exception 'Forbidden export' using errcode='42501';end if;
 perform 1 from public.organizations where id=p_org and status='active' for share;
 if not found then raise exception 'Forbidden export' using errcode='42501';end if;
 perform 1 from public.organization_modules where organization_id=p_org and module_key='indicators' and enabled for share;
 if not found then raise exception 'Forbidden export' using errcode='42501';end if;
 perform 1 from public.sites where organization_id=p_org and id=p_site for share;
 if not found then raise exception 'Forbidden export' using errcode='42501';end if;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key in ('monitoring','equipment') order by m.module_key for share;
 result:=sv_private.indicator_report(p_org,p_site,p_days);
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'export','indicator_report',p_site::text,
 jsonb_build_object('site_id',p_site,'days',p_days,'from_day',result->'from_day','to_day',result->'to_day','format','vorantheus-indicator-report-v1','privacy_threshold',5));
 return result;
end $$;
revoke all on function sv_private.project_indicator_report_row(jsonb),sv_private.indicator_report(uuid,uuid,integer),public.get_indicator_report(uuid,uuid,integer),public.export_indicator_report(uuid,uuid,integer) from public,anon,authenticated,service_role;
grant execute on function public.get_indicator_report(uuid,uuid,integer),public.export_indicator_report(uuid,uuid,integer) to authenticated;
commit;
