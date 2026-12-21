-- F10.03: individual distribution, pinned version, one immutable response.
begin;
create table sv_private.form_assignments(
 id uuid primary key,organization_id uuid not null,site_id uuid not null,template_id uuid not null,version_id uuid not null,
 assigned_to uuid not null,assigned_by uuid not null,assigned_at timestamptz not null default clock_timestamp(),
 cancelled_at timestamptz,cancelled_by uuid,
 foreign key(organization_id,site_id,template_id,version_id) references sv_private.form_template_versions(organization_id,site_id,template_id,id),
 unique(organization_id,site_id,template_id,version_id,assigned_to,id),
 check((cancelled_at is null)=(cancelled_by is null))
);
create index form_assignments_recipient on sv_private.form_assignments(organization_id,assigned_to,id);
create index form_assignments_version on sv_private.form_assignments(organization_id,site_id,template_id,version_id,id);
alter table sv_private.form_assignments enable row level security;
revoke all on sv_private.form_assignments from public,anon,authenticated,service_role;
alter table sv_private.form_responses add column assignment_id uuid unique;
alter table sv_private.form_responses add constraint response_assignment_scope foreign key(organization_id,site_id,template_id,version_id,submitted_by,assignment_id)
 references sv_private.form_assignments(organization_id,site_id,template_id,version_id,assigned_to,id);

create function sv_private.form_recipient_eligible(p_org uuid,p_site uuid,p_user uuid) returns boolean
language sql stable set search_path='' as $$
 select sv_private.personnel_active(p_org,p_user)
 and exists(select 1 from public.organization_members m where m.organization_id=p_org and m.user_id=p_user and m.role in ('guard','supervisor') and m.status='active')
 and exists(select 1 from public.site_assignments a where a.organization_id=p_org and a.site_id=p_site and a.user_id=p_user)
 and exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='forms' and m.enabled)
$$;
create function sv_private.lock_form_recipient(p_org uuid,p_site uuid,p_user uuid) returns void
language plpgsql set search_path='' as $$
begin
 perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=p_user and m.role in ('guard','supervisor') and m.status='active' for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organizations o where o.id=p_org and o.status='active' for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='forms' and m.enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.sites s where s.organization_id=p_org and s.id=p_site for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.site_assignments a where a.organization_id=p_org and a.site_id=p_site and a.user_id=p_user for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from auth.users u where u.id=p_user and u.email_confirmed_at is not null and u.email is not null for share;
 if not found or not sv_private.form_recipient_eligible(p_org,p_site,p_user) then raise exception 'Forbidden' using errcode='42501';end if;
end $$;
create function sv_private.form_inbox_access(p_org uuid) returns boolean language sql stable set search_path='' as $$
 select sv_private.personnel_active(p_org,auth.uid()) and sv_private.has_role(p_org,array['guard','supervisor'])
 and exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='forms' and m.enabled)
$$;
create function public.list_form_recipients(p_org uuid,p_site uuid,p_after uuid)
returns table(user_id uuid,display_name text,role text)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.form_access(p_org,p_site) or not sv_private.has_role(p_org,array['owner','admin']) then raise exception 'Forbidden' using errcode='42501';end if;
 return query select m.user_id,coalesce(p.display_name,u.email::text),m.role from public.organization_members m
 join auth.users u on u.id=m.user_id left join sv_private.personnel_profiles p on p.organization_id=m.organization_id and p.user_id=m.user_id
 where m.organization_id=p_org and (p_after is null or m.user_id>p_after) and sv_private.form_recipient_eligible(p_org,p_site,m.user_id)
 order by m.user_id limit 100;
end $$;
create function public.assign_form(p_org uuid,p_site uuid,p_template uuid,p_version uuid,p_recipient uuid,p_request uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare a sv_private.form_assignments%rowtype;
begin
 perform sv_private.lock_form_manager(p_org,p_site);
 perform sv_private.lock_form_recipient(p_org,p_site,p_recipient);
 if p_request is null then raise exception 'Invalid assignment' using errcode='22023';end if;
 if not exists(select 1 from sv_private.form_template_versions v where v.organization_id=p_org and v.site_id=p_site and v.template_id=p_template and v.id=p_version and v.published_at is not null) then raise exception 'Forbidden' using errcode='42501';end if;
 insert into sv_private.form_assignments(id,organization_id,site_id,template_id,version_id,assigned_to,assigned_by)
 values(p_request,p_org,p_site,p_template,p_version,p_recipient,auth.uid()) on conflict(id) do nothing returning * into a;
 if found then
  insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
  values(p_org,'tenant',auth.uid(),'assign','form_assignment',a.id::text,jsonb_build_object('site_id',p_site,'template_id',p_template,'version_id',p_version,'assigned_to',p_recipient));
 else
  select * into a from sv_private.form_assignments x where x.id=p_request and x.organization_id=p_org;
  if not found or (a.site_id,a.template_id,a.version_id,a.assigned_to,a.assigned_by) is distinct from (p_site,p_template,p_version,p_recipient,auth.uid()) then raise exception 'Assignment conflict' using errcode='23505';end if;
 end if;
 return a.id;
end $$;
create function public.cancel_form_assignment(p_org uuid,p_site uuid,p_assignment uuid) returns void
language plpgsql security definer set search_path='' as $$
declare a sv_private.form_assignments%rowtype;
begin
 perform sv_private.lock_form_manager(p_org,p_site);
 select * into a from sv_private.form_assignments x where x.organization_id=p_org and x.site_id=p_site and x.id=p_assignment for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if a.cancelled_at is not null then return;end if;
 if exists(select 1 from sv_private.form_responses r where r.assignment_id=a.id) then raise exception 'Already submitted' using errcode='55000';end if;
 update sv_private.form_assignments x set cancelled_at=clock_timestamp(),cancelled_by=auth.uid() where x.id=a.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'cancel','form_assignment',a.id::text,jsonb_build_object('site_id',p_site));
end $$;
create function public.list_form_assignments(p_org uuid,p_site uuid,p_template uuid,p_version uuid,p_after uuid)
returns table(assignment_id uuid,assigned_to uuid,display_name text,assigned_at timestamptz,status text)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.form_access(p_org,p_site) or not sv_private.has_role(p_org,array['owner','admin']) then raise exception 'Forbidden' using errcode='42501';end if;
 return query select a.id,a.assigned_to,coalesce(p.display_name,a.assigned_to::text),a.assigned_at,
 case when a.cancelled_at is not null then 'cancelled' when r.id is not null then 'submitted' when not sv_private.form_recipient_eligible(p_org,p_site,a.assigned_to) then 'unavailable' else 'pending' end
 from sv_private.form_assignments a left join sv_private.form_responses r on r.assignment_id=a.id left join sv_private.personnel_profiles p on p.organization_id=a.organization_id and p.user_id=a.assigned_to
 where a.organization_id=p_org and a.site_id=p_site and a.template_id=p_template and a.version_id=p_version and (p_after is null or a.id>p_after) order by a.id limit 100;
end $$;
create function public.list_my_form_assignments(p_org uuid,p_after uuid)
returns table(assignment_id uuid,site_name text,code text,name text,version_no integer,status text)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.form_inbox_access(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 return query select a.id,s.name,t.code,v.name,v.version_no,case when a.cancelled_at is not null then 'cancelled' when r.id is not null then 'submitted' else 'pending' end
 from sv_private.form_assignments a join public.sites s on s.organization_id=a.organization_id and s.id=a.site_id
 join sv_private.form_templates t on t.id=a.template_id join sv_private.form_template_versions v on v.id=a.version_id
 left join sv_private.form_responses r on r.assignment_id=a.id
 where a.organization_id=p_org and a.assigned_to=auth.uid() and sv_private.form_recipient_eligible(p_org,a.site_id,auth.uid())
 and (p_after is null or a.id>p_after) order by a.id limit 100;
end $$;
create function public.get_my_form_assignment(p_org uuid,p_assignment uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare d jsonb;
begin
 if not sv_private.form_inbox_access(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 select jsonb_build_object('assignment_id',a.id,'site_id',a.site_id,'site_name',s.name,'template_id',a.template_id,'version_id',a.version_id,'name',v.name,'version_no',v.version_no,
 'status',case when a.cancelled_at is not null then 'cancelled' when r.id is not null then 'submitted' else 'pending' end,
 'fields',case when a.cancelled_at is null and r.id is null then v.fields else null end,'response_id',r.id,'submitted_at',r.submitted_at) into d
 from sv_private.form_assignments a join public.sites s on s.organization_id=a.organization_id and s.id=a.site_id
 join sv_private.form_template_versions v on v.id=a.version_id left join sv_private.form_responses r on r.assignment_id=a.id
 where a.organization_id=p_org and a.id=p_assignment and a.assigned_to=auth.uid() and sv_private.form_recipient_eligible(p_org,a.site_id,auth.uid());
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 return d;
end $$;
create function public.submit_assigned_form(p_org uuid,p_assignment uuid,p_answers jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare a sv_private.form_assignments%rowtype;v sv_private.form_template_versions%rowtype;r sv_private.form_responses%rowtype;
begin
 select * into a from sv_private.form_assignments x where x.id=p_assignment and x.organization_id=p_org and x.assigned_to=auth.uid();
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform sv_private.lock_form_recipient(p_org,a.site_id,auth.uid());
 select * into a from sv_private.form_assignments x where x.id=p_assignment and x.organization_id=p_org and x.assigned_to=auth.uid() for update;
 if not found or a.cancelled_at is not null then raise exception 'Forbidden' using errcode='42501';end if;
 select * into v from sv_private.form_template_versions x where x.id=a.version_id and x.published_at is not null;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if p_answers is null or jsonb_typeof(p_answers)<>'object' or octet_length(p_answers::text)>48000 then raise exception 'Invalid response' using errcode='22023';end if;
 if exists(select 1 from jsonb_array_elements(v.fields) f where f->>'type'='date' and p_answers ? (f->>'key') and (jsonb_typeof(p_answers->(f->>'key'))<>'string' or p_answers->>(f->>'key') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$')) then raise exception 'Invalid response' using errcode='22023';end if;
 if not sv_private.form_answers_valid(v.fields,p_answers) then raise exception 'Invalid response' using errcode='22023';end if;
 select * into r from sv_private.form_responses x where x.assignment_id=a.id;
 if found then
  if r.answers is distinct from p_answers then raise exception 'Response conflict' using errcode='23505';end if;
 else
  insert into sv_private.form_responses(organization_id,site_id,template_id,version_id,request_id,submitted_by,answers,assignment_id)
  values(p_org,a.site_id,a.template_id,a.version_id,a.id,auth.uid(),p_answers,a.id) returning * into r;
  insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
  values(p_org,'tenant',auth.uid(),'submit','form_response',r.id::text,jsonb_build_object('site_id',a.site_id,'template_id',a.template_id,'version_id',a.version_id,'assignment_id',a.id));
 end if;
 return jsonb_build_object('response_id',r.id,'submitted_at',r.submitted_at,'version_id',r.version_id);
end $$;
revoke all on function sv_private.form_recipient_eligible(uuid,uuid,uuid),sv_private.lock_form_recipient(uuid,uuid,uuid),sv_private.form_inbox_access(uuid),
 public.list_form_recipients(uuid,uuid,uuid),public.assign_form(uuid,uuid,uuid,uuid,uuid,uuid),public.cancel_form_assignment(uuid,uuid,uuid),public.list_form_assignments(uuid,uuid,uuid,uuid,uuid),public.list_my_form_assignments(uuid,uuid),public.get_my_form_assignment(uuid,uuid),public.submit_assigned_form(uuid,uuid,jsonb) from public,anon,authenticated,service_role;
grant execute on function public.list_form_recipients(uuid,uuid,uuid),public.assign_form(uuid,uuid,uuid,uuid,uuid,uuid),public.cancel_form_assignment(uuid,uuid,uuid),public.list_form_assignments(uuid,uuid,uuid,uuid,uuid),public.list_my_form_assignments(uuid,uuid),public.get_my_form_assignment(uuid,uuid),public.submit_assigned_form(uuid,uuid,jsonb) to authenticated;
commit;
