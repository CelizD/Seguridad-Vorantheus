\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000091','hp-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000092','hp-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000093','hp-guard@example.test',now()),
('00000000-0000-4000-8000-000000000094','hp-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000095','hp-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000000096','hp-monitor@example.test',now()),
('00000000-0000-4000-8000-000000000097','hp-client@example.test',now());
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
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000094','admin'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000095','supervisor'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000096','monitor');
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
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000094'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000096');
insert into auth.users(id,email,email_confirmed_at) values('00000000-0000-4000-8000-000000000098','hp-supervisor2@example.test',now());
insert into public.organization_members(organization_id,user_id,role) values(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000098','supervisor');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000098'),
(current_setting('hp.a')::uuid,current_setting('hp.other_site')::uuid,'00000000-0000-4000-8000-000000000095');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
select set_config('ev.jpeg','/9j/2wBDAAYEBQYFBAYGBQYHBwYIChAKCgkJChQODwwQFxQYGBcUFhYaHSUfGhsjHBYWICwgIyYnKSopGR8tMC0oMCUoKSj/2wBDAQcHBwoIChMKChMoGhYaKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCj/wAARCABQAFADASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAAAAf/xAAUEAEAAAAAAAAAAAAAAAAAAAAA/8QAFQEBAQAAAAAAAAAAAAAAAAAAAAb/xAAUEQEAAAAAAAAAAAAAAAAAAAAA/9oADAMBAAIRAxEAPwCXAKJMgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAP//Z',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;r uuid;f uuid;
begin
 update public.organization_modules set enabled=true where organization_id=a and module_key='supervision';
 perform public.grant_client_portal(a,'91000000-0000-4000-8000-000000000091','hp-client@example.test');
 r:=public.submit_supervision(a,si,gen_random_uuid(),'ok','issue','not_checked','issue','ok');
 f:=public.create_supervision_finding(a,si,r,'uniform','high','Uniforme ficticio');
 perform set_config('ev.finding',f::text,true);
 perform set_config('ev.other',public.create_supervision_finding(a,si,r,'equipment','medium','Equipo ficticio')::text,true);
end $$;
reset role;
set local role service_role;
select public.configure_patrol_evidence_key(repeat('11',32));
reset role;
-- Test-only signatures generated as DB administrator for fixed fixtures, never exposed by application APIs.
do $$ declare a text:=current_setting('hp.a');si text:=current_setting('hp.site');f text:=current_setting('ev.finding');sha text:=encode(sha256(decode(current_setting('ev.jpeg'),'base64')),'hex');
 actor text;req text;rev integer;i integer;
begin
 for i in 1..8 loop
  req:=gen_random_uuid()::text;
  actor:='00000000-0000-4000-8000-000000000'||case when i=6 then '095' when i=7 then '098' else '091' end;
  rev:=case when i in (6,7) then 1 when i=8 then 3 else 0 end;
  perform set_config('ev.req'||i,req,true);
  perform set_config('ev.sig'||i,sv_private.patrol_evidence_mac('supervision-photo|'||actor||'|'||a||'|'||si||'|'||f||'|'||rev||'|'||req||'|1|'||sha),true);
 end loop;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;f uuid:=current_setting('ev.finding')::uuid;
 img text:=current_setting('ev.jpeg');req uuid:=current_setting('ev.req1')::uuid;sig text:=current_setting('ev.sig1');j jsonb;i integer;
begin
 if (public.get_supervision_finding_detail(a,si,f)->>'can_upload')::boolean is distinct from true then raise exception 'Open evidence unavailable';end if;
 begin perform public.save_supervision_finding_photo(a,si,f,0,req,img,1,repeat('0',64));raise exception 'Unsigned upload';exception when insufficient_privilege then null;end;
 begin perform public.save_supervision_finding_photo(a,si,f,0,req,img,2,sig);raise exception 'Changed redactions';exception when insufficient_privilege then null;end;
 begin perform public.save_supervision_finding_photo(a,si,f,0,req,repeat('a',86001),1,sig);raise exception 'Oversized evidence';exception when invalid_parameter_value then null;end;
 begin perform public.save_supervision_finding_photo(a,si,f,0,req,encode(decode(repeat('00',100),'hex'),'base64'),1,sig);raise exception 'Non-JPEG';exception when invalid_parameter_value then null;end;
 j:=public.save_supervision_finding_photo(a,si,f,0,req,img,1,sig);
 if j->>'sha256' is distinct from encode(sha256(decode(img,'base64')),'hex') or j->>'revision' is distinct from '0' or public.save_supervision_finding_photo(a,si,f,0,req,img,1,sig) is distinct from j then raise exception 'Receipt mismatch';end if;
 perform set_config('ev.photo',j->>'photo_id',true);
 for i in 2..3 loop
  perform public.save_supervision_finding_photo(a,si,f,0,current_setting('ev.req'||i)::uuid,img,1,current_setting('ev.sig'||i));
 end loop;
 begin perform public.save_supervision_finding_photo(a,si,f,0,current_setting('ev.req4')::uuid,img,1,current_setting('ev.sig4'));raise exception 'Revision quota exceeded';exception when object_not_in_prerequisite_state then null;end;
 if (public.get_supervision_finding_detail(a,si,f)->>'can_upload')::boolean is distinct from false then raise exception 'Quota not exposed';end if;
 if (select count(*) from public.list_supervision_finding_photos(a,si,f))<>3 then raise exception 'Photo count';end if;
 if exists(select 1 from public.list_supervision_finding_photos(a,si,current_setting('ev.other')::uuid)) then raise exception 'Other finding metadata';end if;
 if exists(select 1 from public.list_supervision_finding_history(a,si,f,0)) then raise exception 'Photos changed corrective revision';end if;
 perform public.transition_supervision_finding(a,si,f,gen_random_uuid(),'assign','Corregir uniforme','00000000-0000-4000-8000-000000000095',(clock_timestamp() at time zone 'UTC')+interval '1 day','UTC',0);
 begin perform public.save_supervision_finding_photo(a,si,f,0,current_setting('ev.req5')::uuid,img,1,current_setting('ev.sig5'));raise exception 'Stale upload';exception when object_not_in_prerequisite_state then null;end;
 if public.save_supervision_finding_photo(a,si,f,0,req,img,1,sig) is distinct from j then raise exception 'Exact replay after transition';end if;
 if not exists(select 1 from public.list_supervision_finding_history(a,si,f,0) where revision=1 and action='assign' and note='Corregir uniforme') then raise exception 'History missing';end if;
 if exists(select 1 from public.list_supervision_finding_history(a,si,f,1)) then raise exception 'History cursor duplicates';end if;
 begin perform public.list_supervision_finding_history(a,si,f,2);raise exception 'Invalid cursor';exception when invalid_parameter_value then null;end;
end $$;
reset role;
do $$ declare a text:=current_setting('hp.a');si text:=current_setting('hp.site');f text:=current_setting('ev.finding');p text:=current_setting('ev.photo');actor text;
begin
 foreach actor in array array['091','095','098'] loop
  perform set_config('ev.read'||actor,sv_private.patrol_evidence_mac('supervision-read|00000000-0000-4000-8000-000000000'||actor||'|'||a||'|'||si||'|'||f||'|'||p),true);
 end loop;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;f uuid:=current_setting('ev.finding')::uuid;p uuid:=current_setting('ev.photo')::uuid;
 img text:=current_setting('ev.jpeg');req uuid:=current_setting('ev.req6')::uuid;sig text:=current_setting('ev.sig6');j jsonb;
begin
 if decode(public.get_supervision_finding_photo(a,si,f,p,current_setting('ev.read095'))->>'jpeg_b64','base64') is distinct from decode(img,'base64') then raise exception 'Authorized download mismatch';end if;
 begin perform public.get_supervision_finding_photo(a,si,f,p,repeat('0',64));raise exception 'Unsigned read';exception when insufficient_privilege then null;end;
 begin perform public.get_supervision_finding_photo(a,si,f,p,current_setting('ev.read091'));raise exception 'Signature actor substitution';exception when insufficient_privilege then null;end;
 begin perform 1 from sv_private.supervision_finding_photos;raise exception 'Direct table read';exception when insufficient_privilege then null;end;
 j:=public.save_supervision_finding_photo(a,si,f,1,req,img,1,sig);
 perform public.transition_supervision_finding(a,si,f,gen_random_uuid(),'submit','Corrección ficticia',null,null,null,1);
 if (public.get_supervision_finding_detail(a,si,f)->>'can_upload')::boolean is distinct from false then raise exception 'Supervisor can upload while pending review';end if;
 if public.save_supervision_finding_photo(a,si,f,1,req,img,1,sig) is distinct from j then raise exception 'Correction photo replay';end if;
 if not exists(select 1 from public.list_supervision_finding_photos(a,si,f) where revision=1 and state='assigned' and actor_id=auth.uid()) then raise exception 'Evidence missing revision attribution';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000098',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;f uuid:=current_setting('ev.finding')::uuid;p uuid:=current_setting('ev.photo')::uuid;
begin
 begin perform public.get_supervision_finding_detail(a,si,f);raise exception 'Unrelated detail';exception when insufficient_privilege then null;end;
 begin perform public.list_supervision_finding_history(a,si,f,0);raise exception 'Unrelated history';exception when insufficient_privilege then null;end;
 begin perform public.list_supervision_finding_photos(a,si,f);raise exception 'Unrelated metadata';exception when insufficient_privilege then null;end;
 begin perform public.get_supervision_finding_photo(a,si,f,p,current_setting('ev.read098'));raise exception 'Unrelated signed download';exception when insufficient_privilege then null;end;
 begin perform public.save_supervision_finding_photo(a,si,f,1,current_setting('ev.req7')::uuid,current_setting('ev.jpeg'),1,current_setting('ev.sig7'));raise exception 'Unrelated signed upload';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;f uuid:=current_setting('ev.finding')::uuid;p uuid:=current_setting('ev.photo')::uuid;actor text;allowed boolean;
begin
 perform public.transition_supervision_finding(a,si,f,gen_random_uuid(),'verify','Revisión ficticia',null,null,null,2);
 begin perform public.save_supervision_finding_photo(a,si,f,3,current_setting('ev.req8')::uuid,current_setting('ev.jpeg'),1,current_setting('ev.sig8'));raise exception 'Closed photo upload';exception when object_not_in_prerequisite_state then null;end;
 if not exists(select 1 from public.list_supervision_finding_history(a,si,f,2) where revision=3 and action='verify') then raise exception 'Verification history missing';end if;
 foreach actor in array array['091','092','093','094','095','096','097','098'] loop
  perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000'||actor,true);allowed:=actor in ('091','094','095');
  begin perform public.get_supervision_finding_detail(a,si,f);if not allowed then raise exception 'Unauthorized detail %',actor;end if;exception when insufficient_privilege then if allowed then raise;end if;end;
  begin perform public.list_supervision_finding_history(a,si,f,0);if not allowed then raise exception 'Unauthorized history %',actor;end if;exception when insufficient_privilege then if allowed then raise;end if;end;
  begin perform public.list_supervision_finding_photos(a,si,f);if not allowed then raise exception 'Unauthorized metadata %',actor;end if;exception when insufficient_privilege then if allowed then raise;end if;end;
  begin perform public.get_supervision_finding_detail(a,current_setting('hp.bsite')::uuid,f);raise exception 'Cross-company detail';exception when insufficient_privilege then null;end;
 end loop;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
 perform public.transition_supervision_finding(a,si,f,gen_random_uuid(),'reopen','Revisión adicional',null,null,null,3);
 perform public.transition_supervision_finding(a,si,f,gen_random_uuid(),'assign','Revisar otra vez','00000000-0000-4000-8000-000000000098',(clock_timestamp() at time zone 'UTC')+interval '1 day','UTC',4);
 if (select count(*) from public.list_supervision_finding_history(a,si,f,0))<>5 then raise exception 'History lost';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;f uuid:=current_setting('ev.finding')::uuid;p uuid:=current_setting('ev.photo')::uuid;
begin
 begin perform public.list_supervision_finding_history(a,si,f,0);raise exception 'Former assignee history';exception when insufficient_privilege then null;end;
 begin perform public.get_supervision_finding_photo(a,si,f,p,current_setting('ev.read095'));raise exception 'Former assignee signed download';exception when insufficient_privilege then null;end;
end $$;
reset role;
delete from public.site_assignments where organization_id=current_setting('hp.a')::uuid and site_id=current_setting('hp.site')::uuid and user_id='00000000-0000-4000-8000-000000000098';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000098',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;f uuid:=current_setting('ev.finding')::uuid;p uuid:=current_setting('ev.photo')::uuid;
begin
 begin perform public.list_supervision_finding_photos(a,si,f);raise exception 'Revoked metadata';exception when insufficient_privilege then null;end;
 begin perform public.get_supervision_finding_photo(a,si,f,p,current_setting('ev.read098'));raise exception 'Revoked download';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
update public.organization_modules set enabled=false where organization_id=current_setting('hp.a')::uuid and module_key='supervision';
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;f uuid:=current_setting('ev.finding')::uuid;p uuid:=current_setting('ev.photo')::uuid;
begin
 begin perform public.get_supervision_finding_detail(a,si,f);raise exception 'Disabled detail';exception when insufficient_privilege then null;end;
 begin perform public.list_supervision_finding_history(a,si,f,0);raise exception 'Disabled history';exception when insufficient_privilege then null;end;
 begin perform public.get_supervision_finding_photo(a,si,f,p,current_setting('ev.read091'));raise exception 'Disabled download';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('hp.a')::uuid;
begin
 if (select count(*) from sv_private.supervision_finding_photos where organization_id=a)<>4 then raise exception 'Unexpected photo count';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='supervision_finding_photo')<>4 then raise exception 'Photo audit count';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='supervision_finding_photo' and (details - 'site_id' - 'finding_id' - 'revision' - 'size_bytes' - 'redactions')<>'{}'::jsonb) then raise exception 'Unexpected audit details';end if;
 if has_table_privilege('authenticated','sv_private.supervision_finding_photos','SELECT,INSERT,UPDATE,DELETE') or has_function_privilege('anon','public.get_supervision_finding_photo(uuid,uuid,uuid,uuid,text)','EXECUTE') or has_function_privilege('service_role','public.save_supervision_finding_photo(uuid,uuid,uuid,integer,uuid,text,integer,text)','EXECUTE') then raise exception 'Unexpected privileged access';end if;
end $$;
rollback;
select 'F09.04 supervision evidence checks passed' as result;
