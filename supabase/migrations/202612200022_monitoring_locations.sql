-- F06.02: read-only, minimized last QR sample for authorized active shifts.
begin;
create function public.monitoring_locations(p_org uuid,p_site uuid,p_offset integer)
returns table(shift_id uuid,display_name text,post_name text,as_of timestamptz,last_scan_at timestamptz,
 sample_state text,latitude numeric,longitude numeric,accuracy_m integer)
language plpgsql stable security definer set search_path='' as $$
declare v_now timestamptz:=statement_timestamp();
begin
 if not sv_private.has_role(p_org,array['owner','admin','supervisor','monitor'])
 or not sv_private.can_read_site(p_org,p_site)
 or not exists(select 1 from public.sites s where s.organization_id=p_org and s.id=p_site)
 or not exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='monitoring' and m.enabled)
 then raise exception 'Forbidden' using errcode='42501';end if;
 if p_offset is null or p_offset<0 or p_offset>100000 or p_offset%50<>0
 then raise exception 'Invalid offset' using errcode='22023';end if;
 return query
 with page as (
  select s.id,s.user_id,s.post_id,p.display_name,po.name as post_name,s.starts_at
  from sv_private.work_shifts s join sv_private.personnel_profiles p on p.organization_id=s.organization_id and p.user_id=s.user_id
  join public.posts po on po.organization_id=s.organization_id and po.site_id=s.site_id and po.id=s.post_id
  where s.organization_id=p_org and s.site_id=p_site and sv_private.patrol_shift_open(s,v_now)
  and sv_private.personnel_active(p_org,s.user_id) and sv_private.patrol_has_assignment(s)
  order by p.display_name,s.id limit 51 offset p_offset
 )
 select p.id,p.display_name,p.post_name,v_now,v.recorded_at,st.state,
 case when st.state='recent' then round(v.latitude,3) end,
 case when st.state='recent' then round(v.longitude,3) end,
 case when st.state='recent' then v.accuracy_m end
 from page p
 left join lateral (
  select x.recorded_at,x.captured_at,x.capture_source,x.latitude,x.longitude,x.accuracy_m
  from sv_private.patrol_runs r join sv_private.patrol_visits x on x.organization_id=r.organization_id and x.run_id=r.id
  where r.organization_id=p_org and r.site_id=p_site and r.shift_id=p.id and r.user_id=p.user_id and r.post_id=p.post_id
  and x.recorded_at>=p.starts_at and x.recorded_at<=v_now
  order by x.recorded_at desc,x.id desc limit 1
 ) v on true
 cross join lateral (select case
  when v.recorded_at is null then 'no_scan'
  when v.capture_source is distinct from 'live' then 'deferred_or_legacy'
  when v.latitude is null or v.longitude is null or v.accuracy_m is null then 'no_gps'
  when v.recorded_at<v_now-interval '60 minutes' or v.captured_at<v_now-interval '60 minutes' then 'stale'
  when v.accuracy_m>100 then 'imprecise'
  else 'recent' end as state) st
 order by p.display_name,p.id;
end $$;
revoke all on function public.monitoring_locations(uuid,uuid,integer) from public,anon,authenticated,service_role;
grant execute on function public.monitoring_locations(uuid,uuid,integer) to authenticated;
commit;
