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
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;other uuid:=current_setting('hp.other_site')::uuid;r uuid;f uuid;e uuid;req uuid:=gen_random_uuid();sup uuid:='00000000-0000-4000-8000-000000000095';due timestamp:=(clock_timestamp() at time zone 'UTC')+interval '1 day';
begin
 begin perform public.list_supervision_findings(a,si,null);raise exception 'Disabled finding list';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='supervision';
 perform public.grant_client_portal(a,'91000000-0000-4000-8000-000000000091','hp-client@example.test');
 r:=public.submit_supervision(a,si,gen_random_uuid(),'ok','issue','not_checked','ok','ok');
 if (select issue_items from public.get_supervision_finding_source(a,si,r)) is distinct from array['uniform'] then raise exception 'Wrong issue source';end if;
 begin perform public.create_supervision_finding(a,si,r,'presence','low','No issue');raise exception 'Finding from conforming item';exception when invalid_parameter_value then null;end;
 begin perform public.create_supervision_finding(a,si,r,'logbook','low','Not reviewed');raise exception 'Finding from unchecked item';exception when invalid_parameter_value then null;end;
 begin perform public.create_supervision_finding(a,si,r,'uniform','unknown','Test');raise exception 'Invalid priority';exception when invalid_parameter_value then null;end;
 begin perform public.create_supervision_finding(a,si,r,'uniform','low',repeat('x',501));raise exception 'Oversize description';exception when invalid_parameter_value then null;end;
 begin perform public.create_supervision_finding(a,other,r,'uniform','low','Test');raise exception 'Cross-site source';exception when insufficient_privilege then null;end;
 f:=public.create_supervision_finding(a,si,r,'uniform','high','Uniforme ficticio incompleto');
 if public.create_supervision_finding(a,si,r,'uniform','high','Uniforme ficticio incompleto') is distinct from f then raise exception 'Finding retry';end if;
 begin perform public.create_supervision_finding(a,si,r,'uniform','low','Changed description');raise exception 'Changed duplicate';exception when unique_violation then null;end;
 begin perform public.transition_supervision_finding(a,si,f,gen_random_uuid(),'verify','Premature',null,null,null,0);raise exception 'Premature verification';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.transition_supervision_finding(a,si,f,gen_random_uuid(),'assign','Test','00000000-0000-4000-8000-000000000093',due,'UTC',0);raise exception 'Guard assigned';exception when invalid_parameter_value then null;end;
 begin perform public.transition_supervision_finding(a,si,f,gen_random_uuid(),'assign','Test',sup,due-interval '2 days','UTC',0);raise exception 'Past deadline';exception when invalid_parameter_value then null;end;
 e:=public.transition_supervision_finding(a,si,f,req,'assign','Reponer uniforme ficticio',sup,due,'UTC',0);
 if public.transition_supervision_finding(a,si,f,req,'assign','Reponer uniforme ficticio',sup,due,'UTC',0) is distinct from e then raise exception 'Assignment replay';end if;
 begin perform public.transition_supervision_finding(a,si,f,req,'assign','Changed',sup,due,'UTC',0);raise exception 'Changed transition';exception when invalid_parameter_value then null;end;
 begin perform public.transition_supervision_finding(a,si,f,gen_random_uuid(),'submit','Impersonated supervisor',null,null,null,1);raise exception 'Manager submit';exception when insufficient_privilege then null;end;
 if not exists(select 1 from public.list_supervision_findings(a,si,null) x where x.finding_id=f and x.state='assigned' and x.responsible_id=sup and not x.overdue) then raise exception 'Assignment missing';end if;
 perform set_config('hp.report',r::text,true);perform set_config('hp.finding',f::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;f uuid:=current_setting('hp.finding')::uuid;r uuid;g uuid;req uuid:=gen_random_uuid();e uuid;
begin
 if (select count(*) from public.list_supervision_findings(a,si,null))<>1 then raise exception 'Assigned finding missing';end if;
 begin perform public.get_supervision_finding_source(a,si,current_setting('hp.report')::uuid);raise exception 'Another actor source exposed';exception when insufficient_privilege then null;end;
 begin perform public.create_supervision_finding(a,si,current_setting('hp.report')::uuid,'uniform','high','No');raise exception 'Another actor source write';exception when insufficient_privilege then null;end;
 r:=public.submit_supervision(a,si,gen_random_uuid(),'ok','ok','ok','issue','ok');
 g:=public.create_supervision_finding(a,si,r,'equipment','medium','Equipo ficticio requiere revisión');
 perform set_config('hp.own',g::text,true);
 if (select count(*) from public.list_supervision_findings(a,si,null))<>2 then raise exception 'Own finding missing';end if;
 begin perform public.transition_supervision_finding(a,si,g,gen_random_uuid(),'submit','Not assigned',null,null,null,0);raise exception 'Unassigned submit';exception when insufficient_privilege then null;end;
 begin perform public.transition_supervision_finding(a,si,f,gen_random_uuid(),'verify','Self verification',null,null,null,1);raise exception 'Supervisor verified';exception when insufficient_privilege then null;end;
 e:=public.transition_supervision_finding(a,si,f,req,'submit','Uniforme repuesto',null,null,null,1);
 if public.transition_supervision_finding(a,si,f,req,'submit','Uniforme repuesto',null,null,null,1) is distinct from e then raise exception 'Submission replay';end if;
 begin perform public.transition_supervision_finding(a,si,f,gen_random_uuid(),'submit','Duplicate',null,null,null,2);raise exception 'Duplicate submission';exception when object_not_in_prerequisite_state then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000098',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;f uuid:=current_setting('hp.finding')::uuid;
begin
 if exists(select 1 from public.list_supervision_findings(a,si,null)) then raise exception 'Other supervisor findings leak';end if;
 begin perform public.list_supervision_findings(a,si,f);raise exception 'Other finding cursor';exception when invalid_parameter_value then null;end;
 begin perform public.transition_supervision_finding(a,si,f,gen_random_uuid(),'submit','Other actor',null,null,null,2);raise exception 'Other supervisor submit';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000094',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;f uuid:=current_setting('hp.finding')::uuid;due timestamp:=(clock_timestamp() at time zone 'UTC')+interval '2 days';
begin
 if not exists(select 1 from public.list_supervision_findings(a,si,null) x where x.finding_id=f and x.state='submitted') then raise exception 'Not pending verification';end if;
 perform public.transition_supervision_finding(a,si,f,gen_random_uuid(),'verify','Revisión aprobada',null,null,null,2);
 if not exists(select 1 from public.list_supervision_findings(a,si,null) x where x.finding_id=f and x.state='closed') then raise exception 'Closure not visible';end if;
 perform public.transition_supervision_finding(a,si,f,gen_random_uuid(),'reopen','Reincidencia ficticia',null,null,null,3);
 perform public.transition_supervision_finding(a,si,f,gen_random_uuid(),'assign','Revisar reemplazo','00000000-0000-4000-8000-000000000098',due,'UTC',4);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;f uuid:=current_setting('hp.finding')::uuid;
begin
 if exists(select 1 from public.list_supervision_findings(a,si,null) x where x.finding_id=f) then raise exception 'Reassigned finding leaked';end if;
 begin perform public.transition_supervision_finding(a,si,f,gen_random_uuid(),'submit','Former assignee',null,null,null,5);raise exception 'Former assignee submit';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000098',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;f uuid:=current_setting('hp.finding')::uuid;
begin
 if not exists(select 1 from public.list_supervision_findings(a,si,null) x where x.finding_id=f and x.state='assigned') then raise exception 'Reassigned finding missing';end if;
 perform public.transition_supervision_finding(a,si,f,gen_random_uuid(),'submit','Reemplazo revisado',null,null,null,5);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;f uuid:=current_setting('hp.finding')::uuid;actor text;allowed boolean;
begin
 begin perform public.transition_supervision_finding(a,si,f,gen_random_uuid(),'verify','Stale verification',null,null,null,2);raise exception 'Stale verification accepted';exception when object_not_in_prerequisite_state then null;end;
 perform public.transition_supervision_finding(a,si,f,gen_random_uuid(),'verify','Segunda revisión aprobada',null,null,null,6);
 foreach actor in array array['091','092','093','094','095','096','097','098'] loop
  perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000'||actor,true);allowed:=actor in ('091','094','095','098');
  begin perform public.list_supervision_findings(a,si,null);if not allowed then raise exception 'Unauthorized read %',actor;end if;exception when insufficient_privilege then if allowed then raise;end if;end;
  begin perform public.list_supervision_findings(a,current_setting('hp.bsite')::uuid,null);raise exception 'Cross-tenant listing';exception when insufficient_privilege then null;end;
 end loop;
end $$;
reset role;
delete from public.site_assignments where organization_id=current_setting('hp.a')::uuid and site_id=current_setting('hp.site')::uuid and user_id='00000000-0000-4000-8000-000000000098';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000098',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;
begin
 begin perform public.list_supervision_findings(a,si,null);raise exception 'Revoked read';exception when insufficient_privilege then null;end;
 begin perform public.transition_supervision_finding(a,si,current_setting('hp.finding')::uuid,gen_random_uuid(),'submit','Revoked',null,null,null,7);raise exception 'Revoked write';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
update public.organization_modules set enabled=false where organization_id=current_setting('hp.a')::uuid and module_key='supervision';
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;
begin
 begin perform public.list_supervision_findings(a,si,null);raise exception 'Disabled listing';exception when insufficient_privilege then null;end;
 begin perform public.transition_supervision_finding(a,si,current_setting('hp.finding')::uuid,gen_random_uuid(),'reopen','Disabled',null,null,null,7);raise exception 'Disabled mutation';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('hp.a')::uuid;
begin
 if (select count(*) from sv_private.supervision_findings where organization_id=a)<>2 then raise exception 'Wrong findings count';end if;
 if (select count(*) from sv_private.supervision_finding_events where organization_id=a)<>7 then raise exception 'Wrong event count';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='supervision_finding')<>9 then raise exception 'Wrong audit count';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='supervision_finding' and (details - 'site_id' - 'report_id' - 'transition_id')<>'{}'::jsonb) then raise exception 'Sensitive audit details';end if;
 if exists(select 1 from sv_private.attendance_events where organization_id=a) or exists(select 1 from sv_private.incidents where organization_id=a) then raise exception 'Fabricated operational record';end if;
 if has_table_privilege('authenticated','sv_private.supervision_findings','SELECT,INSERT,UPDATE,DELETE') or has_table_privilege('authenticated','sv_private.supervision_finding_events','SELECT,INSERT,UPDATE,DELETE') or has_function_privilege('anon','public.transition_supervision_finding(uuid,uuid,uuid,uuid,text,text,uuid,timestamp,text,integer)','EXECUTE') or has_function_privilege('service_role','public.list_supervision_findings(uuid,uuid,uuid)','EXECUTE') then raise exception 'Unexpected privileges';end if;
end $$;
rollback;
select 'F09.03 supervision findings checks passed' as result;
