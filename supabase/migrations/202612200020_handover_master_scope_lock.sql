-- F05.05: scope revocation and report confirmation serialize on shared locks.
begin;
create or replace function public.commit_handover_master(p_org uuid,p_handover uuid,p_manifest_sha256 text,p_pdf_b64 text,p_signature text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare h sv_private.shift_handovers%rowtype;manifest jsonb;meta jsonb;pdf bytea;digest text;
begin
 if p_manifest_sha256 is null or p_manifest_sha256 !~ '^[a-f0-9]{64}$' or p_pdf_b64 is null or char_length(p_pdf_b64)>5333336 then raise exception 'Invalid report' using errcode='22023';end if;
 h:=sv_private.master_report_scope(p_org,p_handover);
 -- Serialize a write against revocation of membership or site assignment.
 -- Same order as the operator paths: membership, assignment, shift, handover.
 perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() for share;
 perform 1 from public.site_assignments a where a.organization_id=p_org and a.site_id=h.site_id and a.user_id=auth.uid() for share;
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
commit;
