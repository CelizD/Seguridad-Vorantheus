-- F09.04: immutable redacted photographs and detailed corrective history.
begin;
create table sv_private.supervision_finding_photos(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,finding_id uuid not null,
 revision integer not null check(revision>=0),state text not null check(state in ('open','assigned','submitted')),
 actor_id uuid not null,request_id uuid not null,jpeg bytea not null check(octet_length(jpeg) between 100 and 64000),
 redactions integer not null check(redactions between 0 and 30),uploaded_at timestamptz not null default clock_timestamp(),
 foreign key(organization_id,site_id,finding_id) references sv_private.supervision_findings(organization_id,site_id,id),
 unique(organization_id,request_id)
);
create index supervision_photos_by_finding on sv_private.supervision_finding_photos(organization_id,finding_id,revision,uploaded_at,id);
alter table sv_private.supervision_finding_photos enable row level security;
revoke all on sv_private.supervision_finding_photos from public,anon,authenticated,service_role;

create function sv_private.supervision_finding_read(p_org uuid,p_site uuid,p_finding uuid) returns sv_private.supervision_findings
language plpgsql stable set search_path='' as $$
declare f sv_private.supervision_findings%rowtype;
begin
 if not sv_private.supervision_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into f from sv_private.supervision_findings x where x.organization_id=p_org and x.site_id=p_site and x.id=p_finding
 and (sv_private.has_role(p_org,array['owner','admin']) or x.reporter_id=auth.uid() or x.responsible_id=auth.uid());
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 return f;
end $$;
create function sv_private.supervision_photo_can_upload(f sv_private.supervision_findings,p_role text) returns boolean
language sql stable set search_path='' as $$
 select coalesce(((f).state<>'closed' and p_role in ('owner','admin'))
 or (p_role='supervisor' and (((f).state='open' and (f).reporter_id=auth.uid()) or ((f).state='assigned' and (f).responsible_id=auth.uid()))),false)
$$;

create function public.get_supervision_finding_detail(p_org uuid,p_site uuid,p_finding uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare f sv_private.supervision_findings%rowtype;v_role text;
begin
 f:=sv_private.supervision_finding_read(p_org,p_site,p_finding);v_role:=sv_private.my_role(p_org);
 return jsonb_build_object('finding_id',f.id,'report_id',f.report_id,'item',f.item,'severity',f.severity,
 'description',f.description,'reporter_id',f.reporter_id,'created_by',f.created_by,'created_at',f.created_at,'state',f.state,'revision',f.revision,
 'responsible_id',f.responsible_id,'action_description',f.action_description,'due_at',f.due_at,'due_zone',f.due_zone,'updated_at',f.updated_at,
 'can_upload',sv_private.supervision_photo_can_upload(f,v_role)
 and (select count(*) from sv_private.supervision_finding_photos p where p.organization_id=p_org and p.finding_id=f.id)<20
 and (select count(*) from sv_private.supervision_finding_photos p where p.organization_id=p_org and p.finding_id=f.id and p.revision=f.revision)<3);
end $$;

create function public.list_supervision_finding_history(p_org uuid,p_site uuid,p_finding uuid,p_after integer)
returns table(event_id uuid,revision integer,actor_id uuid,action text,note text,responsible_id uuid,due_at timestamptz,due_zone text,created_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
declare f sv_private.supervision_findings%rowtype;
begin
 f:=sv_private.supervision_finding_read(p_org,p_site,p_finding);
 if p_after is null or p_after<0 or p_after>f.revision then raise exception 'Invalid cursor' using errcode='22023';end if;
 return query select e.id,e.expected_revision+1,e.actor_id,e.action,e.note,e.responsible_id,e.due_at,e.due_zone,e.created_at
 from sv_private.supervision_finding_events e where e.organization_id=p_org and e.site_id=p_site and e.finding_id=f.id and e.expected_revision>=p_after
 order by e.expected_revision limit 100;
end $$;

create function public.list_supervision_finding_photos(p_org uuid,p_site uuid,p_finding uuid)
returns table(photo_id uuid,revision integer,state text,actor_id uuid,sha256 text,size_bytes integer,redactions integer,uploaded_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
declare f sv_private.supervision_findings%rowtype;
begin
 f:=sv_private.supervision_finding_read(p_org,p_site,p_finding);
 return query select p.id,p.revision,p.state,p.actor_id,encode(pg_catalog.sha256(p.jpeg),'hex'),octet_length(p.jpeg),p.redactions,p.uploaded_at
 from sv_private.supervision_finding_photos p where p.organization_id=p_org and p.site_id=p_site and p.finding_id=f.id order by p.revision,p.uploaded_at,p.id;
end $$;

create function public.save_supervision_finding_photo(p_org uuid,p_site uuid,p_finding uuid,p_revision integer,p_request uuid,p_jpeg_b64 text,p_redactions integer,p_signature text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare f sv_private.supervision_findings%rowtype;e sv_private.supervision_finding_photos%rowtype;
 v_role text;img bytea;digest text;
begin
 v_role:=sv_private.lock_supervision_visit_scope(p_org,p_site);
 select * into f from sv_private.supervision_findings x where x.organization_id=p_org and x.site_id=p_site and x.id=p_finding for update;
 if not found or (v_role='supervisor' and f.reporter_id is distinct from auth.uid() and f.responsible_id is distinct from auth.uid()) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_revision is null or p_revision<0 or p_request is null or p_jpeg_b64 is null or char_length(p_jpeg_b64)>86000
 or p_redactions is null or p_redactions not between 0 and 30 then raise exception 'Invalid photo' using errcode='22023';end if;
 img:=decode(p_jpeg_b64,'base64');
 if octet_length(img) not between 100 and 64000 or substring(img from 1 for 2)<>decode('ffd8','hex')
 or substring(img from octet_length(img)-1)<>decode('ffd9','hex') then raise exception 'Invalid JPEG' using errcode='22023';end if;
 digest:=encode(sha256(img),'hex');
 perform sv_private.patrol_require_evidence_mac('supervision-photo|'||auth.uid()||'|'||p_org||'|'||p_site||'|'||p_finding||'|'||p_revision||'|'||p_request||'|'||p_redactions||'|'||digest,p_signature);
 select * into e from sv_private.supervision_finding_photos x where x.organization_id=p_org and x.request_id=p_request;
 if found then
  if (e.finding_id,e.actor_id,e.revision,e.redactions,sha256(e.jpeg)) is distinct from (p_finding,auth.uid(),p_revision,p_redactions,sha256(img)) then raise exception 'Request already used' using errcode='22023';end if;
 else
  if f.revision<>p_revision or not sv_private.supervision_photo_can_upload(f,v_role) then raise exception 'Finding changed or unavailable' using errcode='55000';end if;
  -- Create a row version so repeatable-read writers cannot bypass the quota with an old snapshot.
  update sv_private.supervision_findings x set revision=x.revision where x.id=f.id;
  if (select count(*) from sv_private.supervision_finding_photos x where x.organization_id=p_org and x.finding_id=f.id)>=20
  or (select count(*) from sv_private.supervision_finding_photos x where x.organization_id=p_org and x.finding_id=f.id and x.revision=p_revision)>=3 then raise exception 'Evidence limit' using errcode='55000';end if;
  insert into sv_private.supervision_finding_photos(organization_id,site_id,finding_id,revision,state,actor_id,request_id,jpeg,redactions)
  values(p_org,p_site,p_finding,p_revision,f.state,auth.uid(),p_request,img,p_redactions) returning * into e;
  insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
  values(p_org,'tenant',auth.uid(),'attach','supervision_finding_photo',e.id::text,jsonb_build_object('site_id',p_site,'finding_id',f.id,'revision',e.revision,'size_bytes',octet_length(e.jpeg),'redactions',e.redactions));
 end if;
 return jsonb_build_object('photo_id',e.id,'finding_id',f.id,'request_id',e.request_id,'revision',e.revision,'sha256',digest,'uploaded_at',e.uploaded_at);
end $$;

create function public.get_supervision_finding_photo(p_org uuid,p_site uuid,p_finding uuid,p_photo uuid,p_signature text)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare f sv_private.supervision_findings%rowtype;e sv_private.supervision_finding_photos%rowtype;
begin
 f:=sv_private.supervision_finding_read(p_org,p_site,p_finding);
 if p_photo is null then raise exception 'Invalid photo' using errcode='22023';end if;
 perform sv_private.patrol_require_evidence_mac('supervision-read|'||auth.uid()||'|'||p_org||'|'||p_site||'|'||p_finding||'|'||p_photo,p_signature);
 select * into e from sv_private.supervision_finding_photos x where x.organization_id=p_org and x.site_id=p_site and x.finding_id=f.id and x.id=p_photo;
 if not found then return null;end if;
 return jsonb_build_object('jpeg_b64',encode(e.jpeg,'base64'),'sha256',encode(sha256(e.jpeg),'hex'),'size_bytes',octet_length(e.jpeg));
end $$;
revoke all on function sv_private.supervision_finding_read(uuid,uuid,uuid),sv_private.supervision_photo_can_upload(sv_private.supervision_findings,text),
 public.get_supervision_finding_detail(uuid,uuid,uuid),public.list_supervision_finding_history(uuid,uuid,uuid,integer),
 public.list_supervision_finding_photos(uuid,uuid,uuid),public.save_supervision_finding_photo(uuid,uuid,uuid,integer,uuid,text,integer,text),
 public.get_supervision_finding_photo(uuid,uuid,uuid,uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.get_supervision_finding_detail(uuid,uuid,uuid),public.list_supervision_finding_history(uuid,uuid,uuid,integer),
 public.list_supervision_finding_photos(uuid,uuid,uuid),public.save_supervision_finding_photo(uuid,uuid,uuid,integer,uuid,text,integer,text),
 public.get_supervision_finding_photo(uuid,uuid,uuid,uuid,text) to authenticated;
commit;
