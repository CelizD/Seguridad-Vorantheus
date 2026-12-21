-- F17.02: read-only, statement-consistent aggregate indicators, bounded UTC period.
begin;
create index indicator_patrol_site_started_idx on sv_private.patrol_runs(organization_id,site_id,started_at);
create index indicator_open_maintenance_site_idx on sv_private.equipment_maintenance(organization_id,site_id,opened_at) where completed_at is null;
create function public.get_indicator_values(p_org uuid,p_site uuid,p_days integer) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare v_now timestamptz:=statement_timestamp();v_today date;v_first date;v_from timestamptz;
 d record;v_rows jsonb:='[]'::jsonb;v_status text;v_value numeric;v_n bigint;v_den bigint;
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
    -- Same cohort and expired-run classification as F06.04; no UI pagination.
    select count(*) filter(where r.status='completed'),
     count(*) filter(where r.status in ('completed','incomplete') or (r.status='in_progress' and not sv_private.patrol_shift_open(s,v_now)))
    into v_n,v_den from sv_private.patrol_runs r
    join sv_private.work_shifts s on s.organization_id=r.organization_id and s.id=r.shift_id and s.site_id=r.site_id
    where r.organization_id=p_org and r.site_id=p_site and r.started_at>=v_from and r.started_at<=v_now;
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
 return jsonb_build_object('as_of',v_now,'from_day',v_first,'to_day',v_today,'days',p_days,'rows',v_rows);
end $$;
revoke all on function public.get_indicator_values(uuid,uuid,integer) from public,anon,authenticated,service_role;
grant execute on function public.get_indicator_values(uuid,uuid,integer) to authenticated;
commit;
