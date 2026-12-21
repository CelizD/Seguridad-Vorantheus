-- F10.01: scoped form templates, editable drafts and immutable published versions.
begin;
alter table public.organization_modules drop constraint organization_modules_module_key_check;
alter table public.organization_modules add constraint organization_modules_module_key_check
 check(module_key in ('visitors','monitoring','client_portal','equipment','supervision','forms'));
insert into public.organization_modules(organization_id,module_key,enabled)
 select id,'forms',false from public.organizations on conflict do nothing;
create function sv_private.seed_forms_module() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.organization_modules(organization_id,module_key,enabled) values(new.id,'forms',false) on conflict do nothing;
 return new;
end $$;
create trigger organization_forms_module after insert on public.organizations for each row execute function sv_private.seed_forms_module();

create function sv_private.form_schema_valid(p_fields jsonb) returns boolean language plpgsql immutable set search_path='' as $$
declare f jsonb;k text;t text;key_list text[]:='{}';o jsonb;options_list text[];lo numeric;hi numeric;maxlen integer;
begin
 if p_fields is null or jsonb_typeof(p_fields)<>'array' then return false;end if;
 if jsonb_array_length(p_fields) not between 1 and 20 or octet_length(p_fields::text)>24000 then return false;end if;
 for f in select value from jsonb_array_elements(p_fields) loop
  if jsonb_typeof(f)<>'object' then return false;end if;
  if exists(select 1 from jsonb_object_keys(f) x where x not in ('key','label','type','required','min','max','options')) then return false;end if;
  if jsonb_typeof(f->'key') is distinct from 'string' or jsonb_typeof(f->'label') is distinct from 'string'
  or jsonb_typeof(f->'type') is distinct from 'string' or jsonb_typeof(f->'required') is distinct from 'boolean' then return false;end if;
  k:=f->>'key';t:=f->>'type';
  if k !~ '^[a-z][a-z0-9_]{0,31}$' or k=any(key_list) or k in ('constructor','prototype') or char_length(f->>'label') not between 1 and 100
    or f->>'label'<>btrim(f->>'label') or f->>'label' ~ '[[:cntrl:]]' or t not in ('text','long_text','number','boolean','date','select') then return false;end if;
  key_list:=array_append(key_list,k);
  if t='select' then
   if f ? 'min' or f ? 'max' or jsonb_typeof(f->'options') is distinct from 'array' then return false;end if;
   if jsonb_array_length(f->'options') not between 2 and 20 then return false;end if;
   options_list:='{}';
   for o in select value from jsonb_array_elements(f->'options') loop
    if jsonb_typeof(o)<>'string' or char_length(o#>>'{}') not between 1 and 80 or o#>>'{}'<>btrim(o#>>'{}') or o#>>'{}'~'[[:cntrl:]]' or (o#>>'{}')=any(options_list) then return false;end if;
    options_list:=array_append(options_list,o#>>'{}');
   end loop;
  elsif t in ('text','long_text','number') then
   if f ? 'options' or (f ? 'min' and jsonb_typeof(f->'min')<>'number') or (f ? 'max' and jsonb_typeof(f->'max')<>'number') then return false;end if;
   if t='number' then
    lo:=coalesce((f->>'min')::numeric,-1000000000);hi:=coalesce((f->>'max')::numeric,1000000000);
    if lo< -1000000000 or hi>1000000000 or lo>hi then return false;end if;
   else
    maxlen:=case when t='text' then 120 else 1000 end;
    lo:=coalesce((f->>'min')::numeric,0);hi:=coalesce((f->>'max')::numeric,maxlen);
    if lo<0 or hi>maxlen or lo>hi or lo<>trunc(lo) or hi<>trunc(hi) or hi<1 then return false;end if;
   end if;
  elsif f ? 'options' or f ? 'min' or f ? 'max' then return false;end if;
 end loop;
 return true;
end $$;

-- Unpersisted preview and reusable validation contract for future submission RPCs.
create function sv_private.form_answers_valid(p_fields jsonb,p_answers jsonb) returns boolean language plpgsql immutable set search_path='' as $$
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
    if value_text !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' or substring(value_text,1,4)::int not between 1900 and 2100 then return false;end if;
    begin d:=make_date(substring(value_text,1,4)::int,substring(value_text,6,2)::int,substring(value_text,9,2)::int);
    exception when datetime_field_overflow then return false;end;
   end if;
  end if;
 end loop;
 return true;
end $$;

create table sv_private.form_templates(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,code text not null check(code ~ '^[A-Z0-9-]{1,32}$'),
 revision integer not null default 0 check(revision>=0),created_by uuid not null,created_at timestamptz not null default clock_timestamp(),
 foreign key(organization_id,site_id) references public.sites(organization_id,id),
 unique(organization_id,code),unique(organization_id,site_id,id)
);
create index form_templates_by_site on sv_private.form_templates(organization_id,site_id,code);
create table sv_private.form_template_versions(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,template_id uuid not null,
 version_no integer not null check(version_no between 1 and 100),
 name text not null check(char_length(name) between 1 and 120 and name=btrim(name) and name !~ '[[:cntrl:]]'),
 fields jsonb not null check(sv_private.form_schema_valid(fields)),
 created_by uuid not null,created_at timestamptz not null default clock_timestamp(),updated_by uuid not null,updated_at timestamptz not null default clock_timestamp(),
 published_by uuid,published_at timestamptz,
 foreign key(organization_id,site_id,template_id) references sv_private.form_templates(organization_id,site_id,id),
 unique(organization_id,template_id,version_no),check((published_by is null)=(published_at is null))
);
-- Published snapshots cannot be edited or deleted, even by a later ordinary definer RPC.
create function sv_private.guard_published_form_version() returns trigger language plpgsql set search_path='' as $$
begin
 if old.published_at is not null or tg_op='DELETE' then raise exception 'Immutable version' using errcode='55000';end if;
 return new;
end $$;
create trigger form_version_immutable before update or delete on sv_private.form_template_versions
 for each row execute function sv_private.guard_published_form_version();
create unique index form_one_draft on sv_private.form_template_versions(organization_id,template_id) where published_at is null;
alter table sv_private.form_templates enable row level security;
alter table sv_private.form_template_versions enable row level security;
revoke all on sv_private.form_templates,sv_private.form_template_versions from public,anon,authenticated,service_role;

create function sv_private.form_access(p_org uuid,p_site uuid) returns boolean language sql stable set search_path='' as $$
 select sv_private.has_role(p_org,array['owner','admin','supervisor']) and sv_private.can_read_site(p_org,p_site)
 and exists(select 1 from public.organizations o where o.id=p_org and o.status='active')
 and exists(select 1 from public.sites x where x.organization_id=p_org and x.id=p_site)
 and exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='forms' and m.enabled)
$$;
create function sv_private.lock_form_manager(p_org uuid,p_site uuid) returns void language plpgsql set search_path='' as $$
begin
 perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() for share;
 perform 1 from public.organizations o where o.id=p_org and o.status='active' for share;
 if not found or not sv_private.has_role(p_org,array['owner','admin']) then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='forms' and m.enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.sites s where s.organization_id=p_org and s.id=p_site for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
end $$;
create function sv_private.check_form_definition(p_name text,p_fields jsonb) returns void language plpgsql immutable set search_path='' as $$
begin
 if p_name is null or char_length(p_name) not between 1 and 120 or p_name<>btrim(p_name) or p_name~'[[:cntrl:]]' or not sv_private.form_schema_valid(p_fields) then raise exception 'Invalid form definition' using errcode='22023';end if;
end $$;

create function public.create_form_template(p_org uuid,p_site uuid,p_code text,p_name text,p_fields jsonb) returns uuid
language plpgsql security definer set search_path='' as $$
declare v_code text:=upper(btrim(p_code));v_name text:=btrim(p_name);v_id uuid;t sv_private.form_templates%rowtype;v sv_private.form_template_versions%rowtype;
begin
 perform sv_private.lock_form_manager(p_org,p_site);
 perform sv_private.check_form_definition(v_name,p_fields);
 if v_code is null or v_code !~ '^[A-Z0-9-]{1,32}$' then raise exception 'Invalid code' using errcode='22023';end if;
 insert into sv_private.form_templates(organization_id,site_id,code,created_by) values(p_org,p_site,v_code,auth.uid())
 on conflict(organization_id,code) do nothing returning id into v_id;
 if v_id is null then
  select * into t from sv_private.form_templates x where x.organization_id=p_org and x.code=v_code for update;
  select * into v from sv_private.form_template_versions x where x.organization_id=p_org and x.template_id=t.id and x.version_no=1;
  if (t.site_id,t.created_by,v.name,v.fields) is not distinct from (p_site,auth.uid(),v_name,p_fields) then return t.id;end if;
  raise exception 'Code already used' using errcode='23505';
 end if;
 insert into sv_private.form_template_versions(organization_id,site_id,template_id,version_no,name,fields,created_by,updated_by)
 values(p_org,p_site,v_id,1,v_name,p_fields,auth.uid(),auth.uid());
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'create','form_template',v_id::text,jsonb_build_object('site_id',p_site,'version',1));
 return v_id;
end $$;

create function public.save_form_draft(p_org uuid,p_site uuid,p_template uuid,p_revision integer,p_name text,p_fields jsonb) returns integer
language plpgsql security definer set search_path='' as $$
declare t sv_private.form_templates%rowtype;v sv_private.form_template_versions%rowtype;v_name text:=btrim(p_name);n integer;
begin
 perform sv_private.lock_form_manager(p_org,p_site);perform sv_private.check_form_definition(v_name,p_fields);
 select * into t from sv_private.form_templates x where x.organization_id=p_org and x.site_id=p_site and x.id=p_template for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if p_revision is distinct from t.revision then raise exception 'Stale draft' using errcode='55000';end if;
 select * into v from sv_private.form_template_versions x where x.organization_id=p_org and x.template_id=t.id and x.published_at is null;
 if found then
  n:=v.version_no;
  if (v.name,v.fields) is not distinct from (v_name,p_fields) then return t.revision;end if;
  update sv_private.form_template_versions x set name=v_name,fields=p_fields,updated_by=auth.uid(),updated_at=clock_timestamp() where x.id=v.id;
 else
  select coalesce(max(x.version_no),0)+1 into n from sv_private.form_template_versions x where x.organization_id=p_org and x.template_id=t.id;
  if n>100 then raise exception 'Version limit' using errcode='55000';end if;
  insert into sv_private.form_template_versions(organization_id,site_id,template_id,version_no,name,fields,created_by,updated_by)
  values(p_org,p_site,t.id,n,v_name,p_fields,auth.uid(),auth.uid());
 end if;
 update sv_private.form_templates x set revision=x.revision+1 where x.id=t.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'save_draft','form_template',t.id::text,jsonb_build_object('site_id',p_site,'version',n,'revision',t.revision+1));
 return t.revision+1;
end $$;

create function public.publish_form_template(p_org uuid,p_site uuid,p_template uuid,p_revision integer) returns integer
language plpgsql security definer set search_path='' as $$
declare t sv_private.form_templates%rowtype;v sv_private.form_template_versions%rowtype;
begin
 perform sv_private.lock_form_manager(p_org,p_site);
 select * into t from sv_private.form_templates x where x.organization_id=p_org and x.site_id=p_site and x.id=p_template for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if p_revision is distinct from t.revision then raise exception 'Stale draft' using errcode='55000';end if;
 select * into v from sv_private.form_template_versions x where x.organization_id=p_org and x.template_id=t.id and x.published_at is null;
 if not found then raise exception 'No draft' using errcode='55000';end if;
 perform sv_private.check_form_definition(v.name,v.fields);
 update sv_private.form_template_versions x set published_at=clock_timestamp(),published_by=auth.uid() where x.id=v.id;
 update sv_private.form_templates x set revision=x.revision+1 where x.id=t.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'publish','form_template',t.id::text,jsonb_build_object('site_id',p_site,'version',v.version_no,'revision',t.revision+1));
 return v.version_no;
end $$;

create function public.list_form_templates(p_org uuid,p_site uuid,p_after text)
returns table(template_id uuid,code text,name text,version_no integer,published boolean,has_draft boolean)
language plpgsql stable security definer set search_path='' as $$
declare manager boolean;
begin
 if not sv_private.form_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_after is not null and p_after !~ '^[A-Z0-9-]{1,32}$' then raise exception 'Invalid cursor' using errcode='22023';end if;
 manager:=sv_private.has_role(p_org,array['owner','admin']);
 return query select t.id,t.code,v.name,v.version_no,v.published_at is not null,(manager and exists(select 1 from sv_private.form_template_versions d where d.organization_id=p_org and d.template_id=t.id and d.published_at is null))
 from sv_private.form_templates t join lateral(select x.name,x.version_no,x.published_at from sv_private.form_template_versions x where x.organization_id=p_org and x.template_id=t.id and (manager or x.published_at is not null) order by x.version_no desc limit 1) v on true
 where t.organization_id=p_org and t.site_id=p_site and (p_after is null or t.code>p_after) order by t.code limit 100;
end $$;

create function public.get_form_template(p_org uuid,p_site uuid,p_template uuid,p_version integer)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare t sv_private.form_templates%rowtype;v sv_private.form_template_versions%rowtype;manager boolean;
begin
 if not sv_private.form_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into t from sv_private.form_templates x where x.organization_id=p_org and x.site_id=p_site and x.id=p_template;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 manager:=sv_private.has_role(p_org,array['owner','admin']);
 select * into v from sv_private.form_template_versions x where x.organization_id=p_org and x.template_id=t.id and (manager or x.published_at is not null)
 and (p_version is null or x.version_no=p_version) order by x.version_no desc limit 1;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 return jsonb_build_object('template_id',t.id,'code',t.code,'revision',case when manager then t.revision else null end,'version_id',v.id,'version_no',v.version_no,'name',v.name,'fields',v.fields,'published',v.published_at is not null,
 'latest',v.version_no=(select max(x.version_no) from sv_private.form_template_versions x where x.organization_id=p_org and x.template_id=t.id and (manager or x.published_at is not null)),
 'versions',(select jsonb_agg(jsonb_build_object('version_no',x.version_no,'name',x.name,'published',x.published_at is not null,'published_at',x.published_at) order by x.version_no desc) from sv_private.form_template_versions x where x.organization_id=p_org and x.template_id=t.id and (manager or x.published_at is not null)));
end $$;

create function public.validate_form_preview(p_org uuid,p_site uuid,p_template uuid,p_version integer,p_answers jsonb) returns boolean
language plpgsql stable security definer set search_path='' as $$
declare d jsonb;
begin
 if p_version is null then raise exception 'Version required' using errcode='22023';end if;
 d:=public.get_form_template(p_org,p_site,p_template,p_version);
 return sv_private.form_answers_valid(d->'fields',p_answers);
end $$;
revoke all on function sv_private.seed_forms_module(),sv_private.guard_published_form_version(),sv_private.form_schema_valid(jsonb),sv_private.form_answers_valid(jsonb,jsonb),sv_private.form_access(uuid,uuid),sv_private.lock_form_manager(uuid,uuid),sv_private.check_form_definition(text,jsonb),
 public.create_form_template(uuid,uuid,text,text,jsonb),public.save_form_draft(uuid,uuid,uuid,integer,text,jsonb),public.publish_form_template(uuid,uuid,uuid,integer),
 public.list_form_templates(uuid,uuid,text),public.get_form_template(uuid,uuid,uuid,integer),public.validate_form_preview(uuid,uuid,uuid,integer,jsonb) from public,anon,authenticated,service_role;
grant execute on function public.create_form_template(uuid,uuid,text,text,jsonb),public.save_form_draft(uuid,uuid,uuid,integer,text,jsonb),public.publish_form_template(uuid,uuid,uuid,integer),
 public.list_form_templates(uuid,uuid,text),public.get_form_template(uuid,uuid,uuid,integer),public.validate_form_preview(uuid,uuid,uuid,integer,jsonb) to authenticated;
commit;
