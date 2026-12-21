-- F04.04: incident reports and append-only resolution timeline.
begin;
create table sv_private.incidents (
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,post_id uuid not null,
 shift_id uuid not null,reported_by uuid not null,request_id uuid not null,
 category text not null check(category in ('access','property','safety','other')),
 severity text not null check(severity in ('low','medium','high')),
 title text not null check(char_length(btrim(title,E' \t\n\r')) between 1 and 120),
 description text not null check(char_length(btrim(description,E' \t\n\r')) between 1 and 2000),
 status text not null default 'open' check(status in ('open','in_review','resolved')),
 reported_at timestamptz not null default clock_timestamp(),
 unique(organization_id,id),unique(organization_id,reported_by,request_id),
 foreign key(organization_id,site_id,post_id) references public.posts(organization_id,site_id,id),
 foreign key(organization_id,shift_id,reported_by) references sv_private.work_shifts(organization_id,id,user_id)
);
create table sv_private.incident_transitions (
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,incident_id uuid not null,actor_user_id uuid not null,request_id uuid not null,
 previous_status text not null,new_status text not null,note text not null check(char_length(btrim(note,E' \t\n\r')) between 1 and 1000),
 recorded_at timestamptz not null default clock_timestamp(),
 unique(organization_id,actor_user_id,request_id),
 foreign key(organization_id,incident_id) references sv_private.incidents(organization_id,id),
 foreign key(organization_id,actor_user_id) references public.organization_members(organization_id,user_id),
 check((previous_status='open' and new_status='in_review') or (previous_status='in_review' and new_status='resolved'))
);
create index incidents_by_site on sv_private.incidents(organization_id,site_id,reported_at desc,id);
create index incidents_by_actor on sv_private.incidents(organization_id,reported_by,reported_at desc,id);
create index incident_timeline on sv_private.incident_transitions(organization_id,incident_id,recorded_at,id);
alter table sv_private.incidents enable row level security;
alter table sv_private.incident_transitions enable row level security;
revoke all on sv_private.incidents,sv_private.incident_transitions from public,anon,authenticated,service_role;

create function public.report_incident(p_org uuid,p_shift uuid,p_request uuid,p_category text,p_severity text,p_title text,p_description text)
returns uuid language plpgsql security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;i sv_private.incidents%rowtype;
 v_title text:=btrim(p_title,E' \t\n\r');v_description text:=btrim(p_description,E' \t\n\r');
begin
 if p_shift is null or p_request is null or p_category is null or p_category not in ('access','property','safety','other')
 or p_severity is null or p_severity not in ('low','medium','high') or v_title is null or char_length(v_title) not between 1 and 120
 or v_description is null or char_length(v_description) not between 1 and 2000 then raise exception 'Invalid incident' using errcode='22023';end if;
 s:=sv_private.visitor_lock_shift(p_org,p_shift);
 select * into i from sv_private.incidents x where x.organization_id=p_org and x.reported_by=auth.uid() and x.request_id=p_request;
 if found then
  if i.shift_id<>p_shift or i.category<>p_category or i.severity<>p_severity or i.title<>v_title or i.description<>v_description then raise exception 'Request conflict' using errcode='22023';end if;
  return i.id;
 end if;
 if not sv_private.patrol_shift_open(s,clock_timestamp()) then raise exception 'Shift closed' using errcode='55000';end if;
 insert into sv_private.incidents(organization_id,site_id,post_id,shift_id,reported_by,request_id,category,severity,title,description)
 values(p_org,s.site_id,s.post_id,s.id,auth.uid(),p_request,p_category,p_severity,v_title,v_description) returning * into i;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'insert','incidents',i.id::text,jsonb_build_object('site_id',s.site_id,'post_id',s.post_id,'shift_id',s.id,'category',p_category,'severity',p_severity,'status','open'));
 return i.id;
end $$;

create function public.transition_incident(p_org uuid,p_incident uuid,p_request uuid,p_expected text,p_next text,p_note text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare i sv_private.incidents%rowtype;t sv_private.incident_transitions%rowtype;v_note text:=btrim(p_note,E' \t\n\r');
begin
 if p_incident is null or p_request is null or p_expected is null or p_next is null or
 not ((p_expected='open' and p_next='in_review') or (p_expected='in_review' and p_next='resolved'))
 or v_note is null or char_length(v_note) not between 1 and 1000 then raise exception 'Invalid transition' using errcode='22023';end if;
 if not sv_private.has_role(p_org,array['owner','admin','supervisor']) then raise exception 'Forbidden' using errcode='42501';end if;
 -- Serialize actor requests and lock membership before the incident to preserve revocation.
 perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() for update;
 select * into i from sv_private.incidents x where x.organization_id=p_org and x.id=p_incident for update;
 if not found or not sv_private.instruction_can_supervise(p_org,i.site_id) then raise exception 'Forbidden incident' using errcode='42501';end if;
 if sv_private.has_role(p_org,array['supervisor']) then
  perform 1 from public.site_assignments a where a.organization_id=p_org and a.user_id=auth.uid() and a.site_id=i.site_id for key share;
  if not found then raise exception 'Assignment withdrawn' using errcode='42501';end if;
 end if;
 select * into t from sv_private.incident_transitions x where x.organization_id=p_org and x.actor_user_id=auth.uid() and x.request_id=p_request;
 if found then
  if t.incident_id<>p_incident or t.previous_status<>p_expected or t.new_status<>p_next or t.note<>v_note then raise exception 'Request conflict' using errcode='22023';end if;
 else
  if i.status<>p_expected then raise exception 'Incident changed' using errcode='40001';end if;
  insert into sv_private.incident_transitions(organization_id,incident_id,actor_user_id,request_id,previous_status,new_status,note)
  values(p_org,i.id,auth.uid(),p_request,p_expected,p_next,v_note) returning * into t;
  update sv_private.incidents set status=p_next where organization_id=p_org and id=i.id;
  insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
  values(p_org,'tenant',auth.uid(),'update','incidents',i.id::text,jsonb_build_object('site_id',i.site_id,'transition_id',t.id,'previous_status',p_expected,'new_status',p_next));
 end if;
 return jsonb_build_object('transition_id',t.id,'incident_id',t.incident_id,'status',t.new_status,'recorded_at',t.recorded_at);
end $$;

create function public.list_incidents(p_org uuid,p_site uuid,p_own boolean,p_state text,p_offset integer)
returns table(incident_id uuid,site_name text,post_name text,category text,severity text,title text,description text,status text,reported_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if p_own is null or p_state is null or p_state not in ('all','open','in_review','resolved') or p_offset is null or p_offset<0 or p_offset>100000 then raise exception 'Invalid filters' using errcode='22023';end if;
 if p_own then
  if p_site is not null or not sv_private.patrol_is_operator(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 elsif p_site is null or not sv_private.instruction_can_supervise(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 return query select i.id,s.name,p.name,i.category,i.severity,i.title,i.description,i.status,i.reported_at from sv_private.incidents i
 join public.sites s on s.organization_id=i.organization_id and s.id=i.site_id
 join public.posts p on p.organization_id=i.organization_id and p.site_id=i.site_id and p.id=i.post_id
 where i.organization_id=p_org and ((p_own and i.reported_by=auth.uid()) or (not p_own and i.site_id=p_site))
 and (p_state='all' or i.status=p_state)
 order by i.reported_at desc,i.id offset p_offset limit 21;
end $$;

create function public.list_incident_transitions(p_org uuid,p_incident uuid)
returns table(transition_id uuid,previous_status text,new_status text,note text,recorded_at timestamptz,actor_user_id uuid)
language plpgsql stable security definer set search_path='' as $$
declare i sv_private.incidents%rowtype;
begin
 select * into i from sv_private.incidents x where x.organization_id=p_org and x.id=p_incident;
 if not found or not sv_private.instruction_can_supervise(p_org,i.site_id) then raise exception 'Forbidden incident' using errcode='42501';end if;
 return query select t.id,t.previous_status,t.new_status,t.note,t.recorded_at,t.actor_user_id from sv_private.incident_transitions t
 where t.organization_id=p_org and t.incident_id=p_incident order by t.recorded_at,t.id;
end $$;
revoke all on function public.report_incident(uuid,uuid,uuid,text,text,text,text),public.transition_incident(uuid,uuid,uuid,text,text,text),public.list_incidents(uuid,uuid,boolean,text,integer),public.list_incident_transitions(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.report_incident(uuid,uuid,uuid,text,text,text,text),public.transition_incident(uuid,uuid,uuid,text,text,text),public.list_incidents(uuid,uuid,boolean,text,integer),public.list_incident_transitions(uuid,uuid) to authenticated;
commit;
