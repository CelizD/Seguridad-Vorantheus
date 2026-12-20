\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000091','patrol-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000092','patrol-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000093','patrol-guard@example.test',now()),
('00000000-0000-4000-8000-000000000094','patrol-admin@example.test',now()),
('00000000-0000-4000-8000-000000000095','patrol-supervisor@example.test',now());
set local role service_role;
select set_config('patrol.a',public.provision_organization('90000000-0000-4000-8000-000000000091','Patrol A','00000000-0000-4000-8000-000000000091')::text,true);
select set_config('patrol.b',public.provision_organization('90000000-0000-4000-8000-000000000092','Patrol B','00000000-0000-4000-8000-000000000092')::text,true);
reset role;
select set_config('patrol.site','92000000-0000-4000-8000-000000000091',true);
select set_config('patrol.other_site','92000000-0000-4000-8000-000000000092',true);
select set_config('patrol.bsite','92000000-0000-4000-8000-000000000093',true);
select set_config('patrol.post','93000000-0000-4000-8000-000000000091',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('patrol.a')::uuid,'00000000-0000-4000-8000-000000000093','guard'),
(current_setting('patrol.a')::uuid,'00000000-0000-4000-8000-000000000094','admin'),
(current_setting('patrol.a')::uuid,'00000000-0000-4000-8000-000000000095','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000091',current_setting('patrol.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000092',current_setting('patrol.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('patrol.site')::uuid,current_setting('patrol.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A1'),
(current_setting('patrol.other_site')::uuid,current_setting('patrol.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A2'),
(current_setting('patrol.bsite')::uuid,current_setting('patrol.b')::uuid,'91000000-0000-4000-8000-000000000092','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('patrol.post')::uuid,current_setting('patrol.a')::uuid,current_setting('patrol.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000092',current_setting('patrol.a')::uuid,current_setting('patrol.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000093',current_setting('patrol.b')::uuid,current_setting('patrol.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('patrol.a')::uuid,current_setting('patrol.site')::uuid,'00000000-0000-4000-8000-000000000095'),
(current_setting('patrol.a')::uuid,current_setting('patrol.site')::uuid,'00000000-0000-4000-8000-000000000093');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
select set_config('ev.jpeg','/9j/2wBDAAYEBQYFBAYGBQYHBwYIChAKCgkJChQODwwQFxQYGBcUFhYaHSUfGhsjHBYWICwgIyYnKSopGR8tMC0oMCUoKSj/2wBDAQcHBwoIChMKChMoGhYaKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCj/wAARCABQAFADASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAAAAf/xAAUEAEAAAAAAAAAAAAAAAAAAAAA/8QAFQEBAQAAAAAAAAAAAAAAAAAAAAb/xAAUEQEAAAAAAAAAAAAAAAAAAAAA/9oADAMBAAIRAxEAPwCXAKJMgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAP//Z',true);
select set_config('ev.pdf','JVBERi0xLjcKJYGBgYEKCjYgMCBvYmoKPDwKL0ZpbHRlciAvRmxhdGVEZWNvZGUKL0xlbmd0aCAxMTAKPj4Kc3RyZWFtCnicJco7CsJQEEbh/l/FrQVxcu88QSyUgIWNMBsQiaLEQhHXb6Ic+KrzxDZBZe51xWo/jJ/hfTuflkbh7GQepXLJC2YP6H7r33xgLc1Ce2N1lcnQVkmadLyrpKphbmxiVWVT8o5coE8c8QVZRBoDCmVuZHN0cmVhbQplbmRvYmoKCjcgMCBvYmoKPDwKL0ZpbHRlciAvRmxhdGVEZWNvZGUKL1R5cGUgL09ialN0bQovTiA1Ci9GaXJzdCAyNgovTGVuZ3RoIDM2OAo+PgpzdHJlYW0KeJzVUt9LwzAQfs9fcY/64JKmP9LKGGxrqyDi2ARF8aFrw6iMRNpU5n/vXds59iA+S7kmd/fd5Uvu80CAhCAAH1QMAYS+hBCUp2A6Zfzx60MDXxU73TJ+V1ctvCJGwBreGF/azjjw2GzGTthl4Yq93bGhCDwCHxGrxlZdqRuY5lmeC6GEEFGAFgkhU1yXaAmaRB9zMsY9mgpGw5jyhfDnmMsHi9RQQ/keG471Ga6IjQiTDtggHvyfc+msbOgh/+KTzBi/t1VaOA0X6bUUMvIk/v3AE+rlEp+j0YWz//dyPf/aml9veDZnGi8NudGkgX7KfK1b2zUljp1wucUMbW71/lO7uiyulEhi5KniBDU2CoM/P2zfddlDyc0O7mbjiMMQoNi9rupiYQ+oPoFfmIQTGUMceBPshEqcG2MdabNXpXHIibxoVOoZcaLF+Kbbut6loMf4omh1T/jEFqmY0la12QF/qs3ctPUxQB2/AX5AxyIKZW5kc3RyZWFtCmVuZG9iagoKOCAwIG9iago8PAovU2l6ZSA5Ci9Sb290IDIgMCBSCi9JbmZvIDMgMCBSCi9GaWx0ZXIgL0ZsYXRlRGVjb2RlCi9UeXBlIC9YUmVmCi9MZW5ndGggNDEKL1cgWyAxIDIgMiBdCi9JbmRleCBbIDAgOSBdCj4+CnN0cmVhbQp4nBXEwQ0AIAwDsUuKxJf9JeZhrJb4YaDbbEhKTpWWOCDezxcGYbEDrwplbmRzdHJlYW0KZW5kb2JqCgpzdGFydHhyZWYKNjY5CiUlRU9G',true);
do $$
declare a uuid:=current_setting('patrol.a')::uuid;si uuid:=current_setting('patrol.site')::uuid;po uuid:=current_setting('patrol.post')::uuid;g uuid:='00000000-0000-4000-8000-000000000093';
 p1 uuid;p2 uuid;r uuid;v uuid;s uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');q uuid;
begin
 perform public.upsert_personnel_profile(a,g,'PAT-93','Guard Fictitious');perform public.set_personnel_post(a,g,po,true);
 s:=public.schedule_work_shift(a,g,po,t-interval '30 minutes',t+interval '2 hours','UTC',5);perform set_config('ev.shift',s::text,true);
 p1:=public.save_patrol_point(a,si,null,null,'P-1','Gate','',32.5,-117,50);
 p2:=public.save_patrol_point(a,si,null,null,'P-2','Warehouse','',null,null,null);
 select code into q from public.patrol_print_codes(a,si,array[p1]);perform set_config('ev.q1',q::text,true);
 select code into q from public.patrol_print_codes(a,si,array[p2]);perform set_config('ev.q2',q::text,true);
 r:=public.save_patrol_route(a,si,po,null,null,'Hourly',60,array[p1,p2]);select revision_id into v from public.list_patrol_routes(a,si) where route_id=r;
 perform public.set_patrol_route_enabled(a,si,r,v,true);perform set_config('ev.route',r::text,true);perform set_config('ev.rev',v::text,true);
 begin perform public.configure_patrol_evidence_key(repeat('11',32));raise exception 'Owner configured key';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
select set_config('ev.run','96000000-0000-4000-8000-000000000001',true);
do $$
declare a uuid:=current_setting('patrol.a')::uuid;s uuid:=current_setting('ev.shift')::uuid;r uuid:=current_setting('ev.route')::uuid;v uuid:=current_setting('ev.rev')::uuid;run uuid:=current_setting('ev.run')::uuid;
begin
 perform public.submit_attendance_operation(a,s,'in','96000000-0000-4000-8000-000000000101',clock_timestamp(),true);
 begin perform public.start_patrol_run(a,s,r,v,run);raise exception 'Start with missing key';exception when object_not_in_prerequisite_state then null;end;
end $$;
reset role;
set local role service_role;
select public.configure_patrol_evidence_key(repeat('11',32));
reset role;
do $$
declare a text:=current_setting('patrol.a');run text:=current_setting('ev.run');actor text:='00000000-0000-4000-8000-000000000093';sha text:=encode(sha256(decode(current_setting('ev.jpeg'),'base64')),'hex');
begin
 if sv_private.patrol_evidence_mac('test-message') is distinct from 'c99f5b947c9313709dc21573dd7bc6d19732b6922d4b28b789797a022767de2d' then raise exception 'HMAC interoperability';end if;
 perform set_config('ev.photo1',sv_private.patrol_evidence_mac('photo|'||actor||'|'||a||'|'||run||'|1|96000000-0000-4000-8000-000000000021|1|'||sha),true);
 perform set_config('ev.photo2',sv_private.patrol_evidence_mac('photo|'||actor||'|'||a||'|'||run||'|2|96000000-0000-4000-8000-000000000022|0|'||sha),true);
 perform set_config('ev.prepare',sv_private.patrol_evidence_mac('prepare|'||actor||'|'||a||'|'||run||'|true'),true);
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$
declare a uuid:=current_setting('patrol.a')::uuid;s uuid:=current_setting('ev.shift')::uuid;r uuid:=current_setting('ev.route')::uuid;v uuid:=current_setting('ev.rev')::uuid;run uuid:=current_setting('ev.run')::uuid;
 req1 uuid:='96000000-0000-4000-8000-000000000021';req2 uuid:='96000000-0000-4000-8000-000000000022';img text:=current_setting('ev.jpeg');j jsonb;
begin
 perform public.start_patrol_run(a,s,r,v,run);
 if (public.get_patrol_evidence_state(a,run,true)->>'required')::boolean is distinct from true then raise exception 'New run not requiring photos';end if;
 begin perform public.save_patrol_evidence(a,run,1,req1,img,1,current_setting('ev.photo1'));raise exception 'Photo before scan';exception when object_not_in_prerequisite_state then null;end;
 perform set_config('sync.captured',clock_timestamp()::text,true);
 begin perform public.sync_patrol_visit(a,run,1,current_setting('ev.q1')::uuid,'96000000-0000-4000-8000-000000000011',32.5,-117,7,clock_timestamp()+interval '10 minutes',true);raise exception 'Future capture accepted';exception when invalid_parameter_value then null;end;
 perform public.sync_patrol_visit(a,run,1,current_setting('ev.q1')::uuid,'96000000-0000-4000-8000-000000000011',32.5,-117,7,current_setting('sync.captured')::timestamptz,true);
 if (public.get_patrol_run(a,run,true)->'steps'->0->>'location_status') is distinct from 'uncertain' or (public.get_patrol_run(a,run,true)->'steps'->0->>'capture_source') is distinct from 'deferred' then raise exception 'Deferred GPS incorrectly verified';end if;
 begin perform public.sync_patrol_visit(a,run,1,current_setting('ev.q1')::uuid,'96000000-0000-4000-8000-000000000011',32.5,-117,8,current_setting('sync.captured')::timestamptz,true);raise exception 'Mutated replay accepted';exception when invalid_parameter_value then null;end;
 if (select location_status from public.sync_patrol_visit(a,run,1,current_setting('ev.q1')::uuid,'96000000-0000-4000-8000-000000000011',32.5,-117,7,current_setting('sync.captured')::timestamptz,true)) is distinct from 'uncertain' then raise exception 'Deferred replay changed';end if;
 begin perform public.visit_patrol_point(a,run,2,current_setting('ev.q2')::uuid,'96000000-0000-4000-8000-000000000012',null,null,null);raise exception 'Next scan without photo';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.save_patrol_evidence(a,run,1,req1,img,1,repeat('0',64));raise exception 'Unsigned upload accepted';exception when insufficient_privilege then null;end;
 j:=public.save_patrol_evidence(a,run,1,req1,img,1,current_setting('ev.photo1'));
 if j->>'request_id' is distinct from req1::text or public.save_patrol_evidence(a,run,1,req1,img,1,current_setting('ev.photo1')) is distinct from j then raise exception 'Evidence idempotency';end if;
 if public.get_patrol_evidence_state(a,run,true)->'positions' is distinct from '[1]'::jsonb then raise exception 'Photo state';end if;
 perform public.sync_patrol_visit(a,run,2,current_setting('ev.q2')::uuid,'96000000-0000-4000-8000-000000000012',null,null,null,clock_timestamp(),false);
 if (public.get_patrol_run(a,run,true)->'steps'->1->>'capture_source') is distinct from 'live' then raise exception 'Live capture not labelled';end if;
 begin perform public.finish_patrol_run(a,run,'96000000-0000-4000-8000-000000000031',true);raise exception 'Completed without photo';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.prepare_patrol_report(a,run,true,current_setting('ev.prepare'));raise exception 'Report of active run';exception when object_not_in_prerequisite_state then null;end;
 perform public.save_patrol_evidence(a,run,2,req2,img,0,current_setting('ev.photo2'));
 if public.finish_patrol_run(a,run,'96000000-0000-4000-8000-000000000031',true) is distinct from 'completed' then raise exception 'Finish with photos';end if;
 begin perform public.prepare_patrol_report(a,run,true,repeat('0',64));raise exception 'Unsigned raw image read';exception when insufficient_privilege then null;end;
 begin perform 1 from sv_private.patrol_evidence;raise exception 'Raw table access';exception when insufficient_privilege then null;end;
 begin perform 1 from sv_private.patrol_evidence_key;raise exception 'Key access';exception when insufficient_privilege then null;end;
 j:=public.prepare_patrol_report(a,run,true,current_setting('ev.prepare'));
 if j->'manifest'->'points'->0->>'capture_source' is distinct from 'deferred' or j->'manifest'->'points'->0->>'captured_at' is null or j->'manifest'->'points'->0->>'latitude' is distinct from '32.50000' or j->'manifest'->'points'->0->>'jpeg_b64' is null or j->'manifest'->'points'->1->>'jpeg_b64' is null or j::text like '%'||current_setting('ev.q1')||'%' then raise exception 'Report manifest';end if;
 perform set_config('ev.manifest',j->>'manifest_sha256',true);
end $$;
reset role;
do $$
declare a text:=current_setting('patrol.a');run text:=current_setting('ev.run');actor text:='00000000-0000-4000-8000-000000000093';sha text:=encode(sha256(decode(current_setting('ev.pdf'),'base64')),'hex');
begin
 perform set_config('ev.commit',sv_private.patrol_evidence_mac('commit|'||actor||'|'||a||'|'||run||'|true|'||current_setting('ev.manifest')||'|'||sha),true);
 perform set_config('ev.stale',sv_private.patrol_evidence_mac('commit|'||actor||'|'||a||'|'||run||'|true|'||repeat('0',64)||'|'||sha),true);
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$
declare a uuid:=current_setting('patrol.a')::uuid;run uuid:=current_setting('ev.run')::uuid;pdf text:=current_setting('ev.pdf');j jsonb;
begin
 begin perform public.commit_patrol_report(a,run,true,current_setting('ev.manifest'),pdf,repeat('0',64));raise exception 'Unsigned PDF accepted';exception when insufficient_privilege then null;end;
 begin perform public.commit_patrol_report(a,run,true,repeat('0',64),pdf,current_setting('ev.stale'));raise exception 'Stale manifest accepted';exception when serialization_failure then null;end;
 if public.get_patrol_evidence_state(a,run,true)->'positions' is distinct from '[1,2]'::jsonb or public.get_patrol_report_file(a,run,true) is not null then raise exception 'Failed commit deleted photographs';end if;
 j:=public.commit_patrol_report(a,run,true,current_setting('ev.manifest'),pdf,current_setting('ev.commit'));
 if j->>'image_count' is distinct from '2' or j->>'sha256' is distinct from encode(sha256(decode(pdf,'base64')),'hex') then raise exception 'PDF receipt';end if;
 if public.get_patrol_evidence_state(a,run,true)->'positions' is distinct from '[]'::jsonb or public.get_patrol_evidence_state(a,run,true)->'report' is distinct from j then raise exception 'Photo cleanup';end if;
 if public.save_patrol_evidence(a,run,1,'96000000-0000-4000-8000-000000000021',current_setting('ev.jpeg'),1,current_setting('ev.photo1'))->>'request_id' is distinct from '96000000-0000-4000-8000-000000000021' then raise exception 'Photo receipt lost after PDF';end if;
 if (select location_status from public.sync_patrol_visit(a,run,1,current_setting('ev.q1')::uuid,'96000000-0000-4000-8000-000000000011',32.5,-117,7,current_setting('sync.captured')::timestamptz,true)) is distinct from 'uncertain' then raise exception 'Visit replay after close failed';end if;
 begin perform public.sync_patrol_visit(a,run,2,current_setting('ev.q2')::uuid,'96000000-0000-4000-8000-000000000013',null,null,null,clock_timestamp(),true);raise exception 'New visit after close';exception when object_not_in_prerequisite_state then null;end;
 begin perform 1 from sv_private.patrol_evidence_receipts;raise exception 'Receipt table access';exception when insufficient_privilege then null;end;
 if public.commit_patrol_report(a,run,true,current_setting('ev.manifest'),pdf,current_setting('ev.commit')) is distinct from j or public.prepare_patrol_report(a,run,true,current_setting('ev.prepare')) is distinct from jsonb_build_object('report',j) then raise exception 'Report retry changed';end if;
 if decode(public.get_patrol_report_file(a,run,true)->>'pdf_b64','base64') is distinct from decode(pdf,'base64') then raise exception 'PDF download changed';end if;
 begin perform public.get_patrol_report_file(a,run,false);raise exception 'Guard team access';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$
begin
 if public.get_patrol_report_file(current_setting('patrol.a')::uuid,current_setting('ev.run')::uuid,false) is null then raise exception 'Supervisor scoped report';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000092',true);
do $$
begin
 if public.get_patrol_report_file(current_setting('patrol.b')::uuid,current_setting('ev.run')::uuid,false) is not null then raise exception 'Cross tenant PDF';end if;
 begin perform public.sync_patrol_visit(current_setting('patrol.b')::uuid,current_setting('ev.run')::uuid,1,current_setting('ev.q1')::uuid,'96000000-0000-4000-8000-000000000013',null,null,null,clock_timestamp(),true);raise exception 'Cross tenant delayed scan';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$
begin
 if (select count(*) from sv_private.patrol_evidence_receipts where organization_id=current_setting('patrol.a')::uuid)<>2 then raise exception 'Expected two metadata receipts';end if;
 if exists(select 1 from sv_private.patrol_evidence where organization_id=current_setting('patrol.a')::uuid) or (select count(*) from sv_private.patrol_reports where organization_id=current_setting('patrol.a')::uuid)<>1 then raise exception 'Atomic cleanup';end if;
 if exists(select 1 from sv_private.audit_events where entity_type in ('patrol_reports','patrol_evidence') and details ?| array['document','jpeg','pdf_b64','jpeg_b64','secret','signature','latitude','longitude']) then raise exception 'Audit data leak';end if;
end $$;
rollback;
