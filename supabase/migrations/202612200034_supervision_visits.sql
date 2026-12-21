-- F09.02: planning and tracking supervisor visits; no GPS, no attendance.
begin;
alter table sv_private.supervision_records add constraint supervision_records_org_site_id_key unique(organization_id,site_id,id);
create table sv_private.supervision_visits(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,request_id uuid not null,
 supervisor_id uuid not null,starts_at timestamptz not null,ends_at timestamptz not null,time_zone text not null,
 created_at timestamptz not null default clock_timestamp(),created_by uuid not null,
 cancelled_at timestamptz,cancelled_by uuid,
 completed_at timestamptz,report_id uuid,
 foreign key(organization_id,site_id) references public.sites(organization_id,id),
 foreign key(organization_id,site_id,report_id) references sv_private.supervision_records(organization_id,site_id,id),
 unique(organization_id,request_id),unique(report_id),
 check(isfinite(starts_at) and isfinite(ends_at) and ends_at>starts_at and ends_at-starts_at<=interval '24 hours'),
 check((cancelled_at is null)=(cancelled_by is null)),
 check((completed_at is null)=(report_id is null)),
 check(cancelled_at is null or completed_at is null),
 check(completed_at is null or completed_at>=starts_at)
);
create index supervision_visits_by_site on sv_private.supervision_visits(organization_id,site_id,starts_at desc,id desc);
create index supervision_visits_by_supervisor on sv_private.supervision_visits(organization_id,supervisor_id,starts_at,ends_at) where cancelled_at is null and completed_at is null;
alter table sv_private.supervision_visits enable row level security;
revoke all on sv_private.supervision_visits from public,anon,authenticated,service_role;

create function sv_private.lock_supervision_visit_scope(p_org uuid,p_site uuid) returns text
language plpgsql set search_path='' as $$
declare v_role text;
begin
 select m.role into v_role from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() and m.status='active' for share;
 perform 1 from public.organizations o where o.id=p_org and o.status='active' for share;
 if not found or v_role is null or v_role not in ('owner','admin','supervisor') then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='supervision' and m.enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.sites s where s.organization_id=p_org and s.id=p_site for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if v_role='supervisor' then
  perform 1 from public.site_assignments a where a.organization_id=p_org and a.site_id=p_site and a.user_id=auth.uid() for share;
  if not found then raise exception 'Forbidden' using errcode='42501';end if;
 end if;
 if not sv_private.supervision_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 return v_role;
end $$;

create function public.list_supervision_candidates(p_org uuid,p_site uuid,p_after uuid)
returns table(user_id uuid,display_name text)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.supervision_access(p_org,p_site) or not sv_private.has_role(p_org,array['owner','admin']) then raise exception 'Forbidden' using errcode='42501';end if;
 return query select m.user_id,p.display_name from public.organization_members m
 join public.site_assignments a on a.organization_id=m.organization_id and a.user_id=m.user_id and a.site_id=p_site
 join auth.users u on u.id=m.user_id and u.email_confirmed_at is not null and u.email is not null
 left join sv_private.personnel_profiles p on p.organization_id=m.organization_id and p.user_id=m.user_id
 where m.organization_id=p_org and m.status='active' and m.role='supervisor' and (p_after is null or m.user_id>p_after)
 order by m.user_id limit 100;
end $$;

create function public.plan_supervision_visit(p_org uuid,p_site uuid,p_supervisor uuid,p_request uuid,p_start timestamp,p_end timestamp,p_zone text)
returns uuid language plpgsql security definer set search_path='' as $$
declare v_start timestamptz;v_end timestamptz;v_now timestamptz;v_id uuid;r sv_private.supervision_visits%rowtype;
begin
 if sv_private.lock_supervision_visit_scope(p_org,p_site) not in ('owner','admin') then raise exception 'Forbidden' using errcode='42501';end if;
 if p_request is null or p_supervisor is null then raise exception 'Invalid visit' using errcode='22023';end if;
 v_start:=sv_private.shift_instant(p_start,p_zone);v_end:=sv_private.shift_instant(p_end,p_zone);
 -- Serialize scheduling across all sites for the same supervisor, including snapshot isolation.
 update public.organization_members m set status=m.status where m.organization_id=p_org and m.user_id=p_supervisor and m.role='supervisor' and m.status='active';
 if not found then raise exception 'Invalid supervisor' using errcode='22023';end if;
 perform 1 from auth.users u where u.id=p_supervisor and u.email_confirmed_at is not null and u.email is not null for share;
 if not found then raise exception 'Invalid supervisor' using errcode='22023';end if;
 perform 1 from public.site_assignments a where a.organization_id=p_org and a.site_id=p_site and a.user_id=p_supervisor for share;
 if not found then raise exception 'Invalid supervisor' using errcode='22023';end if;
 select * into r from sv_private.supervision_visits v where v.organization_id=p_org and v.request_id=p_request;
 if found then
  if (r.site_id,r.supervisor_id,r.created_by,r.starts_at,r.ends_at,r.time_zone) is not distinct from (p_site,p_supervisor,auth.uid(),v_start,v_end,p_zone) then return r.id;end if;
  raise exception 'Request already used' using errcode='22023';
 end if;
 v_now:=clock_timestamp();
 if v_start<v_now-interval '5 minutes' or v_start>v_now+interval '180 days' or v_end<=v_now or v_end<=v_start or v_end-v_start>interval '24 hours' then raise exception 'Invalid visit range' using errcode='22023';end if;
 if exists(select 1 from sv_private.supervision_visits v where v.organization_id=p_org and v.supervisor_id=p_supervisor and v.cancelled_at is null and v.completed_at is null and v.starts_at<v_end and v.ends_at>v_start) then raise exception 'Overlapping visit' using errcode='23P01';end if;
 insert into sv_private.supervision_visits(organization_id,site_id,supervisor_id,request_id,starts_at,ends_at,time_zone,created_by)
 values(p_org,p_site,p_supervisor,p_request,v_start,v_end,p_zone,auth.uid()) returning id into v_id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'plan','supervision_visit',v_id::text,jsonb_build_object('site_id',p_site));
 return v_id;
end $$;

create function public.cancel_supervision_visit(p_org uuid,p_site uuid,p_visit uuid) returns void
language plpgsql security definer set search_path='' as $$
declare r sv_private.supervision_visits%rowtype;
begin
 if sv_private.lock_supervision_visit_scope(p_org,p_site) not in ('owner','admin') then raise exception 'Forbidden' using errcode='42501';end if;
 select * into r from sv_private.supervision_visits v where v.organization_id=p_org and v.site_id=p_site and v.id=p_visit for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if r.completed_at is not null then raise exception 'Completed visit' using errcode='55000';end if;
 if r.cancelled_at is not null then return;end if;
 update sv_private.supervision_visits v set cancelled_at=clock_timestamp(),cancelled_by=auth.uid() where v.id=r.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'cancel','supervision_visit',r.id::text,jsonb_build_object('site_id',p_site));
end $$;

create function public.complete_supervision_visit(p_org uuid,p_site uuid,p_visit uuid,p_request uuid,p_presence text,p_uniform text,p_logbook text,p_equipment text,p_site_condition text)
returns uuid language plpgsql security definer set search_path='' as $$
declare r sv_private.supervision_visits%rowtype;s sv_private.supervision_records%rowtype;v_report uuid;v_now timestamptz;
begin
 if sv_private.lock_supervision_visit_scope(p_org,p_site)<>'supervisor' then raise exception 'Forbidden' using errcode='42501';end if;
 select * into r from sv_private.supervision_visits v where v.organization_id=p_org and v.site_id=p_site and v.id=p_visit and v.supervisor_id=auth.uid() for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if p_request is null or exists(select 1 from unnest(array[p_presence,p_uniform,p_logbook,p_equipment,p_site_condition]) x where x is null or x not in ('ok','issue','not_checked'))
 or array[p_presence,p_uniform,p_logbook,p_equipment,p_site_condition]=array['not_checked','not_checked','not_checked','not_checked','not_checked']
 then raise exception 'Invalid checklist' using errcode='22023';end if;
 if r.completed_at is not null then
  select * into s from sv_private.supervision_records x where x.id=r.report_id and x.organization_id=p_org and x.site_id=p_site;
  if (s.request_id,s.actor_user_id,s.presence,s.uniform,s.logbook,s.equipment,s.site_condition) is not distinct from
    (p_request,auth.uid(),p_presence,p_uniform,p_logbook,p_equipment,p_site_condition) then return s.id;end if;
  raise exception 'Visit already completed' using errcode='55000';
 end if;
 v_now:=clock_timestamp();
 if r.cancelled_at is not null or v_now<r.starts_at then raise exception 'Visit unavailable' using errcode='55000';end if;
 -- Create a dedicated immutable report, never attach a pre-existing standalone report.
 insert into sv_private.supervision_records(organization_id,site_id,request_id,actor_user_id,actor_role,presence,uniform,logbook,equipment,site_condition)
 values(p_org,p_site,p_request,auth.uid(),'supervisor',p_presence,p_uniform,p_logbook,p_equipment,p_site_condition)
 on conflict(organization_id,request_id) do nothing returning id into v_report;
 if v_report is null then raise exception 'Request already used' using errcode='22023';end if;
 update sv_private.supervision_visits v set completed_at=v_now,report_id=v_report where v.id=r.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details) values
 (p_org,'tenant',auth.uid(),'submit','supervision_record',v_report::text,jsonb_build_object('site_id',p_site)),
 (p_org,'tenant',auth.uid(),'complete','supervision_visit',r.id::text,jsonb_build_object('site_id',p_site,'report_id',v_report));
 return v_report;
end $$;

create function public.list_supervision_visits(p_org uuid,p_site uuid,p_after uuid)
returns table(visit_id uuid,supervisor_id uuid,display_name text,starts_at timestamptz,ends_at timestamptz,time_zone text,state text,completed_at timestamptz,report_id uuid)
language plpgsql stable security definer set search_path='' as $$
declare cursor_at timestamptz;v_manager boolean;
begin
 if not sv_private.supervision_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 v_manager:=sv_private.has_role(p_org,array['owner','admin']);
 if p_after is not null then
  select v.starts_at into cursor_at from sv_private.supervision_visits v where v.organization_id=p_org and v.site_id=p_site and v.id=p_after and (v_manager or v.supervisor_id=auth.uid());
  if not found then raise exception 'Invalid cursor' using errcode='22023';end if;
 end if;
 return query select v.id,v.supervisor_id,p.display_name,v.starts_at,v.ends_at,v.time_zone,
 case when v.cancelled_at is not null then 'cancelled' when v.completed_at is not null then case when v.completed_at>=v.ends_at then 'completed_late' else 'completed' end
 when statement_timestamp()>=v.ends_at then 'overdue' when statement_timestamp()>=v.starts_at then 'active' else 'planned' end,
 v.completed_at,v.report_id
 from sv_private.supervision_visits v left join sv_private.personnel_profiles p on p.organization_id=v.organization_id and p.user_id=v.supervisor_id
 where v.organization_id=p_org and v.site_id=p_site and (v_manager or v.supervisor_id=auth.uid())
 and (p_after is null or (v.starts_at,v.id)<(cursor_at,p_after))
 order by v.starts_at desc,v.id desc limit 100;
end $$;
revoke all on function sv_private.lock_supervision_visit_scope(uuid,uuid),
 public.list_supervision_candidates(uuid,uuid,uuid),public.plan_supervision_visit(uuid,uuid,uuid,uuid,timestamp,timestamp,text),
 public.cancel_supervision_visit(uuid,uuid,uuid),public.complete_supervision_visit(uuid,uuid,uuid,uuid,text,text,text,text,text),
 public.list_supervision_visits(uuid,uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.list_supervision_candidates(uuid,uuid,uuid),public.plan_supervision_visit(uuid,uuid,uuid,uuid,timestamp,timestamp,text),
 public.cancel_supervision_visit(uuid,uuid,uuid),public.complete_supervision_visit(uuid,uuid,uuid,uuid,text,text,text,text,text),
 public.list_supervision_visits(uuid,uuid,uuid) to authenticated;
commit;
