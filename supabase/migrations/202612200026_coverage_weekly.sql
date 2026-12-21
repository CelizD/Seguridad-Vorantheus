-- F07.02: weekly hourly overrides, local time zone per post, seven-day planning projection.
begin;
create table sv_private.coverage_weekly_slots (
 organization_id uuid not null,site_id uuid not null,post_id uuid not null,
 weekday integer not null check(weekday between 1 and 7),
 hour_of_day integer not null check(hour_of_day between 0 and 23),
 time_zone text not null check(sv_private.shift_timezone(time_zone)),
 required_count integer not null check(required_count between 0 and 1000),
 primary key(organization_id,site_id,post_id,weekday,hour_of_day),
 foreign key(organization_id,site_id,post_id) references public.posts(organization_id,site_id,id)
);
alter table sv_private.coverage_weekly_slots enable row level security;
revoke all on sv_private.coverage_weekly_slots from public,anon,authenticated,service_role;

create function public.set_coverage_weekly_slot(p_org uuid,p_site uuid,p_post uuid,p_day integer,p_hour integer,p_zone text,p_required integer) returns void
language plpgsql security definer set search_path='' as $$
declare prev integer;
begin
 perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() for share;
 if not sv_private.has_role(p_org,array['owner','admin']) then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='monitoring' and m.enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.posts p where p.organization_id=p_org and p.site_id=p_site and p.id=p_post for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if p_day is null or p_day not between 1 and 7 or p_hour is null or p_hour not between 0 and 23 or not sv_private.shift_timezone(p_zone) or (p_required is not null and p_required not between 0 and 1000) then raise exception 'Invalid coverage slot' using errcode='22023';end if;
 if exists(select 1 from sv_private.coverage_weekly_slots t where t.organization_id=p_org and t.site_id=p_site and t.post_id=p_post and t.time_zone<>p_zone) then raise exception 'Remove existing rules before changing timezone' using errcode='22023';end if;
 select t.required_count into prev from sv_private.coverage_weekly_slots t where t.organization_id=p_org and t.site_id=p_site and t.post_id=p_post and t.weekday=p_day and t.hour_of_day=p_hour;
 if prev is not distinct from p_required then return;end if;
 if p_required is null then
 delete from sv_private.coverage_weekly_slots where organization_id=p_org and site_id=p_site and post_id=p_post and weekday=p_day and hour_of_day=p_hour;
 else
 insert into sv_private.coverage_weekly_slots values(p_org,p_site,p_post,p_day,p_hour,p_zone,p_required)
 on conflict(organization_id,site_id,post_id,weekday,hour_of_day) do update set required_count=excluded.required_count;
 end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),case when p_required is null then 'remove' else 'set' end,'coverage_weekly_slot',p_post::text,
 jsonb_build_object('site_id',p_site,'weekday',p_day,'hour',p_hour,'zone',p_zone,'previous_required',prev,'required',p_required));
end $$;

create function public.coverage_forecast(p_org uuid,p_site uuid,p_post uuid,p_from date)
returns table(slot_start timestamptz,local_start timestamp,time_zone text,weekday integer,hour_of_day integer,required_count integer,rule_source text,scheduled_min bigint,planned_gap bigint)
language plpgsql stable security definer set search_path='' as $$
declare z text; first_at timestamptz; last_at timestamptz; base integer;
begin
 if not sv_private.has_role(p_org,array['owner','admin','supervisor','monitor']) or not sv_private.can_read_site(p_org,p_site)
 or not exists(select 1 from public.posts p where p.organization_id=p_org and p.site_id=p_site and p.id=p_post)
 or not exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='monitoring' and m.enabled)
 then raise exception 'Forbidden' using errcode='42501';end if;
 if p_from is null or not isfinite(p_from) or p_from<current_date-7 or p_from>current_date+90 then raise exception 'Invalid forecast date' using errcode='22023';end if;
 select t.time_zone into z from sv_private.coverage_weekly_slots t where t.organization_id=p_org and t.site_id=p_site and t.post_id=p_post limit 1;
 z:=coalesce(z,'UTC');
 first_at:=p_from::timestamp at time zone z;last_at:=(p_from+7)::timestamp at time zone z;
 select t.required_count into base from sv_private.coverage_targets t where t.organization_id=p_org and t.site_id=p_site and t.post_id=p_post;
 return query
 with slots as (select g as start_at, g+interval '1 hour' as end_at,g at time zone z as local_at from generate_series(first_at,last_at-interval '1 hour',interval '1 hour') g),
 eligible as materialized (
  select s.user_id,s.starts_at,s.ends_at from sv_private.work_shifts s
  join public.organization_members mem on mem.organization_id=s.organization_id and mem.user_id=s.user_id and mem.status='active' and mem.role in ('guard','supervisor')
  where s.organization_id=p_org and s.site_id=p_site and s.post_id=p_post and s.cancelled_at is null and s.starts_at<last_at and s.ends_at>first_at
  and sv_private.personnel_active(p_org,s.user_id) and sv_private.patrol_has_assignment(s)
 ),
 counts as (
 select h.start_at,h.local_at,extract(isodow from h.local_at)::int as dow,extract(hour from h.local_at)::int as hr,
 (select min((select count(distinct e.user_id) from eligible e where e.starts_at<=b.t and e.ends_at>b.t))
  from (select h.start_at as t union select e.starts_at from eligible e where e.starts_at>h.start_at and e.starts_at<h.end_at
  union select e.ends_at from eligible e where e.ends_at>h.start_at and e.ends_at<h.end_at) b) as min_guards
 from slots h
 )
 select c.start_at,c.local_at,z,c.dow,c.hr,coalesce(w.required_count,base),
 case when w.required_count is not null then 'weekly' when base is not null then 'base' else 'none' end,
 c.min_guards,case when coalesce(w.required_count,base) is not null then greatest(coalesce(w.required_count,base)-c.min_guards,0) end
 from counts c left join sv_private.coverage_weekly_slots w on w.organization_id=p_org and w.site_id=p_site and w.post_id=p_post and w.weekday=c.dow and w.hour_of_day=c.hr
 order by c.start_at;
end $$;
revoke all on function public.set_coverage_weekly_slot(uuid,uuid,uuid,integer,integer,text,integer),public.coverage_forecast(uuid,uuid,uuid,date) from public,anon,authenticated,service_role;
grant execute on function public.set_coverage_weekly_slot(uuid,uuid,uuid,integer,integer,text,integer),public.coverage_forecast(uuid,uuid,uuid,date) to authenticated;
commit;
