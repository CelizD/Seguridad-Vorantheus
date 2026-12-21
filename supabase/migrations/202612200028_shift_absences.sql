-- F07.04: administrative shift absence declarations; never fabricate attendance.
begin;
create table sv_private.shift_absences (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null,site_id uuid not null,post_id uuid not null,shift_id uuid not null,user_id uuid not null,
 category text not null check(category in ('unexcused','leave','incapacity','other')),
 recorded_by uuid not null,recorded_at timestamptz not null default clock_timestamp(),
 withdrawn_by uuid,withdrawn_at timestamptz,
 foreign key(organization_id,site_id,post_id) references public.posts(organization_id,site_id,id),
 foreign key(organization_id,shift_id,user_id) references sv_private.work_shifts(organization_id,id,user_id),
 check((withdrawn_by is null)=(withdrawn_at is null))
);
create unique index shift_absence_one_active on sv_private.shift_absences(organization_id,shift_id) where withdrawn_at is null;
create index shift_absence_history on sv_private.shift_absences(organization_id,shift_id,recorded_at desc,id);
alter table sv_private.shift_absences enable row level security;
revoke all on sv_private.shift_absences from public,anon,authenticated,service_role;

create function sv_private.absence_has_evidence(s sv_private.work_shifts) returns boolean
language sql stable set search_path='' as $$
 select exists(select 1 from sv_private.attendance_events x where x.organization_id=s.organization_id and x.shift_id=s.id)
 or exists(select 1 from sv_private.attendance_operations x where x.organization_id=s.organization_id and x.shift_id=s.id and x.status in ('confirmed','pending_review','conflict'))
 or exists(select 1 from sv_private.shift_handovers x where x.organization_id=s.organization_id and (x.outgoing_shift_id=s.id or x.incoming_shift_id=s.id))
$$;

create function public.record_shift_absence(p_org uuid,p_shift uuid,p_category text) returns uuid
language plpgsql security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;r sv_private.shift_absences%rowtype;v_id uuid;
begin
 select * into s from sv_private.work_shifts x where x.organization_id=p_org and x.id=p_shift;
 if not found or not sv_private.substitution_access(p_org,s.site_id) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_category is null or p_category not in ('unexcused','leave','incapacity','other') then raise exception 'Invalid category' using errcode='22023';end if;
 -- Serialize with attendance, scheduling and substitution before checking current evidence.
 update public.organization_members m set status=m.status where m.organization_id=p_org and m.user_id=s.user_id;
 select * into s from sv_private.work_shifts x where x.organization_id=p_org and x.id=p_shift for update;
 if not sv_private.substitution_access(p_org,s.site_id) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into r from sv_private.shift_absences x where x.organization_id=p_org and x.shift_id=p_shift and x.withdrawn_at is null;
 if found then
  if r.category=p_category then return r.id;end if;
  raise exception 'Active declaration already exists' using errcode='55000';
 end if;
 if s.cancelled_at is not null or sv_private.absence_has_evidence(s) or (p_category='unexcused' and s.ends_at>clock_timestamp())
 or s.starts_at<clock_timestamp()-interval '90 days' or s.starts_at>clock_timestamp()+interval '180 days'
 then raise exception 'Shift not eligible for declaration' using errcode='55000';end if;
 insert into sv_private.shift_absences(organization_id,site_id,post_id,shift_id,user_id,category,recorded_by)
 values(p_org,s.site_id,s.post_id,s.id,s.user_id,p_category,auth.uid()) returning id into v_id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'record','shift_absence',v_id::text,jsonb_build_object('site_id',s.site_id,'shift_id',s.id));
 return v_id;
end $$;

create function public.withdraw_shift_absence(p_org uuid,p_absence uuid) returns void
language plpgsql security definer set search_path='' as $$
declare r sv_private.shift_absences%rowtype;
begin
 if not sv_private.personnel_admin(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into r from sv_private.shift_absences x where x.organization_id=p_org and x.id=p_absence;
 if not found or not sv_private.substitution_access(p_org,r.site_id) then raise exception 'Forbidden' using errcode='42501';end if;
 update public.organization_members m set status=m.status where m.organization_id=p_org and m.user_id=r.user_id;
 select * into r from sv_private.shift_absences x where x.organization_id=p_org and x.id=p_absence for update;
 if r.withdrawn_at is not null then return;end if;
 update sv_private.shift_absences set withdrawn_at=clock_timestamp(),withdrawn_by=auth.uid() where id=r.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'withdraw','shift_absence',r.id::text,jsonb_build_object('site_id',r.site_id,'shift_id',r.shift_id));
end $$;

-- A bounded site view; totals are calculated before limiting visible rows.
create function public.list_shift_absences(p_org uuid,p_site uuid,p_from date,p_to date)
returns table(shift_id uuid,absence_id uuid,display_name text,post_name text,starts_at timestamptz,ends_at timestamptz,time_zone text,category text,state text,can_record boolean,can_substitute boolean,total_absences bigint,total_unexcused bigint,total_open bigint,total_conflicts bigint,total_replaced bigint)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.substitution_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_from is null or p_to is null or not isfinite(p_from) or not isfinite(p_to) or p_to<p_from or p_to-p_from>30 or p_from<current_date-90 or p_to>current_date+180 then raise exception 'Invalid absence range' using errcode='22023';end if;
 return query with base as (
  select s.id as sid,a.id as aid,p.display_name as person,t.name as post,s.starts_at as starts,s.ends_at as ends,s.time_zone as zone,a.category as kind,
  case when a.id is null then 'none' when a.withdrawn_at is not null then 'withdrawn'
    when sv_private.absence_has_evidence(s) then 'conflict'
    when exists(select 1 from sv_private.shift_substitutions r join sv_private.work_shifts n on n.organization_id=r.organization_id and n.id=r.replacement_shift_id
       where r.organization_id=p_org and r.original_shift_id=s.id and r.status='approved' and n.cancelled_at is null
       and not exists(select 1 from sv_private.shift_absences na where na.organization_id=n.organization_id and na.shift_id=n.id and na.withdrawn_at is null)) then 'replaced'
    when s.cancelled_at is not null then 'cancelled' else 'open' end as state_value,
  (a.id is null or a.withdrawn_at is not null) and s.cancelled_at is null and not sv_private.absence_has_evidence(s) as recordable,
  s.cancelled_at is null and s.starts_at>statement_timestamp() and not sv_private.absence_has_evidence(s) as substitutable
  from sv_private.work_shifts s join sv_private.personnel_profiles p on p.organization_id=s.organization_id and p.user_id=s.user_id
  join public.posts t on t.organization_id=s.organization_id and t.site_id=s.site_id and t.id=s.post_id
  left join lateral (select x.* from sv_private.shift_absences x where x.organization_id=s.organization_id and x.shift_id=s.id order by (x.withdrawn_at is null) desc,x.recorded_at desc,x.id limit 1) a on true
  where s.organization_id=p_org and s.site_id=p_site and s.starts_at>=(p_from::timestamp at time zone 'UTC') and s.starts_at<((p_to+1)::timestamp at time zone 'UTC')
 )
 select b.sid,b.aid,b.person,b.post,b.starts,b.ends,b.zone,b.kind,b.state_value,b.recordable,b.substitutable,
 count(*) filter(where b.state_value not in ('none','withdrawn')) over(),
 count(*) filter(where b.state_value not in ('none','withdrawn','conflict') and b.kind='unexcused') over(),
 count(*) filter(where b.state_value='open') over(),count(*) filter(where b.state_value='conflict') over(),count(*) filter(where b.state_value='replaced') over()
 from base b order by (b.state_value in ('open','conflict')) desc,b.starts,b.sid limit 200;
end $$;

-- Preserve attendance evidence as the authoritative record. Projected staffing excludes
-- unwithdrawn declarations without a confirmed attendance event.
create or replace function public.coverage_forecast(p_org uuid,p_site uuid,p_post uuid,p_from date)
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
  and (not exists(select 1 from sv_private.shift_absences a where a.organization_id=p_org and a.shift_id=s.id and a.withdrawn_at is null)
   or exists(select 1 from sv_private.attendance_events e where e.organization_id=p_org and e.shift_id=s.id))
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

revoke all on function sv_private.absence_has_evidence(sv_private.work_shifts) from public,anon,authenticated,service_role;
revoke all on function public.record_shift_absence(uuid,uuid,text),public.withdraw_shift_absence(uuid,uuid),public.list_shift_absences(uuid,uuid,date,date) from public,anon,authenticated,service_role;
grant execute on function public.record_shift_absence(uuid,uuid,text),public.withdraw_shift_absence(uuid,uuid),public.list_shift_absences(uuid,uuid,date,date) to authenticated;
commit;
