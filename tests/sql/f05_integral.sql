\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000091','hp-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000092','hp-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000093','hp-guard@example.test',now()),
('00000000-0000-4000-8000-000000000094','hp-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000095','hp-supervisor@example.test',now());
set local role service_role;
select set_config('hp.a',public.provision_organization('90000000-0000-4000-8000-000000000091','Patrol A','00000000-0000-4000-8000-000000000091')::text,true);
select set_config('hp.b',public.provision_organization('90000000-0000-4000-8000-000000000092','Patrol B','00000000-0000-4000-8000-000000000092')::text,true);
reset role;
select set_config('hp.site','92000000-0000-4000-8000-000000000091',true);
select set_config('hp.other_site','92000000-0000-4000-8000-000000000092',true);
select set_config('hp.bsite','92000000-0000-4000-8000-000000000093',true);
select set_config('hp.post','93000000-0000-4000-8000-000000000091',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000093','guard'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000094','guard'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000095','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000091',current_setting('hp.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000092',current_setting('hp.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('hp.site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A1'),
(current_setting('hp.other_site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A2'),
(current_setting('hp.bsite')::uuid,current_setting('hp.b')::uuid,'91000000-0000-4000-8000-000000000092','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('hp.post')::uuid,current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000092',current_setting('hp.a')::uuid,current_setting('hp.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000093',current_setting('hp.b')::uuid,current_setting('hp.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000095'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000093'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000094');
set local role service_role;
select public.configure_patrol_evidence_key(repeat('11',32));
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$
declare a uuid:=current_setting('hp.a')::uuid;g uuid:='00000000-0000-4000-8000-000000000093';post uuid:=current_setting('hp.post')::uuid;si uuid:=current_setting('hp.site')::uuid;p1 uuid;p2 uuid;r uuid;v uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');
begin
 perform public.upsert_personnel_profile(a,g,'HP-93','Guard Fictitious');
 perform public.set_personnel_post(a,g,post,true);
 perform set_config('hp.shift',public.schedule_work_shift(a,g,post,t-interval '30 minutes',t+interval '1 hour','UTC',5)::text,true);
 g:='00000000-0000-4000-8000-000000000094';
 perform public.upsert_personnel_profile(a,g,'HP-94','Second Guard');perform public.set_personnel_post(a,g,post,true);
 perform set_config('hp.second_shift',public.schedule_work_shift(a,g,post,t-interval '10 minutes',t+interval '2 hours','UTC',5)::text,true);
 p1:=public.save_patrol_point(a,si,null,null,'F05-1','Gate','',null,null,null);
 p2:=public.save_patrol_point(a,si,null,null,'F05-2','Warehouse','',null,null,null);
 r:=public.save_patrol_route(a,si,post,null,null,'F05 route',60,array[p1,p2]);select revision_id into v from public.list_patrol_routes(a,si) where route_id=r;
 perform public.set_patrol_route_enabled(a,si,r,v,true);
 perform set_config('hp.patrolroute',r::text,true);perform set_config('hp.patrolrev',v::text,true);perform set_config('hp.patrolrun',gen_random_uuid()::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$
declare a uuid:=current_setting('hp.a')::uuid;s uuid:=current_setting('hp.shift')::uuid;n uuid:=current_setting('hp.second_shift')::uuid;
begin
 perform public.submit_attendance_operation(a,s,'in',gen_random_uuid(),clock_timestamp(),true);
 perform public.start_patrol_run(a,s,current_setting('hp.patrolroute')::uuid,current_setting('hp.patrolrev')::uuid,current_setting('hp.patrolrun')::uuid);
 if public.finish_patrol_run(a,current_setting('hp.patrolrun')::uuid,gen_random_uuid(),false) is distinct from 'incomplete' then raise exception 'Expected incomplete patrol';end if;
 perform public.append_logbook_entry(a,s,gen_random_uuid(),'routine','Synthetic master log');
 perform public.register_visitor_entry(a,s,gen_random_uuid(),'Synthetic visitor','other');
 perform public.report_incident(a,s,gen_random_uuid(),'access','medium','Synthetic incident','Synthetic incident description');
 perform set_config('hp.id',public.prepare_shift_handover(a,s,n,gen_random_uuid())::text,true);
end $$;
reset role;
select set_config('hp.jpeg','/9j/2wBDAAYEBQYFBAYGBQYHBwYIChAKCgkJChQODwwQFxQYGBcUFhYaHSUfGhsjHBYWICwgIyYnKSopGR8tMC0oMCUoKSj/2wBDAQcHBwoIChMKChMoGhYaKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCj/wAARCABQAFADASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAAAAf/xAAUEAEAAAAAAAAAAAAAAAAAAAAA/8QAFQEBAQAAAAAAAAAAAAAAAAAAAAb/xAAUEQEAAAAAAAAAAAAAAAAAAAAA/9oADAMBAAIRAxEAPwCXAKJMgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAP//Z',true);
select set_config('hp.trace','100,100;200,200;300,150;400,300',true);
select set_config('hp.signreq1','97000000-0000-4000-8000-000000000091',true);
select set_config('hp.signreq2','97000000-0000-4000-8000-000000000092',true);
select set_config('hp.req1','96000000-0000-4000-8000-000000000091',true);
select set_config('hp.req2','96000000-0000-4000-8000-000000000092',true);
do $$
declare a text:=current_setting('hp.a');h text:=current_setting('hp.id');sha text:=encode(sha256(decode(current_setting('hp.jpeg'),'base64')),'hex');
 g1 text:='00000000-0000-4000-8000-000000000093';g2 text:='00000000-0000-4000-8000-000000000094';sup text:='00000000-0000-4000-8000-000000000095';
begin
 perform set_config('hp.sig1',sv_private.patrol_evidence_mac('handover-photo|'||g1||'|'||a||'|'||h||'|outgoing|'||current_setting('hp.req1')||'|1|'||sha),true);
 perform set_config('hp.sig2',sv_private.patrol_evidence_mac('handover-photo|'||g2||'|'||a||'|'||h||'|incoming|'||current_setting('hp.req2')||'|0|'||sha),true);
 perform set_config('hp.read1',sv_private.patrol_evidence_mac('handover-read|'||g1||'|'||a||'|'||h||'|outgoing|true'),true);
 perform set_config('hp.read2',sv_private.patrol_evidence_mac('handover-read|'||g2||'|'||a||'|'||h||'|outgoing|true'),true);
 perform set_config('hp.sign1',sv_private.patrol_evidence_mac('handover-signature|'||g1||'|'||a||'|'||h||'|outgoing|'||current_setting('hp.signreq1')||'|handover-v1|'||encode(sha256(convert_to(current_setting('hp.trace'),'UTF8')),'hex')),true);
 perform set_config('hp.signalt',sv_private.patrol_evidence_mac('handover-signature|'||g1||'|'||a||'|'||h||'|outgoing|97000000-0000-4000-8000-000000000093|handover-v1|'||encode(sha256(convert_to(current_setting('hp.trace'),'UTF8')),'hex')),true);
 perform set_config('hp.sign2',sv_private.patrol_evidence_mac('handover-signature|'||g2||'|'||a||'|'||h||'|incoming|'||current_setting('hp.signreq2')||'|handover-v1|'||encode(sha256(convert_to(current_setting('hp.trace'),'UTF8')),'hex')),true);
 perform set_config('hp.readsup',sv_private.patrol_evidence_mac('handover-read|'||sup||'|'||a||'|'||h||'|incoming|false'),true);
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$
declare a uuid:=current_setting('hp.a')::uuid;h uuid:=current_setting('hp.id')::uuid;r uuid:=current_setting('hp.req1')::uuid;img text:=current_setting('hp.jpeg');sig text:=current_setting('hp.sig1');j jsonb;k jsonb;sr uuid:=current_setting('hp.signreq1')::uuid;tr text:=current_setting('hp.trace');ss text:=current_setting('hp.sign1');
begin
 begin perform public.save_handover_photo(a,h,'outgoing',r,img,1,repeat('0',64));raise exception 'Unsigned photo';exception when insufficient_privilege then null;end;
 begin perform public.save_handover_photo(a,h,'incoming',r,img,1,sig);raise exception 'Wrong participant';exception when insufficient_privilege then null;end;
 begin perform public.save_handover_signature(a,h,'outgoing',sr,tr,'handover-v1',ss);raise exception 'Signature without photo';exception when object_not_in_prerequisite_state then null;end;
 if exists(select 1 from public.list_handover_master_status(a,array[h],true) where ready) then raise exception 'Premature master readiness';end if;
 j:=public.save_handover_photo(a,h,'outgoing',r,img,1,sig);
 if j->>'sha256' is distinct from encode(sha256(decode(img,'base64')),'hex') or public.save_handover_photo(a,h,'outgoing',r,img,1,sig) is distinct from j then raise exception 'Photo replay/digest';end if;
 begin perform public.save_handover_photo(a,h,'outgoing',r,img,2,sig);raise exception 'Changed redactions';exception when insufficient_privilege then null;end;
 if not exists(select 1 from public.list_handover_photo_status(a,array[h],true) where outgoing_photo and not incoming_photo) then raise exception 'Outgoing status';end if;
 if decode(public.get_handover_photo_file(a,h,'outgoing',true,current_setting('hp.read1'))->>'jpeg_b64','base64') is distinct from decode(img,'base64') then raise exception 'Photo file changed';end if;
 begin perform public.get_handover_photo_file(a,h,'outgoing',true,repeat('0',64));raise exception 'Unsigned read';exception when insufficient_privilege then null;end;
 begin perform 1 from sv_private.handover_photos;raise exception 'Direct read';exception when insufficient_privilege then null;end;
 begin perform public.save_handover_signature(a,h,'outgoing',sr,'10,10;10,10;10,10;10,10','handover-v1',ss);raise exception 'Blank signature';exception when invalid_parameter_value then null;end;
 begin perform public.save_handover_signature(a,h,'outgoing',sr,tr,'handover-v2',ss);raise exception 'Unknown consent';exception when invalid_parameter_value then null;end;
 begin perform public.save_handover_signature(a,h,'outgoing',sr,tr,'handover-v1',repeat('0',64));raise exception 'Unsigned signature';exception when insufficient_privilege then null;end;
 begin perform public.save_handover_signature(a,h,'incoming',sr,tr,'handover-v1',ss);raise exception 'Wrong signer';exception when insufficient_privilege then null;end;
 k:=public.save_handover_signature(a,h,'outgoing',sr,tr,'handover-v1',ss);
 if k->>'signature_sha256' is distinct from encode(sha256(convert_to(tr,'UTF8')),'hex') or public.save_handover_signature(a,h,'outgoing',sr,tr,'handover-v1',ss) is distinct from k then raise exception 'Signature replay/digest';end if;
 begin perform public.save_handover_signature(a,h,'outgoing',sr,'100,100;200,200;300,150;401,300','handover-v1',ss);raise exception 'Tampering';exception when insufficient_privilege then null;end;
 begin perform public.save_handover_signature(a,h,'outgoing','97000000-0000-4000-8000-000000000093',tr,'handover-v1',current_setting('hp.signalt'));raise exception 'Second signature';exception when serialization_failure then null;end;
 begin perform 1 from sv_private.handover_signatures;raise exception 'Direct signature read';exception when insufficient_privilege then null;end;
 if not exists(select 1 from public.list_handover_signature_status(a,array[h],true) where outgoing_signed_at is not null and incoming_signed_at is null) then raise exception 'Outgoing signed status';end if;
 perform public.submit_attendance_operation(a,current_setting('hp.shift')::uuid,'out',gen_random_uuid(),clock_timestamp(),true);
 if public.save_handover_photo(a,h,'outgoing',r,img,1,sig) is distinct from j then raise exception 'Late replay';end if;
 if public.save_handover_signature(a,h,'outgoing',sr,tr,'handover-v1',ss) is distinct from k then raise exception 'Late signature replay';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000094',true);
do $$
declare a uuid:=current_setting('hp.a')::uuid;h uuid:=current_setting('hp.id')::uuid;r uuid:=current_setting('hp.req2')::uuid;img text:=current_setting('hp.jpeg');sig text:=current_setting('hp.sig2');
begin
 begin perform public.save_handover_photo(a,h,'incoming',r,img,0,sig);raise exception 'Photo without active shift';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.get_handover_photo_file(a,h,'outgoing',true,current_setting('hp.read2'));raise exception 'Other participant file';exception when insufficient_privilege then null;end;
 perform public.submit_attendance_operation(a,current_setting('hp.second_shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
 perform public.save_handover_photo(a,h,'incoming',r,img,0,sig);
begin perform public.save_handover_signature(a,h,'incoming',current_setting('hp.signreq2')::uuid,current_setting('hp.trace'),'handover-v1',current_setting('hp.sign2'));raise exception 'Signature without preliminary receipt';exception when object_not_in_prerequisite_state then null;end;
 perform public.acknowledge_shift_handover(a,current_setting('hp.second_shift')::uuid,h,gen_random_uuid());
 perform public.save_handover_signature(a,h,'incoming',current_setting('hp.signreq2')::uuid,current_setting('hp.trace'),'handover-v1',current_setting('hp.sign2'));
 if not exists(select 1 from public.list_handover_signature_status(a,array[h],true) where outgoing_signed_at is not null and incoming_signed_at is not null) then raise exception 'Both signatures';end if;
 if not exists(select 1 from public.list_handover_photo_status(a,array[h],true) where outgoing_photo and incoming_photo) then raise exception 'Two photos';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ begin
 if not exists(select 1 from public.list_handover_signature_status(current_setting('hp.a')::uuid,array[current_setting('hp.id')::uuid],false) where outgoing_signed_at is not null and incoming_signed_at is not null) then raise exception 'Supervisor signature scope';end if;
 if public.get_handover_photo_file(current_setting('hp.a')::uuid,current_setting('hp.id')::uuid,'incoming',false,current_setting('hp.readsup')) is null then raise exception 'Supervisor protected access';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000092',true);
do $$ begin
 if exists(select 1 from public.list_handover_signature_status(current_setting('hp.b')::uuid,array[current_setting('hp.id')::uuid],false)) then raise exception 'Cross tenant signature metadata';end if;
 if exists(select 1 from public.list_handover_photo_status(current_setting('hp.b')::uuid,array[current_setting('hp.id')::uuid],false)) then raise exception 'Cross tenant metadata';end if;
 begin perform public.get_handover_photo_file(current_setting('hp.a')::uuid,current_setting('hp.id')::uuid,'incoming',false,repeat('0',64));raise exception 'Cross tenant read';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ begin
 if (select count(*) from sv_private.handover_signatures where organization_id=current_setting('hp.a')::uuid)<>2 then raise exception 'Signature duplicate';end if;
 if exists(select 1 from sv_private.handover_signatures e join sv_private.handover_photos p using(organization_id,handover_id,side) where e.snapshot->>'photo_sha256' is distinct from encode(sha256(p.jpeg),'hex') or e.snapshot_sha256 is distinct from encode(sha256(convert_to(e.snapshot::text,'UTF8')),'hex') or e.signature_sha256 is distinct from encode(sha256(convert_to(e.strokes,'UTF8')),'hex') or (e.side='incoming' and e.snapshot->>'received_at' is null)) then raise exception 'Snapshot integrity';end if;
 if (select count(*) from sv_private.audit_events where organization_id=current_setting('hp.a')::uuid and entity_type='handover_signatures')<>2 or exists(select 1 from sv_private.audit_events where entity_type='handover_signatures' and details ?| array['strokes','signature','secret','snapshot']) then raise exception 'Signature audit privacy';end if;
 if (select count(*) from sv_private.handover_photos where organization_id=current_setting('hp.a')::uuid)<>2 then raise exception 'Photo duplicate';end if;
 if (select count(*) from sv_private.audit_events where organization_id=current_setting('hp.a')::uuid and entity_type='handover_photos')<>2 or exists(select 1 from sv_private.audit_events where entity_type='handover_photos' and details ?| array['jpeg','jpeg_b64','signature','secret']) then raise exception 'Audit privacy';end if;
end $$;
-- The earlier assertions operate on pre-consolidation evidence. Now build the protected master.
select set_config('hp.masterpdf','JVBERi0xLjcKJYGBgYEKCjYgMCBvYmoKPDwKL0ZpbHRlciAvRmxhdGVEZWNvZGUKL0xlbmd0aCAxMTAKPj4Kc3RyZWFtCnicJco7CsJQEEbh/l/FrQVxcu88QSyUgIWNMBsQiaLEQhHXb6Ic+KrzxDZBZe51xWo/jJ/hfTuflkbh7GQepXLJC2YP6H7r33xgLc1Ce2N1lcnQVkmadLyrpKphbmxiVWVT8o5coE8c8QVZRBoDCmVuZHN0cmVhbQplbmRvYmoKCjcgMCBvYmoKPDwKL0ZpbHRlciAvRmxhdGVEZWNvZGUKL1R5cGUgL09ialN0bQovTiA1Ci9GaXJzdCAyNgovTGVuZ3RoIDM2OAo+PgpzdHJlYW0KeJzVUt9LwzAQfs9fcY/64JKmP9LKGGxrqyDi2ARF8aFrw6iMRNpU5n/vXds59iA+S7kmd/fd5Uvu80CAhCAAH1QMAYS+hBCUp2A6Zfzx60MDXxU73TJ+V1ctvCJGwBreGF/azjjw2GzGTthl4Yq93bGhCDwCHxGrxlZdqRuY5lmeC6GEEFGAFgkhU1yXaAmaRB9zMsY9mgpGw5jyhfDnmMsHi9RQQ/keG471Ga6IjQiTDtggHvyfc+msbOgh/+KTzBi/t1VaOA0X6bUUMvIk/v3AE+rlEp+j0YWz//dyPf/aml9veDZnGi8NudGkgX7KfK1b2zUljp1wucUMbW71/lO7uiyulEhi5KniBDU2CoM/P2zfddlDyc0O7mbjiMMQoNi9rupiYQ+oPoFfmIQTGUMceBPshEqcG2MdabNXpXHIibxoVOoZcaLF+Kbbut6loMf4omh1T/jEFqmY0la12QF/qs3ctPUxQB2/AX5AxyIKZW5kc3RyZWFtCmVuZG9iagoKOCAwIG9iago8PAovU2l6ZSA5Ci9Sb290IDIgMCBSCi9JbmZvIDMgMCBSCi9GaWx0ZXIgL0ZsYXRlRGVjb2RlCi9UeXBlIC9YUmVmCi9MZW5ndGggNDEKL1cgWyAxIDIgMiBdCi9JbmRleCBbIDAgOSBdCj4+CnN0cmVhbQp4nBXEwQ0AIAwDsUuKxJf9JeZhrJb4YaDbbEhKTpWWOCDezxcGYbEDrwplbmRzdHJlYW0KZW5kb2JqCgpzdGFydHhyZWYKNjY5CiUlRU9G',true);
do $$
declare a text:=current_setting('hp.a');h text:=current_setting('hp.id');sup text:='00000000-0000-4000-8000-000000000095';
begin
 perform set_config('hp.masterprepare',sv_private.patrol_evidence_mac('master-prepare|'||sup||'|'||a||'|'||h),true);
 perform set_config('hp.masterread',sv_private.patrol_evidence_mac('master-read|'||sup||'|'||a||'|'||h),true);
end $$;
-- A real closed patrol without its independent PDF must block the master.
do $$
declare a text:=current_setting('hp.a');r text:=current_setting('hp.patrolrun');g text:='00000000-0000-4000-8000-000000000093';
begin perform set_config('hp.patrolprepare',sv_private.patrol_evidence_mac('prepare|'||g||'|'||a||'|'||r||'|true'),true);end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ begin
 if exists(select 1 from public.list_handover_master_status(current_setting('hp.a')::uuid,array[current_setting('hp.id')::uuid],false) where ready) then raise exception 'Master ready without patrol document';end if;
 begin perform public.prepare_handover_master(current_setting('hp.a')::uuid,current_setting('hp.id')::uuid,current_setting('hp.masterprepare'));raise exception 'Master prepared without patrol PDF';exception when object_not_in_prerequisite_state then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
select set_config('hp.patrolmanifest',public.prepare_patrol_report(current_setting('hp.a')::uuid,current_setting('hp.patrolrun')::uuid,true,current_setting('hp.patrolprepare'))->>'manifest_sha256',true);
reset role;
do $$
declare a text:=current_setting('hp.a');r text:=current_setting('hp.patrolrun');g text:='00000000-0000-4000-8000-000000000093';sha text:=encode(sha256(decode(current_setting('hp.masterpdf'),'base64')),'hex');
begin perform set_config('hp.patrolcommit',sv_private.patrol_evidence_mac('commit|'||g||'|'||a||'|'||r||'|true|'||current_setting('hp.patrolmanifest')||'|'||sha),true);end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
select public.commit_patrol_report(current_setting('hp.a')::uuid,current_setting('hp.patrolrun')::uuid,true,current_setting('hp.patrolmanifest'),current_setting('hp.masterpdf'),current_setting('hp.patrolcommit'));
reset role;
-- Synthetic pending review injects the precise database state, inside rollback only.
insert into sv_private.attendance_operations(organization_id,user_id,shift_id,request_id,kind,captured_at,received_at,status,reason)
values(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000093',current_setting('hp.shift')::uuid,'98000000-0000-4000-8000-000000000091','out',clock_timestamp(),clock_timestamp(),'pending_review','offline');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ begin
 if exists(select 1 from public.list_handover_master_status(current_setting('hp.a')::uuid,array[current_setting('hp.id')::uuid],false) where ready) then raise exception 'Master ready with pending review';end if;
 begin perform public.prepare_handover_master(current_setting('hp.a')::uuid,current_setting('hp.id')::uuid,current_setting('hp.masterprepare'));raise exception 'Master prepared with pending review';exception when object_not_in_prerequisite_state then null;end;
end $$;
reset role;
delete from sv_private.attendance_operations where organization_id=current_setting('hp.a')::uuid and request_id='98000000-0000-4000-8000-000000000091';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$ begin
 if not exists(select 1 from public.list_handover_master_status(current_setting('hp.a')::uuid,array[current_setting('hp.id')::uuid],true) where ready and report is null) then raise exception 'Participant master status';end if;
 begin perform public.prepare_handover_master(current_setting('hp.a')::uuid,current_setting('hp.id')::uuid,current_setting('hp.masterprepare'));raise exception 'Guard master preparation';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$
declare a uuid:=current_setting('hp.a')::uuid;h uuid:=current_setting('hp.id')::uuid;j jsonb;
begin
 begin perform public.prepare_handover_master(a,h,repeat('0',64));raise exception 'Unsigned manifest';exception when insufficient_privilege then null;end;
 j:=public.prepare_handover_master(a,h,current_setting('hp.masterprepare'));
 if jsonb_array_length(j->'manifest'->'participants')<>2 or jsonb_array_length(j->'manifest'->'attendance')<>2 or jsonb_array_length(j->'manifest'->'logbook')<>1 or jsonb_array_length(j->'manifest'->'incidents')<>1 or jsonb_array_length(j->'manifest'->'patrols')<>1 or j->'manifest'->'patrols'->0->>'pdf_sha256' is distinct from encode(sha256(decode(current_setting('hp.masterpdf'),'base64')),'hex') or j->'manifest'->>'visitors_in' is distinct from '1' or j->'manifest'->>'shift_id' is distinct from current_setting('hp.shift') then raise exception 'Master manifest content';end if;
 perform set_config('hp.masterhash',j->>'manifest_sha256',true);
end $$;
reset role;
do $$
declare a text:=current_setting('hp.a');h text:=current_setting('hp.id');sup text:='00000000-0000-4000-8000-000000000095';pdfsha text:=encode(sha256(decode(current_setting('hp.masterpdf'),'base64')),'hex');
begin
 perform set_config('hp.mastercommit',sv_private.patrol_evidence_mac('master-commit|'||sup||'|'||a||'|'||h||'|'||current_setting('hp.masterhash')||'|'||pdfsha),true);
 perform set_config('hp.masterstale',sv_private.patrol_evidence_mac('master-commit|'||sup||'|'||a||'|'||h||'|'||repeat('0',64)||'|'||pdfsha),true);
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$
declare a uuid:=current_setting('hp.a')::uuid;h uuid:=current_setting('hp.id')::uuid;pdf text:=current_setting('hp.masterpdf');m text:=current_setting('hp.masterhash');sig text:=current_setting('hp.mastercommit');r jsonb;
begin
 begin perform public.commit_handover_master(a,h,repeat('0',64),pdf,current_setting('hp.masterstale'));raise exception 'Stale manifest';exception when serialization_failure then null;end;
 if public.prepare_handover_master(a,h,current_setting('hp.masterprepare'))->>'manifest_sha256' is distinct from m then raise exception 'Evidence lost on failure';end if;
 r:=public.commit_handover_master(a,h,m,pdf,sig);
 if r->>'sha256' is distinct from encode(sha256(decode(pdf,'base64')),'hex') or public.commit_handover_master(a,h,m,pdf,sig) is distinct from r then raise exception 'Master replay/digest';end if;
 if public.prepare_handover_master(a,h,current_setting('hp.masterprepare'))->'report' is distinct from r then raise exception 'Committed metadata';end if;
 if decode(public.get_handover_master_file(a,h,current_setting('hp.masterread'))->>'pdf_b64','base64') is distinct from decode(pdf,'base64') then raise exception 'Master bytes';end if;
 if public.get_handover_photo_file(a,h,'incoming',false,current_setting('hp.readsup')) is not null then raise exception 'Temporary image remained';end if;
 begin perform 1 from sv_private.handover_master_reports;raise exception 'Direct master read';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$
declare a uuid:=current_setting('hp.a')::uuid;h uuid:=current_setting('hp.id')::uuid;
begin
 if not exists(select 1 from public.list_handover_master_status(a,array[h],true) where not ready and report is not null) then raise exception 'Participant finalized status';end if;
 if not exists(select 1 from public.list_handover_photo_status(a,array[h],true) where outgoing_photo and incoming_photo) then raise exception 'Photo metadata lost';end if;
 if public.save_handover_photo(a,h,'outgoing',current_setting('hp.req1')::uuid,current_setting('hp.jpeg'),1,current_setting('hp.sig1'))->>'sha256' is distinct from encode(sha256(decode(current_setting('hp.jpeg'),'base64')),'hex') then raise exception 'Photo replay after cleanup';end if;
 if public.save_handover_signature(a,h,'outgoing',current_setting('hp.signreq1')::uuid,current_setting('hp.trace'),'handover-v1',current_setting('hp.sign1'))->>'signature_sha256' is distinct from encode(sha256(convert_to(current_setting('hp.trace'),'UTF8')),'hex') then raise exception 'Signature replay after cleanup';end if;
 begin perform public.get_handover_master_file(a,h,current_setting('hp.masterread'));raise exception 'Guard PDF leak';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000092',true);
do $$ begin
 if exists(select 1 from public.list_handover_master_status(current_setting('hp.b')::uuid,array[current_setting('hp.id')::uuid],false)) then raise exception 'Master metadata cross-tenant';end if;
 begin perform public.get_handover_master_file(current_setting('hp.a')::uuid,current_setting('hp.id')::uuid,current_setting('hp.masterread'));raise exception 'Cross tenant master';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ begin
 if (select count(*) from sv_private.handover_master_reports where organization_id=current_setting('hp.a')::uuid)<>1 then raise exception 'Duplicate master';end if;
 if exists(select 1 from sv_private.handover_photos where organization_id=current_setting('hp.a')::uuid and jpeg is not null) or exists(select 1 from sv_private.handover_signatures where organization_id=current_setting('hp.a')::uuid and strokes is not null) then raise exception 'Atomic evidence cleanup';end if;
 if (select count(*) from sv_private.audit_events where organization_id=current_setting('hp.a')::uuid and entity_type='handover_master_reports')<>1 then raise exception 'Master audit';end if;
end $$;
-- Revocation must reject even a previously valid, same-actor signed request.
delete from public.site_assignments where organization_id=current_setting('hp.a')::uuid and user_id='00000000-0000-4000-8000-000000000095' and site_id=current_setting('hp.site')::uuid;
insert into public.site_assignments(organization_id,site_id,user_id) values(current_setting('hp.a')::uuid,current_setting('hp.other_site')::uuid,'00000000-0000-4000-8000-000000000095');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$
declare a uuid:=current_setting('hp.a')::uuid;h uuid:=current_setting('hp.id')::uuid;
begin
 if exists(select 1 from public.list_handover_master_status(a,array[h],false)) then raise exception 'Revoked site status';end if;
 begin perform public.prepare_handover_master(a,h,current_setting('hp.masterprepare'));raise exception 'Revoked site prepare';exception when insufficient_privilege then null;end;
 begin perform public.commit_handover_master(a,h,current_setting('hp.masterhash'),current_setting('hp.masterpdf'),current_setting('hp.mastercommit'));raise exception 'Revoked site commit';exception when insufficient_privilege then null;end;
 begin perform public.get_handover_master_file(a,h,current_setting('hp.masterread'));raise exception 'Revoked site download';exception when insufficient_privilege then null;end;
end $$;
reset role;
update public.organization_members set status='suspended' where organization_id=current_setting('hp.a')::uuid and user_id='00000000-0000-4000-8000-000000000093';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$
declare a uuid:=current_setting('hp.a')::uuid;h uuid:=current_setting('hp.id')::uuid;
begin
 begin perform public.list_shift_handovers(a,null,true,0);raise exception 'Suspended handover';exception when insufficient_privilege then null;end;
 begin perform public.list_handover_photo_status(a,array[h],true);raise exception 'Suspended photo';exception when insufficient_privilege then null;end;
 begin perform public.list_handover_signature_status(a,array[h],true);raise exception 'Suspended signature';exception when insufficient_privilege then null;end;
 begin perform public.list_handover_master_status(a,array[h],true);raise exception 'Suspended master';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ begin
 if not exists(select 1 from sv_private.patrol_reports p where p.organization_id=current_setting('hp.a')::uuid and p.run_id=current_setting('hp.patrolrun')::uuid and p.sha256_hex=encode(sha256(decode(current_setting('hp.masterpdf'),'base64')),'hex')) then raise exception 'Independent patrol PDF lost';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=current_setting('hp.a')::uuid and entity_type in ('shift_handovers','handover_photos','handover_signatures','handover_master_reports') and (details ?| array['jpeg','jpeg_b64','strokes','pdf_b64','signature','snapshot','secret'] or details::text like '%Synthetic%')) then raise exception 'Sensitive audit payload';end if;
end $$;
rollback;
