-- F06.04: on-demand operational alerts and UTC cohort statistics, no external delivery.
begin;
create function public.monitoring_statistics(p_org uuid,p_site uuid,p_days integer) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare v_now timestamptz:=statement_timestamp();v_today date;v_from timestamptz;v_first date;v_alerts jsonb;v_daily jsonb;
begin
 if not sv_private.has_role(p_org,array['owner','admin','supervisor','monitor'])
 or not sv_private.can_read_site(p_org,p_site)
 or not exists(select 1 from public.sites s where s.organization_id=p_org and s.id=p_site)
 or not exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='monitoring' and m.enabled)
 then raise exception 'Forbidden' using errcode='42501';end if;
 if p_days is null or p_days not in (7,30) then raise exception 'Invalid period' using errcode='22023';end if;
 v_today:=(v_now at time zone 'UTC')::date;v_first:=v_today-(p_days-1);v_from:=v_first::timestamp at time zone 'UTC';
 select jsonb_build_object(
 'late_entry',(select count(*) from sv_private.work_shifts s where s.organization_id=p_org and s.site_id=p_site and s.cancelled_at is null and s.starts_at+make_interval(mins=>s.grace_minutes)<v_now and s.ends_at>v_now
  and not exists(select 1 from sv_private.attendance_events x where x.organization_id=s.organization_id and x.shift_id=s.id and x.kind='in')),
 'checkout_pending',(select count(*) from sv_private.work_shifts s where s.organization_id=p_org and s.site_id=p_site and s.cancelled_at is null and s.ends_at<=v_now
  and exists(select 1 from sv_private.attendance_events x where x.organization_id=s.organization_id and x.shift_id=s.id and x.kind='in')
  and not exists(select 1 from sv_private.attendance_events x where x.organization_id=s.organization_id and x.shift_id=s.id and x.kind='out')),
 'attendance_review',(select count(*) from sv_private.attendance_operations x join sv_private.work_shifts s on s.organization_id=x.organization_id and s.id=x.shift_id
  where x.organization_id=p_org and s.site_id=p_site and x.status='pending_review'),
 'high_incidents',(select count(*) from sv_private.incidents x where x.organization_id=p_org and x.site_id=p_site and x.status in ('open','in_review') and x.severity='high'),
 'patrol_start_due',(select count(*) from sv_private.work_shifts s
  join public.organization_members m on m.organization_id=s.organization_id and m.user_id=s.user_id and m.role in ('guard','supervisor')
  join sv_private.attendance_events i on i.organization_id=s.organization_id and i.shift_id=s.id and i.kind='in'
  join sv_private.patrol_routes r on r.organization_id=s.organization_id and r.site_id=s.site_id and r.post_id=s.post_id and r.enabled and r.current_revision_id is not null
  left join lateral(select x.started_at,x.interval_minutes from sv_private.patrol_runs x where x.organization_id=p_org and x.shift_id=s.id and x.route_id=r.id order by x.started_at desc,x.id desc limit 1) l on true
  where s.organization_id=p_org and s.site_id=p_site and sv_private.patrol_shift_open(s,v_now)
  and sv_private.personnel_active(p_org,s.user_id) and sv_private.patrol_has_assignment(s)
  and not exists(select 1 from sv_private.patrol_runs x where x.organization_id=p_org and x.shift_id=s.id and x.status='in_progress')
  and coalesce(l.started_at+make_interval(mins=>l.interval_minutes),greatest(s.starts_at,i.recorded_at))+interval '10 minutes'<v_now)
 ) into v_alerts;
 with days as (select v_first+n as day from generate_series(0,p_days-1) n),
 attendance as (
 select (s.starts_at at time zone 'UTC')::date as day,
 count(*) as scheduled,count(i.id) as confirmed,
 count(*) filter(where i.id is not null and i.recorded_at>s.starts_at+make_interval(mins=>s.grace_minutes)) as late_confirmed,
 count(*) filter(where i.id is null and s.ends_at<=v_now) as absent
 from sv_private.work_shifts s left join sv_private.attendance_events i on i.organization_id=s.organization_id and i.shift_id=s.id and i.kind='in'
 where s.organization_id=p_org and s.site_id=p_site and s.cancelled_at is null and s.starts_at>=v_from and s.starts_at<=v_now
 group by (s.starts_at at time zone 'UTC')::date
 ), patrol as (
 select (r.started_at at time zone 'UTC')::date as day,
 count(*) filter(where r.status='completed') as completed,
 count(*) filter(where r.status='incomplete' or (r.status='in_progress' and not sv_private.patrol_shift_open(s,v_now))) as incomplete,
 count(*) filter(where r.status='in_progress' and sv_private.patrol_shift_open(s,v_now)) as in_progress
 from sv_private.patrol_runs r join sv_private.work_shifts s on s.organization_id=r.organization_id and s.id=r.shift_id
 where r.organization_id=p_org and r.site_id=p_site and r.started_at>=v_from and r.started_at<=v_now
 group by (r.started_at at time zone 'UTC')::date
 ), incidents as (
 select (x.reported_at at time zone 'UTC')::date as day,count(*) as reported
 from sv_private.incidents x where x.organization_id=p_org and x.site_id=p_site and x.reported_at>=v_from and x.reported_at<=v_now
 group by (x.reported_at at time zone 'UTC')::date
 )
 select coalesce(jsonb_agg(jsonb_build_object('day',d.day,'scheduled',coalesce(a.scheduled,0),'confirmed',coalesce(a.confirmed,0),
 'late_confirmed',coalesce(a.late_confirmed,0),'absent',coalesce(a.absent,0),'patrol_completed',coalesce(p.completed,0),
 'patrol_incomplete',coalesce(p.incomplete,0),'patrol_in_progress',coalesce(p.in_progress,0),'incidents_reported',coalesce(i.reported,0)) order by d.day),'[]'::jsonb)
 into v_daily from days d left join attendance a using(day) left join patrol p using(day) left join incidents i using(day);
 return jsonb_build_object('as_of',v_now,'from_day',v_first,'to_day',v_today,'alerts',v_alerts,'daily',v_daily);
end $$;
revoke all on function public.monitoring_statistics(uuid,uuid,integer) from public,anon,authenticated,service_role;
grant execute on function public.monitoring_statistics(uuid,uuid,integer) to authenticated;
commit;
