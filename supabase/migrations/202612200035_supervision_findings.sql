-- F09.03: findings linked to observed checklist items; corrective workflow.
begin;
create table sv_private.supervision_findings(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,report_id uuid not null,
 item text not null check(item in ('presence','uniform','logbook','equipment','site_condition')),
 severity text not null check(severity in ('low','medium','high')),
 description text not null check(char_length(description) between 1 and 500 and description=btrim(description) and description !~ '[[:cntrl:]]'),
 reporter_id uuid not null,created_by uuid not null,created_at timestamptz not null default clock_timestamp(),
 revision integer not null default 0 check(revision>=0),
 state text not null default 'open' check(state in ('open','assigned','submitted','closed')),
 responsible_id uuid,action_description text,due_at timestamptz,due_zone text,
 updated_at timestamptz not null default clock_timestamp(),last_note text,
 foreign key(organization_id,site_id,report_id) references sv_private.supervision_records(organization_id,site_id,id),
 unique(organization_id,report_id,item),unique(organization_id,site_id,id),
 check((state='open' and responsible_id is null and action_description is null and due_at is null and due_zone is null and last_note is null)
 or (state<>'open' and responsible_id is not null and action_description is not null and due_at is not null and isfinite(due_at) and due_zone is not null and last_note is not null)),
 check(action_description is null or (char_length(action_description) between 1 and 500 and action_description=btrim(action_description) and action_description !~ '[[:cntrl:]]')),
 check(last_note is null or (char_length(last_note) between 1 and 500 and last_note=btrim(last_note) and last_note !~ '[[:cntrl:]]'))
);
create index supervision_findings_by_site on sv_private.supervision_findings(organization_id,site_id,created_at desc,id desc);
create table sv_private.supervision_finding_events(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,finding_id uuid not null,
 request_id uuid not null,expected_revision integer not null check(expected_revision>=0),actor_id uuid not null,action text not null check(action in ('assign','submit','verify','reopen')),
 note text not null check(char_length(note) between 1 and 500 and note=btrim(note) and note !~ '[[:cntrl:]]'),
 responsible_id uuid,due_at timestamptz,due_zone text,created_at timestamptz not null default clock_timestamp(),
 foreign key(organization_id,site_id,finding_id) references sv_private.supervision_findings(organization_id,site_id,id),
 unique(organization_id,request_id),unique(finding_id,expected_revision),
 check((action='assign' and responsible_id is not null and due_at is not null and isfinite(due_at) and due_zone is not null)
    or (action<>'assign' and responsible_id is null and due_at is null and due_zone is null))
);
create index supervision_finding_events_by_finding on sv_private.supervision_finding_events(organization_id,finding_id,created_at,id);
alter table sv_private.supervision_findings enable row level security;
alter table sv_private.supervision_finding_events enable row level security;
revoke all on sv_private.supervision_findings,sv_private.supervision_finding_events from public,anon,authenticated,service_role;

create function sv_private.supervision_issue_items(r sv_private.supervision_records) returns text[]
language sql immutable strict set search_path='' as $$
 select array_remove(array[case when (r).presence='issue' then 'presence' end,case when (r).uniform='issue' then 'uniform' end,
 case when (r).logbook='issue' then 'logbook' end,case when (r).equipment='issue' then 'equipment' end,
 case when (r).site_condition='issue' then 'site_condition' end],null)
$$;
create function public.get_supervision_finding_source(p_org uuid,p_site uuid,p_report uuid)
returns table(report_id uuid,created_at timestamptz,issue_items text[])
language plpgsql stable security definer set search_path='' as $$
declare r sv_private.supervision_records%rowtype;
begin
 if not sv_private.supervision_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into r from sv_private.supervision_records s where s.organization_id=p_org and s.site_id=p_site and s.id=p_report
 and (sv_private.has_role(p_org,array['owner','admin']) or s.actor_user_id=auth.uid());
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 return query select r.id,r.created_at,sv_private.supervision_issue_items(r);
end $$;

create function public.create_supervision_finding(p_org uuid,p_site uuid,p_report uuid,p_item text,p_severity text,p_description text) returns uuid
language plpgsql security definer set search_path='' as $$
declare v_role text;r sv_private.supervision_records%rowtype;f sv_private.supervision_findings%rowtype;
 v_description text:=btrim(p_description);v_id uuid;
begin
 v_role:=sv_private.lock_supervision_visit_scope(p_org,p_site);
 select * into r from sv_private.supervision_records s where s.organization_id=p_org and s.site_id=p_site and s.id=p_report
 and (v_role in ('owner','admin') or s.actor_user_id=auth.uid());
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if p_item is null or not(p_item=any(sv_private.supervision_issue_items(r))) or p_severity is null or p_severity not in ('low','medium','high')
 or v_description is null or char_length(v_description) not between 1 and 500 or v_description ~ '[[:cntrl:]]'
 then raise exception 'Invalid finding' using errcode='22023';end if;
 insert into sv_private.supervision_findings(organization_id,site_id,report_id,item,severity,description,reporter_id,created_by)
 values(p_org,p_site,p_report,p_item,p_severity,v_description,r.actor_user_id,auth.uid())
 on conflict(organization_id,report_id,item) do nothing returning id into v_id;
 if v_id is null then
  select * into f from sv_private.supervision_findings x where x.organization_id=p_org and x.report_id=p_report and x.item=p_item;
  if (f.created_by,f.severity,f.description) is not distinct from (auth.uid(),p_severity,v_description) then return f.id;end if;
  raise exception 'Finding already registered' using errcode='23505';
 end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'create','supervision_finding',v_id::text,jsonb_build_object('site_id',p_site,'report_id',p_report));
 return v_id;
end $$;

create function public.transition_supervision_finding(p_org uuid,p_site uuid,p_finding uuid,p_request uuid,p_action text,p_note text,p_responsible uuid,p_due timestamp,p_zone text,p_expected_revision integer) returns uuid
language plpgsql security definer set search_path='' as $$
declare v_role text;f sv_private.supervision_findings%rowtype;e sv_private.supervision_finding_events%rowtype;
 v_note text:=btrim(p_note);v_due timestamptz;v_id uuid;v_now timestamptz;
begin
 v_role:=sv_private.lock_supervision_visit_scope(p_org,p_site);
 if p_action is null or p_action not in ('assign','submit','verify','reopen') or p_request is null or p_expected_revision is null or p_expected_revision<0 or v_note is null or char_length(v_note) not between 1 and 500 or v_note ~ '[[:cntrl:]]' then raise exception 'Invalid transition' using errcode='22023';end if;
 if (p_action='submit' and v_role<>'supervisor') or (p_action<>'submit' and v_role not in ('owner','admin')) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into f from sv_private.supervision_findings x where x.organization_id=p_org and x.site_id=p_site and x.id=p_finding for update;
 if not found or (p_action='submit' and f.responsible_id is distinct from auth.uid()) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_action='assign' then
  if p_responsible is null or p_due is null or p_zone is null then raise exception 'Invalid assignment' using errcode='22023';end if;
  v_due:=sv_private.shift_instant(p_due,p_zone);
 else
  if p_responsible is not null or p_due is not null or p_zone is not null then raise exception 'Invalid transition' using errcode='22023';end if;
 end if;
 select * into e from sv_private.supervision_finding_events x where x.organization_id=p_org and x.request_id=p_request;
 if found then
  if (e.finding_id,e.actor_id,e.action,e.note,e.responsible_id,e.due_at,e.due_zone,e.expected_revision) is not distinct from (p_finding,auth.uid(),p_action,v_note,p_responsible,v_due,p_zone,p_expected_revision) then return e.id;end if;
  raise exception 'Request already used' using errcode='22023';
 end if;
 if f.revision<>p_expected_revision then raise exception 'Stale finding version' using errcode='55000';end if;
 v_now:=clock_timestamp();
 if p_action='assign' then
  if f.state not in ('open','assigned') then raise exception 'Invalid finding state' using errcode='55000';end if;
  if v_due<=v_now or v_due>v_now+interval '180 days' then raise exception 'Invalid due time' using errcode='22023';end if;
  perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=p_responsible and m.role='supervisor' and m.status='active' for share;
  if not found then raise exception 'Invalid responsible supervisor' using errcode='22023';end if;
  perform 1 from auth.users u where u.id=p_responsible and u.email_confirmed_at is not null and u.email is not null for share;
  if not found then raise exception 'Invalid responsible supervisor' using errcode='22023';end if;
  perform 1 from public.site_assignments a where a.organization_id=p_org and a.site_id=p_site and a.user_id=p_responsible for share;
  if not found then raise exception 'Invalid responsible supervisor' using errcode='22023';end if;
  update sv_private.supervision_findings x set state='assigned',responsible_id=p_responsible,action_description=v_note,due_at=v_due,due_zone=p_zone,last_note=v_note,updated_at=v_now,revision=x.revision+1 where x.id=f.id;
 elsif p_action='submit' then
  if f.state<>'assigned' then raise exception 'Invalid finding state' using errcode='55000';end if;
  update sv_private.supervision_findings x set state='submitted',last_note=v_note,updated_at=v_now,revision=x.revision+1 where x.id=f.id;
 elsif p_action='verify' then
  if f.state<>'submitted' then raise exception 'Invalid finding state' using errcode='55000';end if;
  update sv_private.supervision_findings x set state='closed',last_note=v_note,updated_at=v_now,revision=x.revision+1 where x.id=f.id;
 else
  if f.state not in ('submitted','closed') then raise exception 'Invalid finding state' using errcode='55000';end if;
  update sv_private.supervision_findings x set state='assigned',last_note=v_note,updated_at=v_now,revision=x.revision+1 where x.id=f.id;
 end if;
 insert into sv_private.supervision_finding_events(organization_id,site_id,finding_id,request_id,expected_revision,actor_id,action,note,responsible_id,due_at,due_zone)
 values(p_org,p_site,p_finding,p_request,p_expected_revision,auth.uid(),p_action,v_note,p_responsible,v_due,p_zone) returning id into v_id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),p_action,'supervision_finding',f.id::text,jsonb_build_object('site_id',p_site,'transition_id',v_id));
 return v_id;
end $$;

create function public.list_supervision_findings(p_org uuid,p_site uuid,p_after uuid)
returns table(finding_id uuid,report_id uuid,item text,severity text,description text,created_at timestamptz,state text,
 responsible_id uuid,responsible_name text,action_description text,due_at timestamptz,due_zone text,updated_at timestamptz,last_note text,overdue boolean,revision integer)
language plpgsql stable security definer set search_path='' as $$
declare v_manager boolean;cursor_at timestamptz;
begin
 if not sv_private.supervision_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 v_manager:=sv_private.has_role(p_org,array['owner','admin']);
 if p_after is not null then
  select f.created_at into cursor_at from sv_private.supervision_findings f where f.organization_id=p_org and f.site_id=p_site and f.id=p_after and (v_manager or f.reporter_id=auth.uid() or f.responsible_id=auth.uid());
  if not found then raise exception 'Invalid cursor' using errcode='22023';end if;
 end if;
 return query select f.id,f.report_id,f.item,f.severity,f.description,f.created_at,f.state,f.responsible_id,p.display_name,f.action_description,f.due_at,f.due_zone,f.updated_at,f.last_note,
 (f.state='assigned' and f.due_at<statement_timestamp()),f.revision
 from sv_private.supervision_findings f left join sv_private.personnel_profiles p on p.organization_id=f.organization_id and p.user_id=f.responsible_id
 where f.organization_id=p_org and f.site_id=p_site and (v_manager or f.reporter_id=auth.uid() or f.responsible_id=auth.uid())
 and (p_after is null or (f.created_at,f.id)<(cursor_at,p_after))
 order by f.created_at desc,f.id desc limit 100;
end $$;
revoke all on function sv_private.supervision_issue_items(sv_private.supervision_records),
 public.get_supervision_finding_source(uuid,uuid,uuid),public.create_supervision_finding(uuid,uuid,uuid,text,text,text),
 public.transition_supervision_finding(uuid,uuid,uuid,uuid,text,text,uuid,timestamp,text,integer),public.list_supervision_findings(uuid,uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.get_supervision_finding_source(uuid,uuid,uuid),public.create_supervision_finding(uuid,uuid,uuid,text,text,text),
 public.transition_supervision_finding(uuid,uuid,uuid,uuid,text,text,uuid,timestamp,text,integer),public.list_supervision_findings(uuid,uuid,uuid) to authenticated;
commit;
