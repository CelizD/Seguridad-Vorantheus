-- F13.04: privacy-minimized training history and aggregate-only export.
begin;
create function sv_private.panic_drill_report(p_org uuid,p_site uuid,p_from date,p_until date,p_post uuid,p_state text,p_offset integer,p_limit integer) returns jsonb
language plpgsql stable set search_path='' as $$
declare result jsonb;v_now timestamptz:=statement_timestamp();
begin
 if not sv_private.panic_drill_queue_access(p_org,p_site) then raise exception 'Forbidden drill report' using errcode='42501';end if;
 if p_from is null or p_until is null or not isfinite(p_from) or not isfinite(p_until) or p_from<date '2000-01-01' or p_until>date '2101-01-01' or p_until<=p_from or p_until-p_from>31
 or p_state is null or p_state not in ('all','pending','acknowledged','closed') or p_offset is null or p_offset not between 0 and 100000 or p_limit is null or p_limit not between 0 and 51 then raise exception 'Invalid report filters' using errcode='22023';end if;
 if p_post is not null and not exists(select 1 from public.posts p where p.organization_id=p_org and p.site_id=p_site and p.id=p_post) then raise exception 'Forbidden post' using errcode='42501';end if;
 with scoped as materialized (
  select d.id as drill_id,d.post_id,d.recorded_at,a.recorded_at as acknowledged_at,c.recorded_at as closed_at,c.outcome,
   r.recorded_at as escalated_at,r.target as escalation_target,r.detail as escalation_reason,v.recorded_at as reviewed_at,v.detail as review_result,
   case when c.id is not null then 'closed' when a.id is not null then 'acknowledged' else 'pending' end as state
  from sv_private.panic_drills d
  left join sv_private.panic_drill_events a on a.organization_id=d.organization_id and a.drill_id=d.id and a.kind='acknowledged'
  left join sv_private.panic_drill_events c on c.organization_id=d.organization_id and c.drill_id=d.id and c.kind='closed'
  left join sv_private.panic_drill_followups r on r.organization_id=d.organization_id and r.drill_id=d.id and r.stage='requested'
  left join sv_private.panic_drill_followups v on v.organization_id=d.organization_id and v.drill_id=d.id and v.stage='reviewed'
  where d.organization_id=p_org and d.site_id=p_site and d.mode='simulation' and (p_post is null or d.post_id=p_post)
  and d.recorded_at>=p_from::timestamp at time zone 'UTC' and d.recorded_at<p_until::timestamp at time zone 'UTC'
 ), totals as (
  select count(*) as total,count(*) filter(where state='pending') as pending,count(*) filter(where state='acknowledged') as open_acknowledged,count(*) filter(where state='closed') as closed,
   count(*) filter(where acknowledged_at is not null) as recognized,count(*) filter(where escalated_at is not null) as escalated,
   count(*) filter(where escalated_at is not null and reviewed_at is null) as pending_review,count(*) filter(where reviewed_at is not null) as reviewed,
   count(*) filter(where outcome='completed') as completed,count(*) filter(where outcome='needs_review') as needs_review,
   count(*) filter(where review_result='requires_followup') as requires_followup,
   count(*) filter(where p_state='all' or state=p_state) as matching,
   floor(avg(extract(epoch from (acknowledged_at-recorded_at))))::bigint as avg_ack_seconds,
   floor(avg(extract(epoch from (closed_at-recorded_at))))::bigint as avg_close_seconds,
   floor(avg(extract(epoch from (reviewed_at-escalated_at))))::bigint as avg_review_seconds
  from scoped
 ), slice as (
  select * from scoped where p_state='all' or state=p_state order by recorded_at desc,drill_id offset p_offset limit p_limit
 )
 select jsonb_build_object('format','vorantheus-panic-drill-history-v1','mode','simulation','dispatch','not_supported','organization_id',p_org,'site_id',p_site,'from',p_from,'until',p_until,'post_id',p_post,'state',p_state,'as_of',v_now,'offset',p_offset,
 'summary',jsonb_build_object('total',t.total,'pending',t.pending,'open_acknowledged',t.open_acknowledged,'closed',t.closed,'recognized',t.recognized,'escalated',t.escalated,'pending_review',t.pending_review,'reviewed',t.reviewed,'completed',t.completed,'needs_review',t.needs_review,'requires_followup',t.requires_followup,'matching',t.matching,'avg_ack_seconds',t.avg_ack_seconds,'avg_close_seconds',t.avg_close_seconds,'avg_review_seconds',t.avg_review_seconds),
 'rows',coalesce((select jsonb_agg(jsonb_build_object('drill_id',s.drill_id,'post_id',s.post_id,'recorded_at',s.recorded_at,'acknowledged_at',s.acknowledged_at,'closed_at',s.closed_at,'outcome',s.outcome,'escalated_at',s.escalated_at,'escalation_target',s.escalation_target,'escalation_reason',s.escalation_reason,'reviewed_at',s.reviewed_at,'review_result',s.review_result,'state',s.state) order by s.recorded_at desc,s.drill_id) from slice s),'[]'::jsonb))
 into result from totals t;
 return result;
end $$;
create function public.report_panic_drills(p_org uuid,p_site uuid,p_from date,p_until date,p_post uuid,p_state text,p_offset integer)
returns jsonb language sql stable security definer set search_path='' as $$
 select sv_private.panic_drill_report(p_org,p_site,p_from,p_until,p_post,p_state,p_offset,51)
$$;
create function public.export_panic_drill_metrics(p_org uuid,p_site uuid,p_from date,p_until date) returns jsonb
language plpgsql security definer set search_path='' as $$
declare result jsonb;s jsonb;
begin
 perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() and m.status='active' and m.role in ('owner','admin') for share;
 if not found then raise exception 'Forbidden export' using errcode='42501';end if;
 perform 1 from public.organizations where id=p_org and status='active' for share;
 if not found then raise exception 'Forbidden export' using errcode='42501';end if;
 perform 1 from public.organization_modules where organization_id=p_org and module_key='panic_drills' and enabled for share;
 if not found then raise exception 'Forbidden export' using errcode='42501';end if;
 perform 1 from public.sites where organization_id=p_org and id=p_site for share;
 if not found then raise exception 'Forbidden export' using errcode='42501';end if;
 result:=sv_private.panic_drill_report(p_org,p_site,p_from,p_until,null,'all',0,0);
 s:=result->'summary';
 -- No individual rows, event/actor/shift IDs, post or exact event timestamps.
 -- Small-sample duration averages are withheld; aggregate counts still aren't anonymity.
 s:=jsonb_build_object('total',s->'total','pending',s->'pending','open_acknowledged',s->'open_acknowledged','closed',s->'closed','recognized',s->'recognized','escalated',s->'escalated','pending_review',s->'pending_review','reviewed',s->'reviewed','completed',s->'completed','needs_review',s->'needs_review','requires_followup',s->'requires_followup',
 'avg_ack_seconds',case when (s->>'recognized')::bigint>=5 then s->'avg_ack_seconds' end,
 'avg_close_seconds',case when (s->>'closed')::bigint>=5 then s->'avg_close_seconds' end,
 'avg_review_seconds',case when (s->>'reviewed')::bigint>=5 then s->'avg_review_seconds' end);
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'export','panic_drill_metrics',p_site::text,jsonb_build_object('site_id',p_site,'from',p_from,'until',p_until,'total',s->'total','mode','simulation'));
 return jsonb_build_object('format','vorantheus-panic-drill-metrics-v1','mode','simulation','dispatch','not_supported','organization_id',p_org,'site_id',p_site,'from',p_from,'until',p_until,'as_of',result->'as_of','summary',s);
end $$;
revoke all on function sv_private.panic_drill_report(uuid,uuid,date,date,uuid,text,integer,integer),public.report_panic_drills(uuid,uuid,date,date,uuid,text,integer),public.export_panic_drill_metrics(uuid,uuid,date,date) from public,anon,authenticated,service_role;
grant execute on function public.report_panic_drills(uuid,uuid,date,date,uuid,text,integer),public.export_panic_drill_metrics(uuid,uuid,date,date) to authenticated;
commit;
