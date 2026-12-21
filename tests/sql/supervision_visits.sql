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
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;other uuid:=current_setting('hp.other_site')::uuid;sup uuid:='00000000-0000-4000-8000-000000000095';s2 uuid:='00000000-0000-4000-8000-000000000098';
 t timestamp:=clock_timestamp() at time zone 'UTC';req uuid:=gen_random_uuid();i uuid;f uuid;c uuid;j uuid;
begin
 begin perform public.list_supervision_visits(a,si,null);raise exception 'Disabled visits';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='supervision';
 perform public.grant_client_portal(a,'91000000-0000-4000-8000-000000000091','hp-client@example.test');
 if (select count(*) from public.list_supervision_candidates(a,si,null))<>2 then raise exception 'Wrong candidates';end if;
 if (select count(*) from public.list_supervision_candidates(a,other,null))<>1 then raise exception 'Wrong site candidates';end if;
 i:=public.plan_supervision_visit(a,si,sup,req,t-interval '1 minute',t+interval '1 hour','UTC');
 if public.plan_supervision_visit(a,si,sup,req,t-interval '1 minute',t+interval '1 hour','UTC') is distinct from i then raise exception 'Plan retry changed ID';end if;
 begin perform public.plan_supervision_visit(a,si,sup,req,t-interval '1 minute',t+interval '2 hours','UTC');raise exception 'Changed replay';exception when invalid_parameter_value then null;end;
 begin perform public.plan_supervision_visit(a,other,sup,gen_random_uuid(),t,t+interval '30 minutes','UTC');raise exception 'Overlap between sites';exception when exclusion_violation then null;end;
 begin perform public.plan_supervision_visit(a,si,'00000000-0000-4000-8000-000000000093',gen_random_uuid(),t,t+interval '30 minutes','UTC');raise exception 'Guard assigned';exception when invalid_parameter_value then null;end;
 begin perform public.plan_supervision_visit(a,other,s2,gen_random_uuid(),t,t+interval '30 minutes','UTC');raise exception 'Unassigned supervisor';exception when invalid_parameter_value then null;end;
 begin perform public.plan_supervision_visit(a,si,s2,gen_random_uuid(),t+interval '1 hour',t,'UTC');raise exception 'Reverse range';exception when invalid_parameter_value then null;end;
 begin perform public.plan_supervision_visit(a,si,s2,gen_random_uuid(),t-interval '1 day',t,'UTC');raise exception 'Past range';exception when invalid_parameter_value then null;end;
 f:=public.plan_supervision_visit(a,si,sup,gen_random_uuid(),t+interval '2 hours',t+interval '3 hours','UTC');
 c:=public.plan_supervision_visit(a,si,sup,gen_random_uuid(),t+interval '4 hours',t+interval '5 hours','UTC');
 perform public.cancel_supervision_visit(a,si,c);perform public.cancel_supervision_visit(a,si,c);
 j:=public.plan_supervision_visit(a,si,s2,gen_random_uuid(),t-interval '1 minute',t+interval '1 hour','UTC');
 perform set_config('hp.visit',i::text,true);perform set_config('hp.future',f::text,true);perform set_config('hp.cancelled',c::text,true);perform set_config('hp.second',j::text,true);
 if (select count(*) from public.list_supervision_visits(a,si,null))<>4 then raise exception 'Wrong visit count';end if;
 if not exists(select 1 from public.list_supervision_visits(a,si,null) v where v.visit_id=i and v.state='active') or not exists(select 1 from public.list_supervision_visits(a,si,null) v where v.visit_id=f and v.state='planned') or not exists(select 1 from public.list_supervision_visits(a,si,null) v where v.visit_id=c and v.state='cancelled') then raise exception 'Tracking states wrong';end if;
 begin perform public.complete_supervision_visit(a,si,i,gen_random_uuid(),'ok','ok','ok','ok','ok');raise exception 'Manager impersonated supervisor';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;i uuid:=current_setting('hp.visit')::uuid;req uuid:=gen_random_uuid();r uuid;standalone uuid:=gen_random_uuid();
begin
 if (select count(*) from public.list_supervision_visits(a,si,null))<>3 then raise exception 'Other supervisor visit exposed';end if;
 begin perform public.list_supervision_visits(a,si,current_setting('hp.second')::uuid);raise exception 'Unauthorized cursor';exception when invalid_parameter_value then null;end;
 begin perform public.list_supervision_candidates(a,si,null);raise exception 'Supervisor candidate access';exception when insufficient_privilege then null;end;
 begin perform public.cancel_supervision_visit(a,si,i);raise exception 'Supervisor cancelled visit';exception when insufficient_privilege then null;end;
 begin perform public.complete_supervision_visit(a,si,current_setting('hp.future')::uuid,gen_random_uuid(),'ok','ok','ok','ok','ok');raise exception 'Early completion';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.complete_supervision_visit(a,si,current_setting('hp.cancelled')::uuid,gen_random_uuid(),'ok','ok','ok','ok','ok');raise exception 'Cancelled completion';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.complete_supervision_visit(a,si,current_setting('hp.second')::uuid,gen_random_uuid(),'ok','ok','ok','ok','ok');raise exception 'Other supervisor completion';exception when insufficient_privilege then null;end;
 begin perform public.complete_supervision_visit(a,si,i,gen_random_uuid(),'not_checked','not_checked','not_checked','not_checked','not_checked');raise exception 'Empty report';exception when invalid_parameter_value then null;end;
 perform public.submit_supervision(a,si,standalone,'ok','ok','ok','ok','ok');
 begin perform public.complete_supervision_visit(a,si,i,standalone,'ok','ok','ok','ok','ok');raise exception 'Reused standalone report';exception when invalid_parameter_value then null;end;
 r:=public.complete_supervision_visit(a,si,i,req,'ok','issue','not_checked','ok','ok');
 if public.complete_supervision_visit(a,si,i,req,'ok','issue','not_checked','ok','ok') is distinct from r then raise exception 'Completion replay';end if;
 begin perform public.complete_supervision_visit(a,si,i,req,'issue','issue','not_checked','ok','ok');raise exception 'Changed completion';exception when object_not_in_prerequisite_state then null;end;
 if not exists(select 1 from public.list_supervision_visits(a,si,null) v where v.visit_id=i and v.state='completed' and v.report_id=r) then raise exception 'Completion missing';end if;
 if not exists(select 1 from public.list_supervisions(a,si,null) s where s.supervision_id=r and s.actor_user_id=auth.uid() and s.uniform='issue') then raise exception 'Report missing';end if;
end $$;
-- Move the second fictitious visit's end into the past to exercise late completion without a sleep.
reset role;
update sv_private.supervision_visits set ends_at=clock_timestamp()-interval '5 seconds' where id=current_setting('hp.second')::uuid;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000098',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;j uuid:=current_setting('hp.second')::uuid;
begin
 if not exists(select 1 from public.list_supervision_visits(a,si,null) v where v.visit_id=j and v.state='overdue') then raise exception 'Overdue state missing';end if;
 perform public.complete_supervision_visit(a,si,j,gen_random_uuid(),'ok','ok','ok','ok','ok');
 if not exists(select 1 from public.list_supervision_visits(a,si,null) v where v.visit_id=j and v.state='completed_late') then raise exception 'Late completion hidden';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000094',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;actor text;allowed boolean;
begin
 begin perform public.cancel_supervision_visit(a,si,current_setting('hp.visit')::uuid);raise exception 'Completed cancellation';exception when object_not_in_prerequisite_state then null;end;
 foreach actor in array array['091','092','093','094','095','096','097','098'] loop
  perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000'||actor,true);allowed:=actor in ('091','094','095','098');
  begin perform public.list_supervision_visits(a,si,null);if not allowed then raise exception 'Unauthorized visit read %',actor;end if;exception when insufficient_privilege then if allowed then raise;end if;end;
  begin perform public.list_supervision_visits(a,current_setting('hp.bsite')::uuid,null);raise exception 'Cross-company visit read';exception when insufficient_privilege then null;end;
 end loop;
end $$;
reset role;
delete from public.site_assignments where organization_id=current_setting('hp.a')::uuid and site_id=current_setting('hp.site')::uuid and user_id='00000000-0000-4000-8000-000000000095';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;
begin
 begin perform public.list_supervision_visits(a,si,null);raise exception 'Revoked read';exception when insufficient_privilege then null;end;
 begin perform public.complete_supervision_visit(a,si,current_setting('hp.future')::uuid,gen_random_uuid(),'ok','ok','ok','ok','ok');raise exception 'Revoked completion';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
update public.organization_modules set enabled=false where organization_id=current_setting('hp.a')::uuid and module_key='supervision';
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;
begin
 begin perform public.list_supervision_visits(a,si,null);raise exception 'Disabled read';exception when insufficient_privilege then null;end;
 begin perform public.cancel_supervision_visit(a,si,current_setting('hp.future')::uuid);raise exception 'Disabled cancellation';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('hp.a')::uuid;
begin
 if (select count(*) from sv_private.supervision_visits where organization_id=a)<>4 then raise exception 'Wrong visits';end if;
 if (select count(*) from sv_private.supervision_records where organization_id=a)<>3 then raise exception 'Wrong reports';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='supervision_visit')<>7 then raise exception 'Visit audit count';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='supervision_visit' and (details - 'site_id' - 'report_id')<>'{}'::jsonb) then raise exception 'Sensitive audit details';end if;
 if exists(select 1 from sv_private.attendance_events where organization_id=a) then raise exception 'Fabricated attendance';end if;
 if exists(select 1 from sv_private.incidents where organization_id=a) then raise exception 'Fabricated incident';end if;
 if has_table_privilege('authenticated','sv_private.supervision_visits','SELECT,INSERT,UPDATE,DELETE') or has_function_privilege('anon','public.plan_supervision_visit(uuid,uuid,uuid,uuid,timestamp,timestamp,text)','EXECUTE') or has_function_privilege('service_role','public.complete_supervision_visit(uuid,uuid,uuid,uuid,text,text,text,text,text)','EXECUTE') then raise exception 'Unexpected privileges';end if;
end $$;
rollback;
select 'F09.02 planned supervision checks passed' as result;
