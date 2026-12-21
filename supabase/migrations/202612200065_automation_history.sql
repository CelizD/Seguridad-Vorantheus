-- F15.04: scoped, read-only history and aggregate metrics; no personal/source records.
begin;
create index automation_simulations_site_history_idx on sv_private.automation_simulations(organization_id,site_id,evaluated_at desc,id desc);
create function public.automation_history(p_org uuid,p_site uuid,p_from date,p_through date,p_event text,p_after uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare lo timestamptz;hi timestamptz;cursor_time timestamptz;result jsonb;
begin
 if not sv_private.has_role(p_org,array['owner','admin']) or not sv_private.automation_rule_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_from is null or p_through is null or not isfinite(p_from) or not isfinite(p_through)
 or p_from<date '2000-01-01' or p_through>date '2099-12-31' or p_through<p_from
 or (p_event is not null and p_event not in ('coverage_gap','form_pending_minutes','maintenance_open_minutes')) then raise exception 'Invalid filter' using errcode='22023';end if;
 if p_through-p_from>30 then raise exception 'Invalid date range' using errcode='22023';end if;
 lo:=p_from::timestamp at time zone 'UTC';hi:=(p_through+1)::timestamp at time zone 'UTC';
 if p_after is not null then
  select x.evaluated_at into cursor_time from sv_private.automation_simulations x
  join sv_private.automation_rules r on (r.organization_id,r.site_id,r.id)=(x.organization_id,x.site_id,x.rule_id)
  join public.organization_modules m on m.organization_id=r.organization_id and m.enabled
   and m.module_key=case r.event_kind when 'coverage_gap' then 'monitoring' when 'form_pending_minutes' then 'forms' when 'maintenance_open_minutes' then 'equipment' end
  where x.organization_id=p_org and x.site_id=p_site and x.id=p_after and x.evaluated_at>=lo and x.evaluated_at<hi and (p_event is null or r.event_kind=p_event);
  if not found then raise exception 'Invalid cursor' using errcode='22023';end if;
 end if;
 with visible as not materialized (
  select x.id as run_id,x.rule_id,r.rule_code,r.event_kind,x.evaluated_at,x.examined_count,x.matched_count,x.status,x.mode,x.effect,v.decision,v.reviewed_at
  from sv_private.automation_simulations x
  join sv_private.automation_rules r on (r.organization_id,r.site_id,r.id)=(x.organization_id,x.site_id,x.rule_id)
  join public.organization_modules m on m.organization_id=r.organization_id and m.enabled
   and m.module_key=case r.event_kind when 'coverage_gap' then 'monitoring' when 'form_pending_minutes' then 'forms' when 'maintenance_open_minutes' then 'equipment' end
  left join sv_private.automation_reviews v on (v.organization_id,v.site_id,v.rule_id,v.run_id)=(x.organization_id,x.site_id,x.rule_id,x.id)
  where x.organization_id=p_org and x.site_id=p_site and x.evaluated_at>=lo and x.evaluated_at<hi and (p_event is null or r.event_kind=p_event)
 ), summary as (
  select jsonb_build_object('total',count(*),'matched',count(*) filter(where status='matched'),
    'not_matched',count(*) filter(where status='not_matched'),'no_data',count(*) filter(where status='no_data'),
    'pending',count(*) filter(where decision is null),'acknowledged',count(*) filter(where decision='acknowledged'),
    'dismissed',count(*) filter(where decision='dismissed')) as value from visible
 ), page as (
  select * from visible where p_after is null or (evaluated_at,run_id)<(cursor_time,p_after)
  order by evaluated_at desc,run_id desc limit 51
 )
 select jsonb_build_object('summary',summary.value,'rows',coalesce((select jsonb_agg(to_jsonb(page) order by evaluated_at desc,run_id desc) from page),'[]'::jsonb)) into result from summary;
 return result;
end $$;
revoke all on function public.automation_history(uuid,uuid,date,date,text,uuid) from public,anon,authenticated,service_role;
grant execute on function public.automation_history(uuid,uuid,date,date,text,uuid) to authenticated;
commit;
