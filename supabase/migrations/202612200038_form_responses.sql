-- F10.02: append-only responses pinned to published versions.
begin;
alter table sv_private.form_template_versions add constraint form_version_scope_unique unique(organization_id,site_id,template_id,id);
create table sv_private.form_responses(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,
 template_id uuid not null,version_id uuid not null,request_id uuid not null,submitted_by uuid not null,
 answers jsonb not null check(jsonb_typeof(answers)='object' and octet_length(answers::text)<=48000),
 submitted_at timestamptz not null default clock_timestamp(),
 foreign key(organization_id,site_id,template_id,version_id) references sv_private.form_template_versions(organization_id,site_id,template_id,id),
 unique(organization_id,submitted_by,request_id)
);
create index form_response_by_site on sv_private.form_responses(organization_id,site_id,submitted_at,id);
alter table sv_private.form_responses enable row level security;
revoke all on sv_private.form_responses from public,anon,authenticated,service_role;

create function sv_private.guard_form_response() returns trigger language plpgsql set search_path='' as $$
begin
 raise exception 'Immutable response' using errcode='55000';
end $$;
create trigger form_response_immutable before update or delete on sv_private.form_responses
 for each row execute function sv_private.guard_form_response();

create function sv_private.lock_form_capture_scope(p_org uuid,p_site uuid) returns void
language plpgsql set search_path='' as $$
declare v_role text;
begin
 select m.role into v_role from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() and m.status='active' for share;
 perform 1 from public.organizations o where o.id=p_org and o.status='active' for share;
 if not found or v_role is null or v_role not in ('owner','admin','supervisor') then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='forms' and m.enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.sites s where s.organization_id=p_org and s.id=p_site for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if v_role='supervisor' then
  perform 1 from public.site_assignments a where a.organization_id=p_org and a.site_id=p_site and a.user_id=auth.uid() for share;
  if not found then raise exception 'Forbidden' using errcode='42501';end if;
 end if;
 if not sv_private.form_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
end $$;

create function public.submit_form_response(p_org uuid,p_site uuid,p_template uuid,p_version uuid,p_request uuid,p_answers jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v sv_private.form_template_versions%rowtype;r sv_private.form_responses%rowtype;
begin
 perform sv_private.lock_form_capture_scope(p_org,p_site);
 if p_request is null or p_answers is null or jsonb_typeof(p_answers)<>'object' or octet_length(p_answers::text)>48000 then raise exception 'Invalid response' using errcode='22023';end if;
 select * into v from sv_private.form_template_versions x where x.organization_id=p_org and x.site_id=p_site and x.template_id=p_template and x.id=p_version and x.published_at is not null;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 -- Reject malformed date strings without relying on evaluation order in the legacy validator.
 if exists(select 1 from jsonb_array_elements(v.fields) f where f->>'type'='date'
 and p_answers ? (f->>'key') and (jsonb_typeof(p_answers->(f->>'key'))<>'string' or p_answers->>(f->>'key') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$')) then raise exception 'Invalid response' using errcode='22023';end if;
 if not sv_private.form_answers_valid(v.fields,p_answers) then raise exception 'Invalid response' using errcode='22023';end if;
 insert into sv_private.form_responses(organization_id,site_id,template_id,version_id,request_id,submitted_by,answers)
 values(p_org,p_site,p_template,p_version,p_request,auth.uid(),p_answers)
 on conflict(organization_id,submitted_by,request_id) do nothing returning * into r;
 if found then
  insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
  values(p_org,'tenant',auth.uid(),'submit','form_response',r.id::text,jsonb_build_object('site_id',p_site,'template_id',p_template,'version_id',p_version));
 else
  select * into r from sv_private.form_responses x where x.organization_id=p_org and x.submitted_by=auth.uid() and x.request_id=p_request;
  if not found or (r.site_id,r.template_id,r.version_id,r.answers) is distinct from (p_site,p_template,p_version,p_answers) then raise exception 'Request identifier already used' using errcode='23505';end if;
 end if;
 return jsonb_build_object('response_id',r.id,'submitted_at',r.submitted_at,'version_id',r.version_id);
end $$;
revoke all on function sv_private.guard_form_response(),sv_private.lock_form_capture_scope(uuid,uuid),public.submit_form_response(uuid,uuid,uuid,uuid,uuid,jsonb) from public,anon,authenticated,service_role;
grant execute on function public.submit_form_response(uuid,uuid,uuid,uuid,uuid,jsonb) to authenticated;
commit;
