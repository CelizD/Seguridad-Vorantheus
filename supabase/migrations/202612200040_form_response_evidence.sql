-- F10.04: scoped response consultation, immutable evidence and audited export.
begin;
alter table sv_private.form_responses add constraint form_response_actor_scope unique(organization_id,site_id,id,submitted_by);
create table sv_private.form_response_photos(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,response_id uuid not null,actor_id uuid not null,
 request_id uuid not null,slot integer not null check(slot between 1 and 3),jpeg bytea not null check(octet_length(jpeg) between 100 and 64000),
 redactions integer not null check(redactions between 0 and 30),uploaded_at timestamptz not null default clock_timestamp(),
 foreign key(organization_id,site_id,response_id,actor_id) references sv_private.form_responses(organization_id,site_id,id,submitted_by),
 unique(organization_id,actor_id,request_id),unique(response_id,slot)
);
alter table sv_private.form_response_photos enable row level security;
revoke all on sv_private.form_response_photos from public,anon,authenticated,service_role;
create trigger form_response_photo_immutable before update or delete on sv_private.form_response_photos
 for each row execute function sv_private.guard_form_response();

create function sv_private.form_response_access(p_org uuid,p_site uuid) returns boolean language sql stable set search_path='' as $$
 select (sv_private.form_access(p_org,p_site) and sv_private.has_role(p_org,array['owner','admin']))
 or sv_private.form_recipient_eligible(p_org,p_site,auth.uid())
$$;
create function sv_private.read_form_response(p_org uuid,p_site uuid,p_response uuid) returns sv_private.form_responses
language plpgsql stable set search_path='' as $$
declare r sv_private.form_responses%rowtype;
begin
 if not sv_private.form_response_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into r from sv_private.form_responses x where x.organization_id=p_org and x.site_id=p_site and x.id=p_response
 and (sv_private.has_role(p_org,array['owner','admin']) or x.submitted_by=auth.uid());
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 return r;
end $$;
create function public.list_form_responses(p_org uuid,p_site uuid,p_template uuid,p_after uuid)
returns table(response_id uuid,template_id uuid,code text,name text,version_no integer,submitted_by uuid,submitted_at timestamptz,assignment_id uuid)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.form_response_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 return query select r.id,r.template_id,t.code,v.name,v.version_no,r.submitted_by,r.submitted_at,r.assignment_id
 from sv_private.form_responses r join sv_private.form_template_versions v on v.id=r.version_id join sv_private.form_templates t on t.id=r.template_id
 where r.organization_id=p_org and r.site_id=p_site and (p_template is null or r.template_id=p_template)
 and (sv_private.has_role(p_org,array['owner','admin']) or r.submitted_by=auth.uid()) and (p_after is null or r.id>p_after) order by r.id limit 100;
end $$;
create function public.get_form_response(p_org uuid,p_site uuid,p_response uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare r sv_private.form_responses%rowtype;v sv_private.form_template_versions%rowtype;v_code text;
begin
 r:=sv_private.read_form_response(p_org,p_site,p_response);
 select * into v from sv_private.form_template_versions x where x.id=r.version_id;
 select t.code into v_code from sv_private.form_templates t where t.id=r.template_id;
 return jsonb_build_object('response_id',r.id,'organization_id',r.organization_id,'site_id',r.site_id,'template_id',r.template_id,'version_id',r.version_id,'version_no',v.version_no,
 'code',v_code,'name',v.name,'fields',v.fields,'answers',r.answers,'submitted_by',r.submitted_by,'submitted_at',r.submitted_at,'assignment_id',r.assignment_id);
end $$;
create function public.list_form_response_photos(p_org uuid,p_site uuid,p_response uuid)
returns table(photo_id uuid,slot integer,sha256 text,size_bytes integer,redactions integer,uploaded_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
declare r sv_private.form_responses%rowtype;
begin
 r:=sv_private.read_form_response(p_org,p_site,p_response);
 return query select e.id,e.slot,encode(pg_catalog.sha256(e.jpeg),'hex'),octet_length(e.jpeg),e.redactions,e.uploaded_at
 from sv_private.form_response_photos e where e.organization_id=p_org and e.site_id=p_site and e.response_id=r.id order by e.slot;
end $$;

create function public.save_form_response_photo(p_org uuid,p_site uuid,p_response uuid,p_request uuid,p_jpeg_b64 text,p_redactions integer,p_signature text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare r sv_private.form_responses%rowtype;e sv_private.form_response_photos%rowtype;img bytea;digest text;n integer;
begin
 if sv_private.has_role(p_org,array['owner','admin']) then perform sv_private.lock_form_manager(p_org,p_site);
 else perform sv_private.lock_form_recipient(p_org,p_site,auth.uid());end if;
 r:=sv_private.read_form_response(p_org,p_site,p_response);
 if r.submitted_by is distinct from auth.uid() then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from sv_private.form_responses x where x.id=r.id for update;
 if p_request is null or p_jpeg_b64 is null or char_length(p_jpeg_b64)>86000 or p_redactions is null or p_redactions not between 0 and 30 then raise exception 'Invalid photo' using errcode='22023';end if;
 begin img:=decode(p_jpeg_b64,'base64');exception when invalid_parameter_value then raise exception 'Invalid photo' using errcode='22023';end;
 if octet_length(img) not between 100 and 64000 or substring(img from 1 for 2)<>decode('ffd8','hex') or substring(img from octet_length(img)-1)<>decode('ffd9','hex') then raise exception 'Invalid JPEG' using errcode='22023';end if;
 digest:=encode(sha256(img),'hex');
 perform sv_private.patrol_require_evidence_mac('form-photo|'||auth.uid()||'|'||p_org||'|'||p_site||'|'||p_response||'|'||p_request||'|'||p_redactions||'|'||digest,p_signature);
 select * into e from sv_private.form_response_photos x where x.organization_id=p_org and x.actor_id=auth.uid() and x.request_id=p_request;
 if found then
  if (e.site_id,e.response_id,e.redactions,e.jpeg) is distinct from (p_site,p_response,p_redactions,img) then raise exception 'Request conflict' using errcode='23505';end if;
 else
  select coalesce(max(x.slot),0)+1 into n from sv_private.form_response_photos x where x.response_id=r.id;
  if n>3 then raise exception 'Evidence limit' using errcode='55000';end if;
  insert into sv_private.form_response_photos(organization_id,site_id,response_id,actor_id,request_id,slot,jpeg,redactions)
  values(p_org,p_site,r.id,auth.uid(),p_request,n,img,p_redactions) returning * into e;
  insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
  values(p_org,'tenant',auth.uid(),'attach','form_response_photo',e.id::text,jsonb_build_object('site_id',p_site,'response_id',r.id,'size_bytes',octet_length(img),'redactions',e.redactions));
 end if;
 return jsonb_build_object('photo_id',e.id,'response_id',r.id,'request_id',e.request_id,'slot',e.slot,'sha256',digest,'uploaded_at',e.uploaded_at);
end $$;
create function public.get_form_response_photo(p_org uuid,p_site uuid,p_response uuid,p_photo uuid,p_signature text)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare r sv_private.form_responses%rowtype;e sv_private.form_response_photos%rowtype;
begin
 r:=sv_private.read_form_response(p_org,p_site,p_response);
 if p_photo is null then raise exception 'Invalid photo' using errcode='22023';end if;
 perform sv_private.patrol_require_evidence_mac('form-read|'||auth.uid()||'|'||p_org||'|'||p_site||'|'||p_response||'|'||p_photo,p_signature);
 select * into e from sv_private.form_response_photos x where x.organization_id=p_org and x.site_id=p_site and x.response_id=r.id and x.id=p_photo;
 if not found then return null;end if;
 return jsonb_build_object('jpeg_b64',encode(e.jpeg,'base64'),'sha256',encode(sha256(e.jpeg),'hex'),'size_bytes',octet_length(e.jpeg));
end $$;
create function public.export_form_response(p_org uuid,p_site uuid,p_response uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r sv_private.form_responses%rowtype;d jsonb;p jsonb;
begin
 perform sv_private.lock_form_manager(p_org,p_site);
 r:=sv_private.read_form_response(p_org,p_site,p_response);
 -- Serialize the evidence snapshot with uploads; no response contents in the audit.
 perform 1 from sv_private.form_responses x where x.id=r.id for share;
 d:=public.get_form_response(p_org,p_site,p_response);
 select coalesce(jsonb_agg(to_jsonb(x) order by x.slot),'[]'::jsonb) into p from public.list_form_response_photos(p_org,p_site,p_response) x;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'export','form_response',r.id::text,jsonb_build_object('site_id',p_site,'format','json','evidence_count',jsonb_array_length(p)));
 return jsonb_build_object('format','vorantheus-form-response-v1','response',d,'evidence',p);
end $$;
revoke all on function sv_private.form_response_access(uuid,uuid),sv_private.read_form_response(uuid,uuid,uuid),
 public.list_form_responses(uuid,uuid,uuid,uuid),public.get_form_response(uuid,uuid,uuid),public.list_form_response_photos(uuid,uuid,uuid),
 public.save_form_response_photo(uuid,uuid,uuid,uuid,text,integer,text),public.get_form_response_photo(uuid,uuid,uuid,uuid,text),public.export_form_response(uuid,uuid,uuid)
 from public,anon,authenticated,service_role;
grant execute on function public.list_form_responses(uuid,uuid,uuid,uuid),public.get_form_response(uuid,uuid,uuid),public.list_form_response_photos(uuid,uuid,uuid),
 public.save_form_response_photo(uuid,uuid,uuid,uuid,text,integer,text),public.get_form_response_photo(uuid,uuid,uuid,uuid,text),public.export_form_response(uuid,uuid,uuid) to authenticated;
commit;
