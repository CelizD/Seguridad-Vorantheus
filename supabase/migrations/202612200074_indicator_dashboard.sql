-- F17.03: one bounded aggregate calculation for summary and daily patrol cohorts.
begin;
create function sv_private.calculate_indicator_dashboard(p_org uuid,p_site uuid,p_days integer) returns jsonb
language plpgsql stable set search_path='' as $$
declare v_now timestamptz:=statement_timestamp();v_today date;v_first date;v_from timestamptz;
 d record;v_rows jsonb:='[]'::jsonb;v_daily jsonb:='[]'::jsonb;v_status text;v_value numeric;v_n bigint;v_den bigint;
begin
 if p_days is null or p_days not in (7,30) then raise exception 'Invalid indicator period' using errcode='22023';end if;
 v_today:=(v_now at time zone 'UTC')::date;v_first:=v_today-(p_days-1);v_from:=v_first::timestamp at time zone 'UTC';
 -- This existing RPC is the authorization gate and source-module snapshot.
 for d in select * from public.list_indicator_definitions(p_org,p_site) loop
  v_status:='source_disabled';v_value:=null;v_n:=null;v_den:=null;
  if d.source_enabled then
   v_status:='ok';
   case d.metric_key
   when 'patrol_completion_pct' then
    -- One cohort computation; both the daily values and weighted period total derive from it.
    with cohort as (
     select (r.started_at at time zone 'UTC')::date as day,
      count(*) filter(where r.status='completed') as n,
      count(*) filter(where r.status in ('completed','incomplete') or (r.status='in_progress' and not sv_private.patrol_shift_open(s,v_now))) as den
     from sv_private.patrol_runs r
     join sv_private.work_shifts s on s.organization_id=r.organization_id and s.id=r.shift_id and s.site_id=r.site_id
     where r.organization_id=p_org and r.site_id=p_site and r.started_at>=v_from and r.started_at<=v_now
     group by (r.started_at at time zone 'UTC')::date
    ), daily as (
     select v_first+g.n as day,coalesce(c.n,0) as numerator,coalesce(c.den,0) as denominator
     from generate_series(0,p_days-1) g(n) left join cohort c on c.day=v_first+g.n
    )
    select coalesce(jsonb_agg(jsonb_build_object('day',q.day,'numerator',q.numerator,'denominator',q.denominator,
      'status',case when q.denominator=0 then 'no_data' else 'ok' end,
      'value',case when q.denominator=0 then null else round(q.numerator::numeric*100/q.denominator,2) end) order by q.day),'[]'::jsonb),
     coalesce(sum(q.numerator),0)::bigint,coalesce(sum(q.denominator),0)::bigint
    into v_daily,v_n,v_den from daily q;
    if v_den=0 then v_status:='no_data';else v_value:=round(v_n::numeric*100/v_den,2);end if;
   when 'coverage_gap_posts' then
    -- Current confirmed coverage, in accordance with F07.01 and F15.02; all configured targets.
    select count(*) filter(where q.confirmed<q.required_count),count(*) into v_n,v_den from (
     select c.required_count,(select count(*) from sv_private.work_shifts s
      join sv_private.attendance_events i on i.organization_id=s.organization_id and i.shift_id=s.id and i.kind='in'
      where s.organization_id=p_org and s.site_id=p_site and s.post_id=c.post_id and s.cancelled_at is null
       and s.starts_at<=v_now and s.ends_at>v_now and sv_private.personnel_active(p_org,s.user_id) and sv_private.patrol_has_assignment(s)
       and not exists(select 1 from sv_private.attendance_events o where o.organization_id=s.organization_id and o.shift_id=s.id and o.kind='out')) confirmed
     from sv_private.coverage_targets c where c.organization_id=p_org and c.site_id=p_site
    ) q;
    if v_den=0 then v_status:='no_data';else v_value:=v_n;end if;
   when 'maintenance_open_count' then
    -- Empty enabled source is a valid zero; no denominator.
    select count(*) into v_n from sv_private.equipment_maintenance m
    where m.organization_id=p_org and m.site_id=p_site and m.opened_at<=v_now and m.completed_at is null;
    v_value:=v_n;
   else raise exception 'Invalid indicator definition' using errcode='22023';
   end case;
  end if;
  v_rows:=v_rows||jsonb_build_array(to_jsonb(d)||jsonb_build_object('status',v_status,'value',v_value,'numerator',v_n,'denominator',v_den));
 end loop;
 return jsonb_build_object('snapshot',jsonb_build_object('as_of',v_now,'from_day',v_first,'to_day',v_today,'days',p_days,'rows',v_rows),'patrol_daily',v_daily);
end $$;
-- Preserve the F17.02 RPC and exact response contract; no second source scan.
create or replace function public.get_indicator_values(p_org uuid,p_site uuid,p_days integer) returns jsonb
language sql stable security definer set search_path='' as $$
 select sv_private.calculate_indicator_dashboard(p_org,p_site,p_days)->'snapshot'
$$;
create function public.get_indicator_dashboard(p_org uuid,p_site uuid,p_days integer) returns jsonb
language sql stable security definer set search_path='' as $$
 select sv_private.calculate_indicator_dashboard(p_org,p_site,p_days)
$$;
revoke all on function sv_private.calculate_indicator_dashboard(uuid,uuid,integer),public.get_indicator_dashboard(uuid,uuid,integer) from public,anon,authenticated,service_role;
grant execute on function public.get_indicator_dashboard(uuid,uuid,integer) to authenticated;
commit;
