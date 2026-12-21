-- F10.05: separate idempotency namespaces and preserve assignment integrity under snapshot isolation.
begin;
alter table sv_private.form_responses drop constraint form_responses_organization_id_submitted_by_request_id_key;
create unique index form_direct_response_request on sv_private.form_responses(organization_id,submitted_by,request_id) where assignment_id is null;
create function sv_private.guard_form_assignment() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then raise exception 'Immutable assignment' using errcode='55000';end if;
 if new is not distinct from old then return new;end if;
 if (new.id,new.organization_id,new.site_id,new.template_id,new.version_id,new.assigned_to,new.assigned_by,new.assigned_at)
 is distinct from (old.id,old.organization_id,old.site_id,old.template_id,old.version_id,old.assigned_to,old.assigned_by,old.assigned_at)
 or old.cancelled_at is not null or new.cancelled_at is null or new.cancelled_by is null
 or exists(select 1 from sv_private.form_responses r where r.assignment_id=old.id) then
  raise exception 'Immutable assignment' using errcode='55000';
 end if;
 return new;
end $$;
create trigger form_assignment_immutable before update or delete on sv_private.form_assignments
 for each row execute function sv_private.guard_form_assignment();
revoke all on function sv_private.guard_form_assignment() from public,anon,authenticated,service_role;
create or replace function sv_private.form_answers_valid(p_fields jsonb,p_answers jsonb) returns boolean language plpgsql immutable set search_path='' as $$
declare f jsonb;v jsonb;k text;t text;value_text text;n numeric;lo numeric;hi numeric;d date;
begin
 if not sv_private.form_schema_valid(p_fields) or p_answers is null or jsonb_typeof(p_answers)<>'object' then return false;end if;
 if octet_length(p_answers::text)>48000 or exists(select 1 from jsonb_object_keys(p_answers) x where not exists(select 1 from jsonb_array_elements(p_fields) y where y->>'key'=x)) then return false;end if;
 for f in select value from jsonb_array_elements(p_fields) loop
  k:=f->>'key';t:=f->>'type';v:=p_answers->k;
  if v is null then if (f->>'required')::boolean then return false;else continue;end if;end if;
  if t in ('text','long_text','date','select') and jsonb_typeof(v)<>'string' then return false;end if;
  if t='boolean' then if jsonb_typeof(v)<>'boolean' then return false;end if;
  elsif t='number' then
   if jsonb_typeof(v)<>'number' then return false;end if;
   n:=(v#>>'{}')::numeric;lo:=coalesce((f->>'min')::numeric,-1000000000);hi:=coalesce((f->>'max')::numeric,1000000000);
   if n<lo or n>hi then return false;end if;
  else
   value_text:=v#>>'{}';
   if t in ('text','long_text') then
    lo:=coalesce((f->>'min')::numeric,0);hi:=coalesce((f->>'max')::numeric,case when t='text' then 120 else 1000 end);
    if char_length(value_text)<lo or char_length(value_text)>hi or ((f->>'required')::boolean and value_text!~'[^[:space:]]') then return false;end if;
    if (case when t='long_text' then replace(replace(value_text,chr(10),''),chr(9),'') else value_text end) ~ '[[:cntrl:]]' then return false;end if;
   elsif t='select' then if not ((f->'options') ? value_text) then return false;end if;
   else
    if value_text !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}
    begin d:=make_date(substring(value_text,1,4)::int,substring(value_text,6,2)::int,substring(value_text,9,2)::int);
    exception when datetime_field_overflow then return false;end;
   end if;
  end if;
 end loop;
 return true;
end $$;

 then return false;end if;
    if substring(value_text,1,4)::int not between 1900 and 2100 then return false;end if;
    begin d:=make_date(substring(value_text,1,4)::int,substring(value_text,6,2)::int,substring(value_text,9,2)::int);
    exception when datetime_field_overflow then return false;end;
   end if;
  end if;
 end loop;
 return true;
end $$;


create or replace function public.submit_form_response(p_org uuid,p_site uuid,p_template uuid,p_version uuid,p_request uuid,p_answers jsonb)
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
 on conflict(organization_id,submitted_by,request_id) where assignment_id is null do nothing returning * into r;
 if found then
  insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
  values(p_org,'tenant',auth.uid(),'submit','form_response',r.id::text,jsonb_build_object('site_id',p_site,'template_id',p_template,'version_id',p_version));
 else
  select * into r from sv_private.form_responses x where x.organization_id=p_org and x.submitted_by=auth.uid() and x.request_id=p_request and x.assignment_id is null;
  if not found or (r.site_id,r.template_id,r.version_id,r.answers) is distinct from (p_site,p_template,p_version,p_answers) then raise exception 'Request identifier already used' using errcode='23505';end if;
 end if;
 return jsonb_build_object('response_id',r.id,'submitted_at',r.submitted_at,'version_id',r.version_id);
end $$;

create or replace function public.submit_assigned_form(p_org uuid,p_assignment uuid,p_answers jsonb) returns jsonb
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
  -- Write a row version so stale REPEATABLE READ cancellations fail serialization.
  update sv_private.form_assignments x set assigned_at=x.assigned_at where x.id=a.id;
  insert into sv_private.form_responses(organization_id,site_id,template_id,version_id,request_id,submitted_by,answers,assignment_id)
  values(p_org,a.site_id,a.template_id,a.version_id,a.id,auth.uid(),p_answers,a.id) returning * into r;
  insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
  values(p_org,'tenant',auth.uid(),'submit','form_response',r.id::text,jsonb_build_object('site_id',a.site_id,'template_id',a.template_id,'version_id',a.version_id,'assignment_id',a.id));
 end if;
 return jsonb_build_object('response_id',r.id,'submitted_at',r.submitted_at,'version_id',r.version_id);
end $$;

commit;
