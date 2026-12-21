-- F04.03: manual visitor register, guarded scope and atomic entry/exit.
begin;
create table sv_private.visitor_visits (
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,post_id uuid not null,
 visitor_name text not null check(char_length(btrim(visitor_name,E' \t\n\r')) between 1 and 120),
 purpose text not null check(purpose in ('meeting','delivery','service','other')),
 entry_shift_id uuid not null,entry_user_id uuid not null,entry_request uuid not null,entered_at timestamptz not null default clock_timestamp(),
 exit_shift_id uuid,exit_user_id uuid,exit_request uuid,exited_at timestamptz,
 unique(organization_id,entry_user_id,entry_request),
 unique(organization_id,exit_user_id,exit_request),
 foreign key(organization_id,site_id,post_id) references public.posts(organization_id,site_id,id),
 foreign key(organization_id,entry_shift_id,entry_user_id) references sv_private.work_shifts(organization_id,id,user_id),
 foreign key(organization_id,exit_shift_id,exit_user_id) references sv_private.work_shifts(organization_id,id,user_id),
 check((exit_shift_id is null and exit_user_id is null and exit_request is null and exited_at is null)
 or (exit_shift_id is not null and exit_user_id is not null and exit_request is not null and exited_at is not null and exited_at>=entered_at))
);
create index visits_site_history on sv_private.visitor_visits(organization_id,site_id,entered_at desc,id);
create index visits_open_post on sv_private.visitor_visits(organization_id,site_id,post_id,entered_at desc,id) where exited_at is null;
alter table sv_private.visitor_visits enable row level security;
revoke all on sv_private.visitor_visits from public,anon,authenticated,service_role;

create function sv_private.visitor_lock_shift(p_org uuid,p_shift uuid) returns sv_private.work_shifts
language plpgsql security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;
begin
 perform sv_private.patrol_lock_actor(p_org);
 select * into s from sv_private.work_shifts x where x.organization_id=p_org and x.id=p_shift and x.user_id=auth.uid() for update;
 if not found then raise exception 'Forbidden shift' using errcode='42501';end if;
 perform sv_private.patrol_require_assignment(s);
 perform 1 from sv_private.personnel_profiles x where x.organization_id=p_org and x.user_id=auth.uid() for share;
 if not sv_private.patrol_is_operator(p_org) then raise exception 'Forbidden operator' using errcode='42501';end if;
 return s;
end $$;
revoke all on function sv_private.visitor_lock_shift(uuid,uuid) from public,anon,authenticated,service_role;

create function public.register_visitor_entry(p_org uuid,p_shift uuid,p_request uuid,p_name text,p_purpose text)
returns uuid language plpgsql security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;v sv_private.visitor_visits%rowtype;
 v_name text:=btrim(p_name,E' \t\n\r');
begin
 if p_shift is null or p_request is null or v_name is null or char_length(v_name) not between 1 and 120 or p_purpose is null
 or p_purpose not in ('meeting','delivery','service','other') then raise exception 'Invalid visitor' using errcode='22023';end if;
 s:=sv_private.visitor_lock_shift(p_org,p_shift);
 select * into v from sv_private.visitor_visits x where x.organization_id=p_org and x.entry_user_id=auth.uid() and x.entry_request=p_request;
 if found then
  if v.entry_shift_id<>p_shift or v.visitor_name<>v_name or v.purpose<>p_purpose then raise exception 'Request conflict' using errcode='22023';end if;
  return v.id;
 end if;
 if not sv_private.patrol_shift_open(s,clock_timestamp()) then raise exception 'Shift closed' using errcode='55000';end if;
 insert into sv_private.visitor_visits(organization_id,site_id,post_id,visitor_name,purpose,entry_shift_id,entry_user_id,entry_request)
 values(p_org,s.site_id,s.post_id,v_name,p_purpose,s.id,auth.uid(),p_request) returning * into v;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'insert','visitor_visits',v.id::text,jsonb_build_object('site_id',s.site_id,'post_id',s.post_id,'shift_id',s.id,'event','entry'));
 return v.id;
end $$;

create function public.register_visitor_exit(p_org uuid,p_shift uuid,p_visit uuid,p_request uuid)
returns timestamptz language plpgsql security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;v sv_private.visitor_visits%rowtype;v_time timestamptz;
begin
 if p_shift is null or p_visit is null or p_request is null then raise exception 'Invalid exit' using errcode='22023';end if;
 s:=sv_private.visitor_lock_shift(p_org,p_shift);
 select * into v from sv_private.visitor_visits x where x.organization_id=p_org and x.id=p_visit and x.site_id=s.site_id and x.post_id=s.post_id for update;
 if not found then raise exception 'Forbidden visit' using errcode='42501';end if;
 if v.exited_at is not null then
  if v.exit_user_id=auth.uid() and v.exit_request=p_request and v.exit_shift_id=p_shift then return v.exited_at;end if;
  raise exception 'Visit already closed' using errcode='55000';
 end if;
 if not sv_private.patrol_shift_open(s,clock_timestamp()) then raise exception 'Shift closed' using errcode='55000';end if;
 if exists(select 1 from sv_private.visitor_visits x where x.organization_id=p_org and x.exit_user_id=auth.uid() and x.exit_request=p_request) then raise exception 'Request conflict' using errcode='22023';end if;
 v_time:=clock_timestamp();
 update sv_private.visitor_visits set exit_shift_id=s.id,exit_user_id=auth.uid(),exit_request=p_request,exited_at=v_time where organization_id=p_org and id=v.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'update','visitor_visits',v.id::text,jsonb_build_object('site_id',s.site_id,'post_id',s.post_id,'shift_id',s.id,'event','exit'));
 return v_time;
end $$;

create function public.list_visitors_on_shift(p_org uuid,p_shift uuid,p_offset integer)
returns table(visit_id uuid,visitor_name text,purpose text,entered_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;
begin
 if p_offset is null or p_offset<0 or p_offset>100000 then raise exception 'Invalid page' using errcode='22023';end if;
 if not sv_private.patrol_is_operator(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into s from sv_private.work_shifts x where x.organization_id=p_org and x.id=p_shift and x.user_id=auth.uid();
 if not found or not sv_private.patrol_has_assignment(s) or not sv_private.patrol_shift_open(s,clock_timestamp()) then raise exception 'Forbidden shift' using errcode='42501';end if;
 return query select v.id,v.visitor_name,v.purpose,v.entered_at from sv_private.visitor_visits v
 where v.organization_id=p_org and v.site_id=s.site_id and v.post_id=s.post_id and v.exited_at is null
 order by v.entered_at desc,v.id offset p_offset limit 21;
end $$;

create function public.list_site_visitors(p_org uuid,p_site uuid,p_state text,p_offset integer)
returns table(visit_id uuid,visitor_name text,purpose text,post_name text,entered_at timestamptz,exited_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if p_site is null or not sv_private.instruction_can_supervise(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_state is null or p_state not in ('all','open','closed') or p_offset is null or p_offset<0 or p_offset>100000 then raise exception 'Invalid filters' using errcode='22023';end if;
 return query select v.id,v.visitor_name,v.purpose,p.name,v.entered_at,v.exited_at from sv_private.visitor_visits v
 join public.posts p on p.organization_id=v.organization_id and p.site_id=v.site_id and p.id=v.post_id
 where v.organization_id=p_org and v.site_id=p_site and (p_state='all' or (p_state='open' and v.exited_at is null) or (p_state='closed' and v.exited_at is not null))
 order by v.entered_at desc,v.id offset p_offset limit 21;
end $$;
revoke all on function public.register_visitor_entry(uuid,uuid,uuid,text,text),public.register_visitor_exit(uuid,uuid,uuid,uuid),public.list_visitors_on_shift(uuid,uuid,integer),public.list_site_visitors(uuid,uuid,text,integer) from public,anon,authenticated,service_role;
grant execute on function public.register_visitor_entry(uuid,uuid,uuid,text,text),public.register_visitor_exit(uuid,uuid,uuid,uuid),public.list_visitors_on_shift(uuid,uuid,integer),public.list_site_visitors(uuid,uuid,text,integer) to authenticated;
commit;
