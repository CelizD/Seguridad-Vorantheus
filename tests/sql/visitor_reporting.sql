\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000791','inv-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000792','inv-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000793','inv-guard@example.test',now()),
('00000000-0000-4000-8000-000000000794','inv-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000795','inv-supervisor@example.test',now());
set local role service_role;
select set_config('visitors.a',public.provision_organization('90000000-0000-4000-8000-000000000791','Patrol A','00000000-0000-4000-8000-000000000791')::text,true);
select set_config('visitors.b',public.provision_organization('90000000-0000-4000-8000-000000000792','Patrol B','00000000-0000-4000-8000-000000000792')::text,true);
reset role;
select set_config('visitors.site','92000000-0000-4000-8000-000000000791',true);
select set_config('visitors.other_site','92000000-0000-4000-8000-000000000792',true);
select set_config('visitors.bsite','92000000-0000-4000-8000-000000000793',true);
select set_config('visitors.post','93000000-0000-4000-8000-000000000791',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000793','guard'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000794','guard'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000795','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000791',current_setting('visitors.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000792',current_setting('visitors.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('visitors.site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000000791','Site A1'),
(current_setting('visitors.other_site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000000791','Site A2'),
(current_setting('visitors.bsite')::uuid,current_setting('visitors.b')::uuid,'91000000-0000-4000-8000-000000000792','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('visitors.post')::uuid,current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000792',current_setting('visitors.a')::uuid,current_setting('visitors.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000793',current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000795'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000793'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000794');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000791',true);
reset role;
insert into public.posts(id,organization_id,site_id,name) values('93000000-0000-4000-8000-000000000794',current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'Other entrance');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000791',true);
do $$
declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;p uuid:=current_setting('visitors.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');k uuid:=gen_random_uuid();i uuid;j uuid;o uuid;c uuid;n uuid;rec jsonb;actor uuid:='00000000-0000-4000-8000-000000000793';
begin
 perform public.upsert_personnel_profile(a,actor,'INV-93','Guard fictitious');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('vi.shift',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 actor:='00000000-0000-4000-8000-000000000794';perform public.upsert_personnel_profile(a,actor,'INV-94','Other guard');perform public.set_personnel_post(a,actor,'93000000-0000-4000-8000-000000000794',true);
 perform set_config('vi.other_shift',public.schedule_work_shift(a,actor,'93000000-0000-4000-8000-000000000794',t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 update public.organization_modules set enabled=true where organization_id=a and module_key='preregistration';
 i:=public.create_visitor_preregistration(a,si,p,gen_random_uuid(),'Synthetic Active','meeting',t-interval '5 minutes',t+interval '1 hour','UTC');
 j:=public.create_visitor_preregistration(a,si,p,gen_random_uuid(),'Synthetic Future','delivery',t+interval '1 hour',t+interval '2 hours','UTC');
 o:=public.create_visitor_preregistration(a,si,'93000000-0000-4000-8000-000000000794',gen_random_uuid(),'Other entrance','other',t-interval '5 minutes',t+interval '1 hour','UTC');
 c:=public.create_visitor_preregistration(a,si,p,gen_random_uuid(),'Synthetic Cancel','meeting',t-interval '5 minutes',t+interval '1 hour','UTC');
 n:=public.create_visitor_preregistration(a,si,p,gen_random_uuid(),'No invite','meeting',t-interval '5 minutes',t+interval '1 hour','UTC');
 rec:=public.issue_visitor_invitation(a,si,i,k);
 if rec->>'reference' is null or rec->>'invitation_id' is null then raise exception 'Issue missing reference';end if;
 if public.issue_visitor_invitation(a,si,i,k)->>'reference' is not null or public.issue_visitor_invitation(a,si,i,k)->>'invitation_id' is distinct from rec->>'invitation_id' then raise exception 'Replay leaked secret or wrong receipt';end if;
 begin perform public.issue_visitor_invitation(a,si,j,k);raise exception 'Request conflict accepted';exception when unique_violation then null;end;
 begin perform public.issue_visitor_invitation(a,si,i,gen_random_uuid());raise exception 'Second live reference';exception when object_not_in_prerequisite_state then null;end;
 perform set_config('vi.i',i::text,true);perform set_config('vi.ref',rec->>'reference',true);perform set_config('vi.inv',rec->>'invitation_id',true);
 perform set_config('vi.future',public.issue_visitor_invitation(a,si,j,gen_random_uuid())->>'reference',true);
 perform set_config('vi.other',public.issue_visitor_invitation(a,si,o,gen_random_uuid())->>'reference',true);
 perform set_config('vi.cancel',public.issue_visitor_invitation(a,si,c,gen_random_uuid())->>'reference',true);
 perform public.cancel_visitor_preregistration(a,si,c);
 begin perform public.issue_visitor_invitation(a,si,c,gen_random_uuid());raise exception 'Cancelled visit issued';exception when object_not_in_prerequisite_state then null;end;
 if public.get_visitor_invitation_history(a,si,i)::text like '%'||(rec->>'reference')||'%' or public.get_visitor_invitation_history(a,si,i)::text like '%reference_hash%' then raise exception 'History leaked secret';end if;
end $$;

reset role;
select set_config('vr.from',((clock_timestamp() at time zone 'UTC')::date-1)::text,true);
select set_config('vr.until',((clock_timestamp() at time zone 'UTC')::date+2)::text,true);
insert into sv_private.visitor_preregistrations(organization_id,site_id,post_id,visitor_name,purpose,starts_at,ends_at,time_zone,created_by,request_id)
values(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('visitors.post')::uuid,'Expired synthetic','other',clock_timestamp()-interval '2 hours',clock_timestamp()-interval '1 hour','UTC','00000000-0000-4000-8000-000000000791',gen_random_uuid()),
(current_setting('visitors.a')::uuid,current_setting('visitors.other_site')::uuid,'93000000-0000-4000-8000-000000000792','Foreign site synthetic','meeting',clock_timestamp(),clock_timestamp()+interval '1 hour','UTC','00000000-0000-4000-8000-000000000791',gen_random_uuid()),
(current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,'93000000-0000-4000-8000-000000000793','Foreign tenant synthetic','meeting',clock_timestamp(),clock_timestamp()+interval '1 hour','UTC','00000000-0000-4000-8000-000000000792',gen_random_uuid());
insert into sv_private.visitor_preregistrations(organization_id,site_id,post_id,visitor_name,purpose,starts_at,ends_at,time_zone,created_by,request_id)
select current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('visitors.post')::uuid,'Bulk synthetic','meeting','2099-01-01 12:00+00','2099-01-01 13:00+00','UTC','00000000-0000-4000-8000-000000000791',gen_random_uuid() from generate_series(1,501);
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000793',true);
select public.submit_attendance_operation(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.shift')::uuid;v uuid;
begin
 v:=public.confirm_visitor_arrival(a,s,current_setting('vi.ref')::uuid,gen_random_uuid(),true);
 if v is null then raise exception 'Missing arrival';end if;
 perform set_config('vr.visit',v::text,true);
 perform public.register_visitor_entry(a,s,gen_random_uuid(),'Manual synthetic','meeting');
 begin perform public.report_visitor_preregistrations(a,current_setting('visitors.site')::uuid,current_setting('vr.from')::date,current_setting('vr.until')::date,null,'all',0);raise exception 'Guard reporting';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000795',true);
do $$
declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;f date:=current_setting('vr.from')::date;u date:=current_setting('vr.until')::date;r jsonb;
begin
 r:=public.report_visitor_preregistrations(a,si,f,u,null,'all',0);
 if r->'summary'<>jsonb_build_object('total',6,'planned',1,'active',2,'expired',1,'cancelled',1,'present',1,'departed',0,'matching',6) or jsonb_array_length(r->'rows')<>6 then raise exception 'Wrong summary: %',r->'summary';end if;
 if not exists(select 1 from jsonb_array_elements(r->'rows') x where x->>'visit_id'=current_setting('vr.visit') and x->>'state'='present' and x->>'visitor_name'='Synthetic Active' and x->>'entered_at' is not null) then raise exception 'Missing linked history';end if;
 if r::text like '%Foreign%' or r::text like '%Manual synthetic%' or r::text like '%reference_hash%' or r::text like '%'||current_setting('vi.ref')||'%' then raise exception 'Scope/secret leak';end if;
 r:=public.report_visitor_preregistrations(a,si,f,u,current_setting('visitors.post')::uuid,'present',0);
 if r->'summary'->>'total'<>'5' or r->'summary'->>'matching'<>'1' or jsonb_array_length(r->'rows')<>1 then raise exception 'Post and state filter';end if;
 if jsonb_array_length(public.report_visitor_preregistrations(a,si,f,u,null,'all',6)->'rows')<>0 then raise exception 'Offset incorrect';end if;
 begin perform public.export_visitor_preregistrations(a,si,f,u,null,'all');raise exception 'Supervisor export';exception when insufficient_privilege then null;end;
 begin perform public.report_visitor_preregistrations(a,current_setting('visitors.other_site')::uuid,f,u,null,'all',0);raise exception 'Other site report';exception when insufficient_privilege then null;end;
 begin perform public.report_visitor_preregistrations(a,si,f,u,'93000000-0000-4000-8000-000000000792','all',0);raise exception 'Other site post filter';exception when insufficient_privilege then null;end;
 begin perform public.report_visitor_preregistrations(a,si,f,f+32,null,'all',0);raise exception 'Invalid date range accepted';exception when invalid_parameter_value then null;end;
 begin perform public.report_visitor_preregistrations(a,si,f,u,null,'other',0);raise exception 'Invalid state accepted';exception when invalid_parameter_value then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000793',true);
select public.register_visitor_exit(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,current_setting('vr.visit')::uuid,gen_random_uuid());
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000792',true);
do $$ begin
 begin perform public.report_visitor_preregistrations(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('vr.from')::date,current_setting('vr.until')::date,null,'all',0);raise exception 'Foreign tenant report';exception when insufficient_privilege then null;end;
 begin perform public.export_visitor_preregistrations(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('vr.from')::date,current_setting('vr.until')::date,null,'all');raise exception 'Foreign tenant export';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000791',true);
do $$
declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;f date:=current_setting('vr.from')::date;u date:=current_setting('vr.until')::date;r jsonb;
begin
 r:=public.export_visitor_preregistrations(a,si,f,u,null,'departed');
 if r->'summary'->>'matching'<>'1' or r->'summary'->>'departed'<>'1' or r->'summary'->>'present'<>'0' or jsonb_array_length(r->'rows')<>1 or r->'rows'->0->>'exited_at' is null then raise exception 'Departure export wrong';end if;
 if r::text like '%visitor_name%' or r::text like '%Synthetic Active%' or r::text like '%reference_hash%' or r::text like '%'||current_setting('vi.ref')||'%' then raise exception 'Export exposed sensitive data';end if;
 r:=public.report_visitor_preregistrations(a,si,date '2099-01-01',date '2099-01-02',null,'all',0);
 if r->'summary'->>'matching'<>'501' or jsonb_array_length(r->'rows')<>51 then raise exception 'Page size/cap wrong';end if;
 begin perform public.export_visitor_preregistrations(a,si,date '2099-01-01',date '2099-01-02',null,'all');raise exception 'Oversized export accepted';exception when object_not_in_prerequisite_state then null;end;
 update public.organization_modules set enabled=false where organization_id=a and module_key='preregistration';
 begin perform public.report_visitor_preregistrations(a,si,f,u,null,'all',0);raise exception 'Disabled report';exception when insufficient_privilege then null;end;
 begin perform public.export_visitor_preregistrations(a,si,f,u,null,'all');raise exception 'Disabled export';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;
begin
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='visitor_preregistration_report' and action='export')<>1 or not exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='visitor_preregistration_report' and details->>'rows'='1' and details->>'state'='departed' and (details-'site_id'-'from'-'until'-'post_id'-'state'-'rows')='{}'::jsonb) then raise exception 'Audit wrong';end if;
 if has_function_privilege('anon','public.report_visitor_preregistrations(uuid,uuid,date,date,uuid,text,integer)','EXECUTE') or has_function_privilege('service_role','public.export_visitor_preregistrations(uuid,uuid,date,date,uuid,text)','EXECUTE') or has_function_privilege('authenticated','sv_private.visitor_preregistration_report(uuid,uuid,date,date,uuid,text,integer,integer,boolean)','EXECUTE') then raise exception 'Unexpected grants';end if;
end $$;
rollback;
select 'F11.04 visitor reports checks passed' as result;
