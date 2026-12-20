-- F03.03: server-authenticated masked JPEGs, one PDF per closed run and transactional image cleanup.
begin;
create table sv_private.patrol_evidence_key (
 singleton boolean primary key default true check(singleton),secret bytea not null check(octet_length(secret)=32)
);
create table sv_private.patrol_evidence (
 organization_id uuid not null,run_id uuid not null,position integer not null,request_id uuid not null,
 jpeg bytea not null check(octet_length(jpeg) between 100 and 64000),
 redactions integer not null check(redactions between 0 and 30), uploaded_at timestamptz not null default clock_timestamp(),
 primary key(organization_id,run_id,position),unique(organization_id,run_id,request_id),
 foreign key(organization_id,run_id,position) references sv_private.patrol_visits(organization_id,run_id,position)
);
create table sv_private.patrol_reports (
 organization_id uuid not null,run_id uuid not null,document bytea not null check(octet_length(document) between 100 and 4000000),
 sha256_hex text not null check(sha256_hex ~ '^[a-f0-9]{64}$'), manifest_sha256 text not null check(manifest_sha256 ~ '^[a-f0-9]{64}$'),
 image_count integer not null check(image_count between 0 and 50), generated_at timestamptz not null default clock_timestamp(),generated_by uuid not null,
 primary key(organization_id,run_id),foreign key(organization_id,run_id) references sv_private.patrol_runs(organization_id,id)
);
alter table sv_private.patrol_evidence_key enable row level security;
alter table sv_private.patrol_evidence enable row level security;
alter table sv_private.patrol_reports enable row level security;
revoke all on sv_private.patrol_evidence_key,sv_private.patrol_evidence,sv_private.patrol_reports from public,anon,authenticated,service_role;
-- Existing pre-F03.03 runs retain their original rules. New runs require evidence.
alter table sv_private.patrol_runs add column evidence_required boolean not null default false;
alter table sv_private.patrol_runs alter column evidence_required set default true;

-- Only the trusted provisioning shell can install/rotate the dedicated evidence key.
-- The web process never receives the service_role credential.
create function public.configure_patrol_evidence_key(p_key text) returns void
language plpgsql security definer set search_path='' as $$
begin
 if p_key is null or p_key !~ '^[a-f0-9]{64}$' then raise exception 'Invalid evidence key' using errcode='22023';end if;
 insert into sv_private.patrol_evidence_key(singleton,secret) values(true,decode(p_key,'hex'))
 on conflict(singleton) do update set secret=excluded.secret;
end $$;
revoke all on function public.configure_patrol_evidence_key(text) from public,anon,authenticated,service_role;
grant execute on function public.configure_patrol_evidence_key(text) to service_role;

-- HMAC-SHA256 with the built-in SHA256 (no extension dependency). Ordinary requests carry
-- only a signature bound to the actor, tenant, operation and exact payload digest.
create function sv_private.patrol_evidence_mac(p_message text) returns text
language plpgsql stable set search_path='' as $$
declare k bytea;pad bytea;inner_pad bytea;outer_pad bytea;i integer;
begin
 select secret into k from sv_private.patrol_evidence_key where singleton;
 if k is null then raise exception 'Evidence key not configured' using errcode='55000';end if;
 pad:=k||decode(repeat('00',32),'hex');inner_pad:=pad;outer_pad:=pad;
 for i in 0..63 loop
  inner_pad:=set_byte(inner_pad,i,get_byte(pad,i)#54);
  outer_pad:=set_byte(outer_pad,i,get_byte(pad,i)#92);
 end loop;
 return encode(sha256(outer_pad||sha256(inner_pad||convert_to(p_message,'UTF8'))),'hex');
end $$;
create function sv_private.patrol_require_evidence_mac(p_message text,p_signature text) returns void
language plpgsql stable set search_path='' as $$
declare expected bytea;actual bytea;diff integer:=0;i integer;
begin
 if p_signature is null or p_signature !~ '^[a-f0-9]{64}$' then raise exception 'Server signature required' using errcode='42501';end if;
 expected:=decode(sv_private.patrol_evidence_mac(p_message),'hex');actual:=decode(p_signature,'hex');
 for i in 0..31 loop diff:=diff|(get_byte(expected,i)#get_byte(actual,i));end loop;
 if diff<>0 then raise exception 'Invalid server signature' using errcode='42501';end if;
end $$;

create function sv_private.patrol_evidence_gate() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if tg_table_name='patrol_runs' then
  if tg_op='INSERT' then
   if new.evidence_required and not exists(select 1 from sv_private.patrol_evidence_key) then raise exception 'Evidence not configured' using errcode='55000';end if;
  elsif new.status='completed' and old.status<>'completed' and new.evidence_required and exists(
   select 1 from sv_private.patrol_visits v where v.organization_id=new.organization_id and v.run_id=new.id and not exists(select 1 from sv_private.patrol_evidence e where e.organization_id=v.organization_id and e.run_id=v.run_id and e.position=v.position))
   then raise exception 'Missing point evidence' using errcode='55000';end if;
 else
  if exists(select 1 from sv_private.patrol_runs r where r.organization_id=new.organization_id and r.id=new.run_id and r.evidence_required)
   and exists(select 1 from sv_private.patrol_visits v where v.organization_id=new.organization_id and v.run_id=new.run_id and v.position<new.position and not exists(select 1 from sv_private.patrol_evidence e where e.organization_id=v.organization_id and e.run_id=v.run_id and e.position=v.position))
   then raise exception 'Previous point evidence required' using errcode='55000';end if;
 end if;
 return new;
end $$;
create trigger patrol_evidence_start_finish before insert or update of status on sv_private.patrol_runs for each row execute function sv_private.patrol_evidence_gate();
create trigger patrol_evidence_before_next_visit before insert on sv_private.patrol_visits for each row execute function sv_private.patrol_evidence_gate();

create function sv_private.patrol_report_meta(p_org uuid,p_run uuid) returns jsonb
language sql stable set search_path='' as $$
 select jsonb_build_object('run_id',r.run_id,'sha256',r.sha256_hex,'size_bytes',octet_length(r.document),'image_count',r.image_count,'generated_at',r.generated_at)
 from sv_private.patrol_reports r where r.organization_id=p_org and r.run_id=p_run
$$;

create function public.get_patrol_evidence_state(p_org uuid,p_run uuid,p_own boolean) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare detail jsonb;required boolean;positions jsonb;
begin
 detail:=public.get_patrol_run(p_org,p_run,p_own);
 if detail is null then return null;end if;
 select r.evidence_required into required from sv_private.patrol_runs r where r.organization_id=p_org and r.id=p_run;
 select coalesce(jsonb_agg(e.position order by e.position),'[]'::jsonb) into positions from sv_private.patrol_evidence e where e.organization_id=p_org and e.run_id=p_run;
 return jsonb_build_object('required',required,'positions',positions,'report',sv_private.patrol_report_meta(p_org,p_run));
end $$;

create function public.save_patrol_evidence(p_org uuid,p_run uuid,p_position integer,p_request uuid,p_jpeg_b64 text,p_redactions integer,p_signature text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare r sv_private.patrol_runs%rowtype;s sv_private.work_shifts%rowtype;e sv_private.patrol_evidence%rowtype;img bytea;digest text;
begin
 if p_run is null or p_position is null or p_position not between 1 and 50 or p_request is null or p_redactions is null or p_redactions not between 0 and 30
 or p_jpeg_b64 is null or char_length(p_jpeg_b64)>86000 then raise exception 'Invalid evidence' using errcode='22023';end if;
 perform sv_private.patrol_lock_actor(p_org);
 img:=decode(p_jpeg_b64,'base64');
 if octet_length(img) not between 100 and 64000 or substring(img from 1 for 2)<>decode('ffd8','hex') or substring(img from octet_length(img)-1)<>decode('ffd9','hex') then raise exception 'Invalid JPEG' using errcode='22023';end if;
 digest:=encode(sha256(img),'hex');
 perform sv_private.patrol_require_evidence_mac('photo|'||auth.uid()||'|'||p_org||'|'||p_run||'|'||p_position||'|'||p_request||'|'||p_redactions||'|'||digest,p_signature);
 select * into r from sv_private.patrol_runs x where x.organization_id=p_org and x.id=p_run and x.user_id=auth.uid();
 if not found then raise exception 'Forbidden run' using errcode='42501';end if;
 select * into s from sv_private.work_shifts x where x.organization_id=p_org and x.id=r.shift_id for update;
 select * into r from sv_private.patrol_runs x where x.organization_id=p_org and x.id=p_run for update;
 select * into e from sv_private.patrol_evidence x where x.organization_id=p_org and x.run_id=p_run and x.position=p_position;
 if found then
  if e.request_id<>p_request or sha256(e.jpeg)<>sha256(img) or e.redactions<>p_redactions then raise exception 'Evidence already confirmed' using errcode='40001';end if;
  return jsonb_build_object('run_id',p_run,'position',p_position,'request_id',p_request,'sha256',digest);
 end if;
 if r.status<>'in_progress' or not sv_private.patrol_shift_open(s,clock_timestamp()) then raise exception 'Run closed' using errcode='55000';end if;
 perform sv_private.patrol_require_assignment(s);
 if exists(select 1 from sv_private.patrol_reports x where x.organization_id=p_org and x.run_id=p_run) or not exists(select 1 from sv_private.patrol_visits v where v.organization_id=p_org and v.run_id=p_run and v.position=p_position) then raise exception 'Visit required' using errcode='55000';end if;
 insert into sv_private.patrol_evidence(organization_id,run_id,position,request_id,jpeg,redactions) values(p_org,p_run,p_position,p_request,img,p_redactions);
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details) values(p_org,'tenant',auth.uid(),'insert','patrol_evidence',p_run::text,jsonb_build_object('position',p_position,'size_bytes',octet_length(img),'redactions',p_redactions));
 return jsonb_build_object('run_id',p_run,'position',p_position,'request_id',p_request,'sha256',digest);
end $$;

-- Internal input is frozen by closed run and hash comparison at commit. It deliberately
-- does not use the raw QR token or configured site coordinates: only visits' captured location.
create function sv_private.patrol_report_manifest(p_org uuid,p_run uuid) returns jsonb
language plpgsql stable set search_path='' as $$
declare r sv_private.patrol_run_summary%rowtype;points jsonb;
begin
 select * into r from sv_private.patrol_run_summary x where x.organization_id=p_org and x.id=p_run;
 if not found or r.effective_status='in_progress' then raise exception 'Close the patrol first' using errcode='55000';end if;
 select jsonb_agg(jsonb_build_object('position',x.position,'point_code',x.point_code,'name',x.name,
 'recorded_at',v.recorded_at,'location_status',v.location_status,'latitude',v.latitude,'longitude',v.longitude,'distance_m',v.distance_m,'accuracy_m',v.accuracy_m,
 'jpeg_b64',case when e.jpeg is not null then encode(e.jpeg,'base64') end,'redactions',e.redactions) order by x.position) into points
 from sv_private.patrol_run_steps x left join sv_private.patrol_visits v on v.organization_id=x.organization_id and v.run_id=x.run_id and v.position=x.position
 left join sv_private.patrol_evidence e on e.organization_id=x.organization_id and e.run_id=x.run_id and e.position=x.position
 where x.organization_id=p_org and x.run_id=p_run;
 return jsonb_build_object('run_id',r.id,'shift_id',r.shift_id,'organization_name',(select o.name from public.organizations o where o.id=p_org),'route_name',r.route_name,'route_version',r.route_version,'site_name',r.site_name,'post_name',r.post_name,'guard_name',r.guard_name,'started_at',r.started_at,'closed_at',r.effective_closed_at,'time_zone',r.time_zone,'status',r.effective_status,'close_reason',r.effective_reason,'total_points',r.total_points,'visited_points',r.visited_points,'unverified_points',r.unverified_points,'points',points);
end $$;

create function public.prepare_patrol_report(p_org uuid,p_run uuid,p_own boolean,p_signature text) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare d jsonb;manifest jsonb;meta jsonb;
begin
 d:=public.get_patrol_run(p_org,p_run,p_own);if d is null then raise exception 'Forbidden run' using errcode='42501';end if;
 perform sv_private.patrol_require_evidence_mac('prepare|'||auth.uid()||'|'||p_org||'|'||p_run||'|'||p_own::text,p_signature);
 meta:=sv_private.patrol_report_meta(p_org,p_run);if meta is not null then return jsonb_build_object('report',meta);end if;
 manifest:=sv_private.patrol_report_manifest(p_org,p_run);
 return jsonb_build_object('manifest',manifest,'manifest_sha256',encode(sha256(convert_to(manifest::text,'UTF8')),'hex'));
end $$;
create function public.commit_patrol_report(p_org uuid,p_run uuid,p_own boolean,p_manifest_sha256 text,p_pdf_b64 text,p_signature text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare d jsonb;manifest jsonb;meta jsonb;pdf bytea;digest text;count_images integer;
begin
 if p_manifest_sha256 is null or p_manifest_sha256 !~ '^[a-f0-9]{64}$' or p_pdf_b64 is null or char_length(p_pdf_b64)>5333336 then raise exception 'Invalid report' using errcode='22023';end if;
 d:=public.get_patrol_run(p_org,p_run,p_own);if d is null then raise exception 'Forbidden run' using errcode='42501';end if;
 pdf:=decode(p_pdf_b64,'base64');
 if octet_length(pdf) not between 100 and 4000000 or substring(pdf from 1 for 5)<>convert_to('%PDF-','UTF8') then raise exception 'Invalid PDF' using errcode='22023';end if;
 digest:=encode(sha256(pdf),'hex');
 perform sv_private.patrol_require_evidence_mac('commit|'||auth.uid()||'|'||p_org||'|'||p_run||'|'||p_own::text||'|'||p_manifest_sha256||'|'||digest,p_signature);
 perform 1 from sv_private.patrol_runs r where r.organization_id=p_org and r.id=p_run for update;
 -- Recheck live scope after the lock. On replay, return the original committed report.
 d:=public.get_patrol_run(p_org,p_run,p_own);if d is null then raise exception 'Forbidden run' using errcode='42501';end if;
 meta:=sv_private.patrol_report_meta(p_org,p_run);if meta is not null then return meta;end if;
 manifest:=sv_private.patrol_report_manifest(p_org,p_run);
 if encode(sha256(convert_to(manifest::text,'UTF8')),'hex')<>p_manifest_sha256 then raise exception 'Manifest changed; regenerate' using errcode='40001';end if;
 select count(*)::integer into count_images from sv_private.patrol_evidence e where e.organization_id=p_org and e.run_id=p_run;
 insert into sv_private.patrol_reports(organization_id,run_id,document,sha256_hex,manifest_sha256,image_count,generated_by)
 values(p_org,p_run,pdf,digest,p_manifest_sha256,count_images,auth.uid());
 -- Same transaction: a failure to commit the PDF cannot remove evidence.
 delete from sv_private.patrol_evidence e where e.organization_id=p_org and e.run_id=p_run;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details) values(p_org,'tenant',auth.uid(),'insert','patrol_reports',p_run::text,jsonb_build_object('size_bytes',octet_length(pdf),'image_count',count_images,'temporary_images_removed',count_images,'sha256',digest));
 return sv_private.patrol_report_meta(p_org,p_run);
end $$;
create function public.get_patrol_report_file(p_org uuid,p_run uuid,p_own boolean) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare d jsonb;
begin
 d:=public.get_patrol_run(p_org,p_run,p_own);if d is null then return null;end if;
 return (select sv_private.patrol_report_meta(p_org,p_run)||jsonb_build_object('pdf_b64',encode(r.document,'base64')) from sv_private.patrol_reports r where r.organization_id=p_org and r.run_id=p_run);
end $$;

revoke all on function sv_private.patrol_evidence_mac(text),sv_private.patrol_require_evidence_mac(text,text),sv_private.patrol_evidence_gate(),sv_private.patrol_report_meta(uuid,uuid),sv_private.patrol_report_manifest(uuid,uuid) from public,anon,authenticated,service_role;
revoke all on function public.get_patrol_evidence_state(uuid,uuid,boolean),public.save_patrol_evidence(uuid,uuid,integer,uuid,text,integer,text),public.prepare_patrol_report(uuid,uuid,boolean,text),public.commit_patrol_report(uuid,uuid,boolean,text,text,text),public.get_patrol_report_file(uuid,uuid,boolean) from public,anon,authenticated,service_role;
grant execute on function public.get_patrol_evidence_state(uuid,uuid,boolean),public.save_patrol_evidence(uuid,uuid,integer,uuid,text,integer,text),public.prepare_patrol_report(uuid,uuid,boolean,text),public.commit_patrol_report(uuid,uuid,boolean,text,text,text),public.get_patrol_report_file(uuid,uuid,boolean) to authenticated;
commit;
