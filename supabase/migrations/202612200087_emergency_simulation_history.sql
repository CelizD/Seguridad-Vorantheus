-- F20.04: independent history of synthetic events, with minimized aggregated exports.
begin;
create index emergency_simulation_transition_site_recent on sv_private.emergency_simulation_transitions(organization_id,site_id,recorded_at desc,event_id,version);
create function sv_private.require_emergency_simulation_history(p_org uuid,p_site uuid,p_days integer) returns void
language plpgsql stable set search_path='' as $$
begin
 if sv_private.has_role(p_org,array['owner','admin']) is not true or sv_private.emergency_coordination_point_access(p_org,p_site) is not true then raise exception 'Forbidden' using errcode='42501';end if;
 if p_days is null or p_days not in (7,30) then raise exception 'Invalid period' using errcode='22023';end if;
end $$;
create function public.list_emergency_simulation_history(p_org uuid,p_site uuid,p_days integer,p_after_at timestamptz default null,p_after_id uuid default null,p_after_kind text default null)
returns table(event_id uuid,event_kind text,event_at timestamptz,scenario_kind text,simulation_only boolean)
language plpgsql stable security definer set search_path='' as $$
declare t timestamptz:=statement_timestamp();f timestamptz;
begin
 perform sv_private.require_emergency_simulation_history(p_org,p_site,p_days);
 f:=((t at time zone 'UTC')::date-p_days+1)::timestamp at time zone 'UTC';
 if (p_after_at is null)<>(p_after_id is null) or (p_after_at is null)<>(p_after_kind is null)
 or (p_after_at is not null and (not isfinite(p_after_at) or p_after_at<f or p_after_at>t or p_after_kind not in ('registered','reviewed','closed'))) then raise exception 'Invalid cursor' using errcode='22023';end if;
 return query
 select e.rid,e.kind,e.event_time,e.scenario,true from (
  select r.id rid,'registered'::text kind,r.recorded_at event_time,r.scenario_kind scenario from sv_private.emergency_simulated_events r
   where r.organization_id=p_org and r.site_id=p_site and r.simulation_only and r.recorded_at between f and t
  union all
  select r.id,a.state,a.recorded_at,r.scenario_kind from sv_private.emergency_simulation_transitions a
   join sv_private.emergency_simulated_events r on (r.organization_id,r.site_id,r.id)=(a.organization_id,a.site_id,a.event_id)
   where a.organization_id=p_org and a.site_id=p_site and a.simulation_only and r.simulation_only and a.recorded_at between f and t
 ) e
 where p_after_at is null or (e.event_time,e.rid,e.kind)<(p_after_at,p_after_id,p_after_kind)
 order by e.event_time desc,e.rid desc,e.kind desc limit 51;
end $$;
create function sv_private.emergency_simulation_report(p_org uuid,p_site uuid,p_days integer) returns jsonb
language plpgsql stable set search_path='' as $$
declare t timestamptz:=statement_timestamp();d date:=(t at time zone 'UTC')::date;f timestamptz;rows jsonb;
begin
 perform sv_private.require_emergency_simulation_history(p_org,p_site,p_days);
 f:=(d-p_days+1)::timestamp at time zone 'UTC';
 with categories(k) as (values ('registered'),('reviewed'),('closed')),
 events(k) as (
 select 'registered'::text from sv_private.emergency_simulated_events r where r.organization_id=p_org and r.site_id=p_site and r.simulation_only and r.recorded_at between f and t
 union all
 select a.state from sv_private.emergency_simulation_transitions a
 join sv_private.emergency_simulated_events r on (r.organization_id,r.site_id,r.id)=(a.organization_id,a.site_id,a.event_id)
 where a.organization_id=p_org and a.site_id=p_site and a.simulation_only and r.simulation_only and a.recorded_at between f and t
 ), counts as (select c.k,count(e.k) n from categories c left join events e on e.k=c.k group by c.k)
 select jsonb_agg(jsonb_build_object('key',k,'status',case when n between 1 and 4 then 'suppressed' else 'ok' end,'count',case when n between 1 and 4 then null else n end) order by k) into rows from counts;
 return jsonb_build_object('format','vorantheus-emergency-simulation-report-v1','simulation_only',true,'privacy_threshold',5,'organization_id',p_org,'site_id',p_site,'days',p_days,'from_day',d-p_days+1,'to_day',d,'as_of',t,'rows',rows);
end $$;
create function public.get_emergency_simulation_report(p_org uuid,p_site uuid,p_days integer) returns jsonb
language sql stable security definer set search_path='' as $$
 select sv_private.emergency_simulation_report(p_org,p_site,p_days)
$$;
create function public.export_emergency_simulation_report(p_org uuid,p_site uuid,p_days integer) returns jsonb
language plpgsql security definer set search_path='' as $$
declare result jsonb;
begin
 perform sv_private.lock_emergency_manager(p_org,p_site);
 result:=sv_private.emergency_simulation_report(p_org,p_site,p_days);
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'export','emergency_simulation_report',p_site::text,jsonb_build_object('site_id',p_site,'days',p_days,'from_day',result->'from_day','to_day',result->'to_day','format','vorantheus-emergency-simulation-report-v1','privacy_threshold',5,'simulation_only',true));
 return result;
end $$;
revoke all on function sv_private.require_emergency_simulation_history(uuid,uuid,integer),sv_private.emergency_simulation_report(uuid,uuid,integer),public.list_emergency_simulation_history(uuid,uuid,integer,timestamptz,uuid,text),public.get_emergency_simulation_report(uuid,uuid,integer),public.export_emergency_simulation_report(uuid,uuid,integer) from public,anon,authenticated,service_role;
grant execute on function public.list_emergency_simulation_history(uuid,uuid,integer,timestamptz,uuid,text),public.get_emergency_simulation_report(uuid,uuid,integer),public.export_emergency_simulation_report(uuid,uuid,integer) to authenticated;
commit;
