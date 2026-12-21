-- F06.01: aggregate, read-only operational snapshot. No identity or location disclosure.
create function public.monitoring_overview(p_org uuid,p_site uuid,p_offset integer)
returns table(post_id uuid,post_name text,as_of timestamptz,scheduled_now bigint,
 confirmed_on_shift bigint,awaiting_entry bigint,late_entry bigint,checkout_pending bigint,
 active_patrols bigint,open_incidents bigint,present_visitors bigint)
language plpgsql stable security definer set search_path='' as $$
declare v_now timestamptz:=statement_timestamp(); v_visitors boolean;
begin
 if not sv_private.has_role(p_org,array['owner','admin','supervisor','monitor'])
 or not sv_private.can_read_site(p_org,p_site)
 or not exists(select 1 from public.sites s where s.organization_id=p_org and s.id=p_site)
 or not exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='monitoring' and m.enabled)
 then raise exception 'Forbidden' using errcode='42501';end if;
 if p_offset is null or p_offset<0 or p_offset>100000 or p_offset%50<>0
 then raise exception 'Invalid offset' using errcode='22023';end if;
 select coalesce((select m.enabled from public.organization_modules m where m.organization_id=p_org and m.module_key='visitors'),false) into v_visitors;
 return query
 with page as (
  select p.id,p.name from public.posts p
  where p.organization_id=p_org and p.site_id=p_site
  order by p.name,p.id limit 51 offset p_offset
 )
 select p.id,p.name,v_now,t.scheduled,t.confirmed,t.awaiting,t.late,t.pending,
 (select count(*) from sv_private.patrol_runs r join sv_private.work_shifts s on s.organization_id=r.organization_id and s.id=r.shift_id
  where r.organization_id=p_org and r.site_id=p_site and r.post_id=p.id and r.status='in_progress'
  and sv_private.patrol_shift_open(s,v_now) and sv_private.personnel_active(p_org,r.user_id) and sv_private.patrol_has_assignment(s)),
 (select count(*) from sv_private.incidents x where x.organization_id=p_org and x.site_id=p_site and x.post_id=p.id and x.status in ('open','in_review')),
 case when v_visitors then (select count(*) from sv_private.visitor_visits x where x.organization_id=p_org and x.site_id=p_site and x.post_id=p.id and x.exited_at is null) else null end
 from page p cross join lateral (
  select count(*) filter(where s.ends_at>v_now) as scheduled,
  count(*) filter(where s.ends_at>v_now and i.id is not null and o.id is null and sv_private.personnel_active(p_org,s.user_id) and sv_private.patrol_has_assignment(s)) as confirmed,
  count(*) filter(where s.ends_at>v_now and i.id is null and v_now<=s.starts_at+make_interval(mins=>s.grace_minutes)) as awaiting,
  count(*) filter(where s.ends_at>v_now and i.id is null and v_now>s.starts_at+make_interval(mins=>s.grace_minutes)) as late,
  count(*) filter(where s.ends_at<=v_now and i.id is not null and o.id is null) as pending
  from sv_private.work_shifts s
  left join sv_private.attendance_events i on i.organization_id=s.organization_id and i.shift_id=s.id and i.kind='in'
  left join sv_private.attendance_events o on o.organization_id=s.organization_id and o.shift_id=s.id and o.kind='out'
  where s.organization_id=p_org and s.site_id=p_site and s.post_id=p.id and s.cancelled_at is null and s.starts_at<=v_now
  and (s.ends_at>v_now or (i.id is not null and o.id is null))
 ) t order by p.name,p.id;
end $$;
revoke all on function public.monitoring_overview(uuid,uuid,integer) from public,anon,authenticated,service_role;
grant execute on function public.monitoring_overview(uuid,uuid,integer) to authenticated;
