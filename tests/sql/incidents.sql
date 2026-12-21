\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000091','incident-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000092','incident-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000093','incident-guard@example.test',now()),
('00000000-0000-4000-8000-000000000094','incident-admin@example.test',now()),
('00000000-0000-4000-8000-000000000095','incident-supervisor@example.test',now());
set local role service_role;
select set_config('incident.a',public.provision_organization('90000000-0000-4000-8000-000000000091','Patrol A','00000000-0000-4000-8000-000000000091')::text,true);
select set_config('incident.b',public.provision_organization('90000000-0000-4000-8000-000000000092','Patrol B','00000000-0000-4000-8000-000000000092')::text,true);
reset role;
select set_config('incident.site','92000000-0000-4000-8000-000000000091',true);
select set_config('incident.other_site','92000000-0000-4000-8000-000000000092',true);
select set_config('incident.bsite','92000000-0000-4000-8000-000000000093',true);
select set_config('incident.post','93000000-0000-4000-8000-000000000091',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('incident.a')::uuid,'00000000-0000-4000-8000-000000000093','guard'),
(current_setting('incident.a')::uuid,'00000000-0000-4000-8000-000000000094','admin'),
(current_setting('incident.a')::uuid,'00000000-0000-4000-8000-000000000095','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000091',current_setting('incident.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000092',current_setting('incident.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('incident.site')::uuid,current_setting('incident.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A1'),
(current_setting('incident.other_site')::uuid,current_setting('incident.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A2'),
(current_setting('incident.bsite')::uuid,current_setting('incident.b')::uuid,'91000000-0000-4000-8000-000000000092','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('incident.post')::uuid,current_setting('incident.a')::uuid,current_setting('incident.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000092',current_setting('incident.a')::uuid,current_setting('incident.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000093',current_setting('incident.b')::uuid,current_setting('incident.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('incident.a')::uuid,current_setting('incident.site')::uuid,'00000000-0000-4000-8000-000000000095'),
(current_setting('incident.a')::uuid,current_setting('incident.site')::uuid,'00000000-0000-4000-8000-000000000093');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$
declare a uuid:=current_setting('incident.a')::uuid;g uuid:='00000000-0000-4000-8000-000000000093';post uuid:=current_setting('incident.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');
begin
 perform public.upsert_personnel_profile(a,g,'INC-93','Guard Fictitious');
 perform public.set_personnel_post(a,g,post,true);
 perform set_config('incident.shift',public.schedule_work_shift(a,g,post,t-interval '30 minutes',t+interval '2 hours','UTC',5)::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$
declare a uuid:=current_setting('incident.a')::uuid;s uuid:=current_setting('incident.shift')::uuid;r uuid:=gen_random_uuid();x uuid;
begin
 begin perform public.report_incident(a,s,r,'access','medium','Synthetic issue','SYNTHETIC_PRIVATE_DESCRIPTION');raise exception 'Unconfirmed shift';exception when object_not_in_prerequisite_state then null;end;
 perform public.submit_attendance_operation(a,s,'in',gen_random_uuid(),clock_timestamp(),true);
 x:=public.report_incident(a,s,r,'access','medium','Synthetic issue','SYNTHETIC_PRIVATE_DESCRIPTION');
 perform set_config('incident.id',x::text,true);
 if public.report_incident(a,s,r,'access','medium','Synthetic issue','SYNTHETIC_PRIVATE_DESCRIPTION') is distinct from x then raise exception 'Report replay';end if;
 begin perform public.report_incident(a,s,r,'access','high','Changed','Other');raise exception 'Changed replay';exception when invalid_parameter_value then null;end;
 begin perform public.report_incident(a,s,gen_random_uuid(),'access','high','Blank','   ');raise exception 'Blank description';exception when invalid_parameter_value then null;end;
 if (select count(*) from public.list_incidents(a,null,true,'open',0))<>1 then raise exception 'Own report list';end if;
 begin perform public.list_incidents(a,current_setting('incident.site')::uuid,false,'all',0);raise exception 'Guard team read';exception when insufficient_privilege then null;end;
 begin perform public.transition_incident(a,x,gen_random_uuid(),'open','in_review','No');raise exception 'Guard transition';exception when insufficient_privilege then null;end;
 begin perform public.list_incident_transitions(a,x);raise exception 'Guard internal timeline';exception when insufficient_privilege then null;end;
 begin perform public.report_incident(current_setting('incident.b')::uuid,s,gen_random_uuid(),'access','low','Fake','Fake');raise exception 'Cross tenant report';exception when insufficient_privilege then null;end;
 begin perform 1 from sv_private.incidents;raise exception 'Direct read';exception when insufficient_privilege then null;end;
 perform public.submit_attendance_operation(a,s,'out',gen_random_uuid(),clock_timestamp(),true);
 begin perform public.report_incident(a,s,gen_random_uuid(),'access','low','Late','Late');raise exception 'Closed shift';exception when object_not_in_prerequisite_state then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$
declare a uuid:=current_setting('incident.a')::uuid;x uuid:=current_setting('incident.id')::uuid;r uuid:=gen_random_uuid();j jsonb;
begin
 if (select count(*) from public.list_incidents(a,current_setting('incident.site')::uuid,false,'all',0))<>1 then raise exception 'Supervisor scope';end if;
 begin perform public.list_incidents(a,current_setting('incident.other_site')::uuid,false,'all',0);raise exception 'Other site';exception when insufficient_privilege then null;end;
 begin perform public.transition_incident(a,x,r,'open','resolved','Skipped');raise exception 'Skipped review';exception when invalid_parameter_value then null;end;
 j:=public.transition_incident(a,x,r,'open','in_review','SYNTHETIC_PRIVATE_NOTE');
 if public.transition_incident(a,x,r,'open','in_review','SYNTHETIC_PRIVATE_NOTE') is distinct from j then raise exception 'Review replay';end if;
 begin perform public.transition_incident(a,x,r,'open','in_review','Modified');raise exception 'Changed replay';exception when invalid_parameter_value then null;end;
 begin perform public.transition_incident(a,x,gen_random_uuid(),'open','in_review','Stale');raise exception 'Stale transition';exception when serialization_failure then null;end;
 perform public.transition_incident(a,x,gen_random_uuid(),'in_review','resolved','Resolved in sandbox');
 if (select count(*) from public.list_incident_transitions(a,x))<>2 then raise exception 'Timeline count';end if;
 if (select count(*) from public.list_incidents(a,current_setting('incident.site')::uuid,false,'resolved',0))<>1 then raise exception 'Resolved filter';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000092',true);
do $$ begin
 begin perform public.list_incident_transitions(current_setting('incident.a')::uuid,current_setting('incident.id')::uuid);raise exception 'Cross company timeline';exception when insufficient_privilege then null;end;
 begin perform public.transition_incident(current_setting('incident.a')::uuid,current_setting('incident.id')::uuid,gen_random_uuid(),'in_review','resolved','Unauthorized');raise exception 'Cross company write';exception when insufficient_privilege then null;end;
end $$;
reset role;
delete from public.site_assignments where organization_id=current_setting('incident.a')::uuid and user_id='00000000-0000-4000-8000-000000000095';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ begin
 begin perform public.list_incident_transitions(current_setting('incident.a')::uuid,current_setting('incident.id')::uuid);raise exception 'Revoked supervisor scope';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$ begin
 if not exists(select 1 from public.list_incidents(current_setting('incident.a')::uuid,null,true,'resolved',0)) then raise exception 'Reporter cannot follow status';end if;
end $$;
reset role;
do $$ begin
 if (select count(*) from sv_private.incidents where organization_id=current_setting('incident.a')::uuid)<>1 then raise exception 'Duplicate incident';end if;
 if (select count(*) from sv_private.audit_events where organization_id=current_setting('incident.a')::uuid and entity_type='incidents')<>3 or exists(select 1 from sv_private.audit_events where details::text like '%SYNTHETIC_PRIVATE_%') then raise exception 'Audit privacy/replay';end if;
end $$;
rollback;
