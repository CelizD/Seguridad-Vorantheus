-- F05.04: bounded immutable master report for the completed outgoing shift.
begin;
alter table sv_private.handover_photos add column sha256_hex text;
update sv_private.handover_photos set sha256_hex=encode(sha256(jpeg),'hex');
alter table sv_private.handover_photos alter column sha256_hex set not null,add check(sha256_hex~'^[a-f0-9]{64}$'),alter column jpeg drop not null;
alter table sv_private.handover_signatures alter column strokes drop not null;
create table sv_private.handover_master_reports (
 organization_id uuid not null,handover_id uuid not null,document bytea not null check(octet_length(document) between 100 and 4000000),
 sha256_hex text not null check(sha256_hex~'^[a-f0-9]{64}$'),manifest_sha256 text not null check(manifest_sha256~'^[a-f0-9]{64}$'),
 generated_at timestamptz not null default clock_timestamp(),generated_by uuid not null,
 primary key(organization_id,handover_id),
 foreign key(organization_id,handover_id) references sv_private.shift_handovers(organization_id,id),
 foreign key(organization_id,generated_by) references public.organization_members(organization_id,user_id)
);
alter table sv_private.handover_master_reports enable row level security;
revoke all on sv_private.handover_master_reports from public,anon,authenticated,service_role;
create function sv_private.handover_photo_digest() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.jpeg is null or exists(select 1 from sv_private.handover_master_reports r where r.organization_id=new.organization_id and r.handover_id=new.handover_id) then raise exception 'Photo already consolidated' using errcode='55000';end if;
 new.sha256_hex:=encode(sha256(new.jpeg),'hex');return new;
end $$;
create trigger handover_photo_digest_before_insert before insert on sv_private.handover_photos for each row execute function sv_private.handover_photo_digest();
create or replace function public.save_handover_photo(p_org uuid,p_handover uuid,p_side text,p_request uuid,p_jpeg_b64 text,p_redactions integer,p_signature text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare h sv_private.shift_handovers%rowtype;s sv_private.work_shifts%rowtype;e sv_private.handover_photos%rowtype;
 v_shift uuid;img bytea;digest text;
begin
 if p_handover is null or p_request is null or p_side is null or p_side not in ('outgoing','incoming')
 or p_jpeg_b64 is null or char_length(p_jpeg_b64)>86000 or p_redactions is null or p_redactions not between 0 and 30 then raise exception 'Invalid photo' using errcode='22023';end if;
 select * into h from sv_private.shift_handovers x where x.organization_id=p_org and x.id=p_handover;
 if not found or (p_side='outgoing' and h.outgoing_user_id<>auth.uid()) or (p_side='incoming' and h.incoming_user_id<>auth.uid()) then raise exception 'Forbidden handover' using errcode='42501';end if;
 v_shift:=case when p_side='outgoing' then h.outgoing_shift_id else h.incoming_shift_id end;
 s:=sv_private.visitor_lock_shift(p_org,v_shift);
 img:=decode(p_jpeg_b64,'base64');
 if octet_length(img) not between 100 and 64000 or substring(img from 1 for 2)<>decode('ffd8','hex') or substring(img from octet_length(img)-1)<>decode('ffd9','hex') then raise exception 'Invalid JPEG' using errcode='22023';end if;
 digest:=encode(sha256(img),'hex');
 perform sv_private.patrol_require_evidence_mac('handover-photo|'||auth.uid()||'|'||p_org||'|'||p_handover||'|'||p_side||'|'||p_request||'|'||p_redactions||'|'||digest,p_signature);
 select * into h from sv_private.shift_handovers x where x.organization_id=p_org and x.id=p_handover for update;
 if not found or h.site_id<>s.site_id or h.post_id<>s.post_id or
 (p_side='outgoing' and (h.outgoing_shift_id<>s.id or h.outgoing_user_id<>auth.uid())) or
 (p_side='incoming' and (h.incoming_shift_id<>s.id or h.incoming_user_id<>auth.uid())) then raise exception 'Forbidden handover' using errcode='42501';end if;
 select * into e from sv_private.handover_photos x where x.organization_id=p_org and x.handover_id=p_handover and x.side=p_side;
 if found then
  if e.request_id<>p_request or e.redactions<>p_redactions or e.sha256_hex<>digest then raise exception 'Photo already confirmed' using errcode='40001';end if;
 else
  if not sv_private.patrol_shift_open(s,clock_timestamp()) then raise exception 'Shift closed' using errcode='55000';end if;
  if exists(select 1 from sv_private.handover_photos x where x.organization_id=p_org and x.user_id=auth.uid() and x.request_id=p_request) then raise exception 'Request conflict' using errcode='22023';end if;
  insert into sv_private.handover_photos(organization_id,handover_id,side,shift_id,user_id,request_id,jpeg,redactions)
  values(p_org,p_handover,p_side,s.id,auth.uid(),p_request,img,p_redactions) returning * into e;
  insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
  values(p_org,'tenant',auth.uid(),'insert','handover_photos',p_handover::text,jsonb_build_object('side',p_side,'shift_id',s.id,'size_bytes',octet_length(e.jpeg),'redactions',e.redactions));
 end if;
 return jsonb_build_object('handover_id',p_handover,'side',p_side,'request_id',e.request_id,'sha256',digest,'uploaded_at',e.uploaded_at);
end $$;
create or replace function public.get_handover_photo_file(p_org uuid,p_handover uuid,p_side text,p_own boolean,p_signature text)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare h sv_private.shift_handovers%rowtype;e sv_private.handover_photos%rowtype;
begin
 if p_handover is null or p_side is null or p_side not in ('outgoing','incoming') or p_own is null then raise exception 'Invalid photo' using errcode='22023';end if;
 select * into h from sv_private.shift_handovers x where x.organization_id=p_org and x.id=p_handover;
 if not found or (p_own and (not sv_private.patrol_is_operator(p_org) or (p_side='outgoing' and h.outgoing_user_id<>auth.uid()) or (p_side='incoming' and h.incoming_user_id<>auth.uid())))
 or (not p_own and not sv_private.instruction_can_supervise(p_org,h.site_id)) then raise exception 'Forbidden handover' using errcode='42501';end if;
 perform sv_private.patrol_require_evidence_mac('handover-read|'||auth.uid()||'|'||p_org||'|'||p_handover||'|'||p_side||'|'||p_own::text,p_signature);
 select * into e from sv_private.handover_photos x where x.organization_id=p_org and x.handover_id=p_handover and x.side=p_side;
 if not found or e.jpeg is null then return null;end if;
 return jsonb_build_object('jpeg_b64',encode(e.jpeg,'base64'),'sha256',encode(sha256(e.jpeg),'hex'),'size_bytes',octet_length(e.jpeg));
end $$;

create function sv_private.master_report_meta(p_org uuid,p_handover uuid) returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('handover_id',r.handover_id,'sha256',r.sha256_hex,'size_bytes',octet_length(r.document),'generated_at',r.generated_at)
 from sv_private.handover_master_reports r where r.organization_id=p_org and r.handover_id=p_handover
$$;
create function sv_private.master_report_ready(h sv_private.shift_handovers) returns boolean language sql stable set search_path='' as $$
 select h.received_at is not null
 and exists(select 1 from sv_private.attendance_events a where a.organization_id=h.organization_id and a.shift_id=h.outgoing_shift_id and a.kind='in')
 and exists(select 1 from sv_private.attendance_events a where a.organization_id=h.organization_id and a.shift_id=h.outgoing_shift_id and a.kind='out')
 and not exists(select 1 from sv_private.attendance_operations a where a.organization_id=h.organization_id and a.shift_id=h.outgoing_shift_id and a.status='pending_review')
 and (select count(*) from sv_private.handover_signatures s where s.organization_id=h.organization_id and s.handover_id=h.id and s.strokes is not null)=2
 and (select count(*) from sv_private.handover_photos p where p.organization_id=h.organization_id and p.handover_id=h.id and p.jpeg is not null)=2
 and not exists(select 1 from sv_private.patrol_runs r where r.organization_id=h.organization_id and r.shift_id=h.outgoing_shift_id and not exists(select 1 from sv_private.patrol_reports p where p.organization_id=r.organization_id and p.run_id=r.id))
$$;
create function sv_private.master_report_scope(p_org uuid,p_handover uuid) returns sv_private.shift_handovers
language plpgsql stable set search_path='' as $$
declare h sv_private.shift_handovers%rowtype;
begin
 select * into h from sv_private.shift_handovers x where x.organization_id=p_org and x.id=p_handover;
 if not found or not sv_private.instruction_can_supervise(p_org,h.site_id) then raise exception 'Forbidden report' using errcode='42501';end if;
 return h;
end $$;
create function public.list_handover_master_status(p_org uuid,p_handovers uuid[],p_own boolean)
returns table(handover_id uuid,ready boolean,report jsonb)
language plpgsql stable security definer set search_path='' as $$
begin
 if p_handovers is null or cardinality(p_handovers)>21 or p_own is null then raise exception 'Invalid filter' using errcode='22023';end if;
 if (p_own and not sv_private.patrol_is_operator(p_org)) or (not p_own and not sv_private.has_role(p_org,array['owner','admin','supervisor'])) then raise exception 'Forbidden' using errcode='42501';end if;
 return query select h.id,case when r.handover_id is not null then false else sv_private.master_report_ready(h) end,sv_private.master_report_meta(p_org,h.id)
 from sv_private.shift_handovers h left join sv_private.handover_master_reports r on r.organization_id=h.organization_id and r.handover_id=h.id
 where h.organization_id=p_org and h.id=any(p_handovers) and ((p_own and auth.uid() in (h.outgoing_user_id,h.incoming_user_id)) or (not p_own and sv_private.instruction_can_supervise(p_org,h.site_id)));
end $$;

-- Bounded snapshot, no silent truncation. Visitor names and GPS coordinates omitted.
create function sv_private.master_report_manifest(h sv_private.shift_handovers) returns jsonb
language plpgsql stable set search_path='' as $$
declare s sv_private.work_shifts%rowtype;entries jsonb;incidents jsonb;patrols jsonb;participants jsonb;attendance jsonb;v_in bigint;v_out bigint;
begin
 if not sv_private.master_report_ready(h) then raise exception 'Complete shift, signatures and patrol PDFs first' using errcode='55000';end if;
 select * into s from sv_private.work_shifts x where x.organization_id=h.organization_id and x.id=h.outgoing_shift_id;
 if (select count(*) from sv_private.logbook_entries e where e.organization_id=h.organization_id and e.shift_id=s.id)>150
 or (select count(*) from sv_private.incidents i where i.organization_id=h.organization_id and i.shift_id=s.id)>100
 or (select count(*) from sv_private.patrol_runs r where r.organization_id=h.organization_id and r.shift_id=s.id)>100 then raise exception 'Report exceeds row limit' using errcode='55000';end if;
 select coalesce(jsonb_agg(jsonb_build_object('recorded_at',e.recorded_at,'category',e.category,'body',e.body) order by e.recorded_at,e.id),'[]'::jsonb) into entries from sv_private.logbook_entries e where e.organization_id=h.organization_id and e.shift_id=s.id;
 select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'reported_at',i.reported_at,'category',i.category,'severity',i.severity,'title',i.title,'description',i.description,'status',i.status) order by i.reported_at,i.id),'[]'::jsonb) into incidents from sv_private.incidents i where i.organization_id=h.organization_id and i.shift_id=s.id;
 select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'route_name',r.route_name,'status',r.effective_status,'started_at',r.started_at,'closed_at',r.effective_closed_at,'visited',r.visited_points,'total',r.total_points,'pdf_sha256',p.sha256_hex) order by r.started_at,r.id),'[]'::jsonb) into patrols
 from sv_private.patrol_run_summary r join sv_private.patrol_reports p on p.organization_id=r.organization_id and p.run_id=r.id where r.organization_id=h.organization_id and r.shift_id=s.id;
 select coalesce(jsonb_agg(jsonb_build_object('kind',a.kind,'recorded_at',a.recorded_at,'location_status',a.location_status,'source',a.source) order by a.recorded_at,a.kind),'[]'::jsonb) into attendance from sv_private.attendance_events a where a.organization_id=h.organization_id and a.shift_id=s.id;
 select count(*) into v_in from sv_private.visitor_visits v where v.organization_id=h.organization_id and v.entry_shift_id=s.id;
 select count(*) into v_out from sv_private.visitor_visits v where v.organization_id=h.organization_id and v.exit_shift_id=s.id;
 select jsonb_agg(jsonb_build_object('side',e.side,'name',u.display_name,'shift_id',e.shift_id,'signed_at',e.signed_at,'uploaded_at',p.uploaded_at,'strokes',e.strokes,'consent_version',e.consent_version,'signature_sha256',e.signature_sha256,'snapshot_sha256',e.snapshot_sha256,'photo_sha256',p.sha256_hex,'jpeg_b64',encode(p.jpeg,'base64'),'redactions',p.redactions) order by e.side desc) into participants
 from sv_private.handover_signatures e join sv_private.handover_photos p using(organization_id,handover_id,side)
 join sv_private.personnel_profiles u on u.organization_id=e.organization_id and u.user_id=e.user_id
 where e.organization_id=h.organization_id and e.handover_id=h.id;
 if exists(select 1 from sv_private.handover_signatures e join sv_private.handover_photos p using(organization_id,handover_id,side) where e.organization_id=h.organization_id and e.handover_id=h.id and (e.snapshot->>'photo_sha256' is distinct from p.sha256_hex or p.sha256_hex is distinct from encode(sha256(p.jpeg),'hex') or e.signature_sha256 is distinct from encode(sha256(convert_to(e.strokes,'UTF8')),'hex') or e.snapshot_sha256 is distinct from encode(sha256(convert_to(e.snapshot::text,'UTF8')),'hex'))) then raise exception 'Evidence integrity' using errcode='55000';end if;
 return jsonb_build_object('handover_id',h.id,'shift_id',s.id,'organization_name',(select o.name from public.organizations o where o.id=h.organization_id),
 'site_name',(select x.name from public.sites x where x.organization_id=h.organization_id and x.id=h.site_id),'post_name',(select x.name from public.posts x where x.organization_id=h.organization_id and x.id=h.post_id),
 'time_zone',s.time_zone,'starts_at',s.starts_at,'ends_at',s.ends_at,'prepared_at',h.prepared_at,'received_at',h.received_at,
 'logbook_count',h.logbook_count,'open_visitor_count',h.open_visitor_count,'open_incident_count',h.open_incident_count,
 'visitors_in',v_in,'visitors_out',v_out,'participants',participants,'attendance',attendance,'logbook',entries,'incidents',incidents,'patrols',patrols);
end $$;
create function public.prepare_handover_master(p_org uuid,p_handover uuid,p_signature text) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare h sv_private.shift_handovers%rowtype;manifest jsonb;meta jsonb;
begin
 h:=sv_private.master_report_scope(p_org,p_handover);
 perform sv_private.patrol_require_evidence_mac('master-prepare|'||auth.uid()||'|'||p_org||'|'||p_handover,p_signature);
 meta:=sv_private.master_report_meta(p_org,p_handover);if meta is not null then return jsonb_build_object('report',meta);end if;
 manifest:=sv_private.master_report_manifest(h);
 return jsonb_build_object('manifest',manifest,'manifest_sha256',encode(sha256(convert_to(manifest::text,'UTF8')),'hex'));
end $$;
create function public.commit_handover_master(p_org uuid,p_handover uuid,p_manifest_sha256 text,p_pdf_b64 text,p_signature text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare h sv_private.shift_handovers%rowtype;manifest jsonb;meta jsonb;pdf bytea;digest text;
begin
 if p_manifest_sha256 is null or p_manifest_sha256 !~ '^[a-f0-9]{64}$' or p_pdf_b64 is null or char_length(p_pdf_b64)>5333336 then raise exception 'Invalid report' using errcode='22023';end if;
 h:=sv_private.master_report_scope(p_org,p_handover);
 pdf:=decode(p_pdf_b64,'base64');if octet_length(pdf) not between 100 and 4000000 or substring(pdf from 1 for 5)<>convert_to('%PDF-','UTF8') then raise exception 'Invalid PDF' using errcode='22023';end if;
 digest:=encode(sha256(pdf),'hex');
 perform sv_private.patrol_require_evidence_mac('master-commit|'||auth.uid()||'|'||p_org||'|'||p_handover||'|'||p_manifest_sha256||'|'||digest,p_signature);
 perform 1 from sv_private.work_shifts s where s.organization_id=p_org and s.id=h.outgoing_shift_id for update;
 perform 1 from sv_private.shift_handovers x where x.organization_id=p_org and x.id=p_handover for update;
 h:=sv_private.master_report_scope(p_org,p_handover);
 meta:=sv_private.master_report_meta(p_org,p_handover);if meta is not null then return meta;end if;
 manifest:=sv_private.master_report_manifest(h);
 if encode(sha256(convert_to(manifest::text,'UTF8')),'hex')<>p_manifest_sha256 then raise exception 'Manifest changed' using errcode='40001';end if;
 insert into sv_private.handover_master_reports(organization_id,handover_id,document,sha256_hex,manifest_sha256,generated_by)
 values(p_org,p_handover,pdf,digest,p_manifest_sha256,auth.uid());
 update sv_private.handover_photos set jpeg=null where organization_id=p_org and handover_id=p_handover;
 update sv_private.handover_signatures set strokes=null where organization_id=p_org and handover_id=p_handover;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'insert','handover_master_reports',p_handover::text,jsonb_build_object('size_bytes',octet_length(pdf),'sha256',digest,'temporary_photos_removed',2,'temporary_traces_removed',2,'local_sync_review_ack',true));
 return sv_private.master_report_meta(p_org,p_handover);
end $$;
create function public.get_handover_master_file(p_org uuid,p_handover uuid,p_signature text) returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 perform sv_private.master_report_scope(p_org,p_handover);
 perform sv_private.patrol_require_evidence_mac('master-read|'||auth.uid()||'|'||p_org||'|'||p_handover,p_signature);
 return (select sv_private.master_report_meta(p_org,p_handover)||jsonb_build_object('pdf_b64',encode(r.document,'base64')) from sv_private.handover_master_reports r where r.organization_id=p_org and r.handover_id=p_handover);
end $$;
revoke all on function sv_private.handover_photo_digest(),sv_private.master_report_meta(uuid,uuid),sv_private.master_report_ready(sv_private.shift_handovers),sv_private.master_report_scope(uuid,uuid),sv_private.master_report_manifest(sv_private.shift_handovers) from public,anon,authenticated,service_role;
revoke all on function public.list_handover_master_status(uuid,uuid[],boolean),public.prepare_handover_master(uuid,uuid,text),public.commit_handover_master(uuid,uuid,text,text,text),public.get_handover_master_file(uuid,uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.list_handover_master_status(uuid,uuid[],boolean),public.prepare_handover_master(uuid,uuid,text),public.commit_handover_master(uuid,uuid,text,text,text),public.get_handover_master_file(uuid,uuid,text) to authenticated;
commit;
