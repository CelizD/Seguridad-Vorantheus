\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000991','vlink-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000992','vlink-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000993','vlink-guard@example.test',now()),
('00000000-0000-4000-8000-000000000994','vlink-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000995','vlink-supervisor@example.test',now());
set local role service_role;
select set_config('visitors.a',public.provision_organization('90000000-0000-4000-8000-000000000991','Patrol A','00000000-0000-4000-8000-000000000991')::text,true);
select set_config('visitors.b',public.provision_organization('90000000-0000-4000-8000-000000000992','Patrol B','00000000-0000-4000-8000-000000000992')::text,true);
reset role;
select set_config('visitors.site','92000000-0000-4000-8000-000000000991',true);
select set_config('visitors.other_site','92000000-0000-4000-8000-000000000992',true);
select set_config('visitors.bsite','92000000-0000-4000-8000-000000000993',true);
select set_config('visitors.post','93000000-0000-4000-8000-000000000991',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000993','guard'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000994','guard'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000995','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000991',current_setting('visitors.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000992',current_setting('visitors.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('visitors.site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000000991','Site A1'),
(current_setting('visitors.other_site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000000991','Site A2'),
(current_setting('visitors.bsite')::uuid,current_setting('visitors.b')::uuid,'91000000-0000-4000-8000-000000000992','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('visitors.post')::uuid,current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000992',current_setting('visitors.a')::uuid,current_setting('visitors.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000993',current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000995'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000993'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000994');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
reset role;
insert into public.posts(id,organization_id,site_id,name) values('93000000-0000-4000-8000-000000000994',current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'Other entrance');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
do $$
declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;p uuid:=current_setting('visitors.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');k uuid:=gen_random_uuid();i uuid;j uuid;o uuid;c uuid;n uuid;rec jsonb;actor uuid:='00000000-0000-4000-8000-000000000993';
begin
 perform public.upsert_personnel_profile(a,actor,'VEH-93','Guard fictitious');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('vi.shift',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 actor:='00000000-0000-4000-8000-000000000994';perform public.upsert_personnel_profile(a,actor,'VEH-94','Other guard');perform public.set_personnel_post(a,actor,'93000000-0000-4000-8000-000000000994',true);
 perform set_config('vi.other_shift',public.schedule_work_shift(a,actor,'93000000-0000-4000-8000-000000000994',t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);

 actor:='00000000-0000-4000-8000-000000000995';perform public.upsert_personnel_profile(a,actor,'VEH-95','Supervisor synthetic');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('vi.relief',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 update public.organization_modules set enabled=true where organization_id=a and module_key='vehicles';
 i:=public.register_vehicle(a,si,gen_random_uuid(),'VEH-1','ABC-123','MX','BC','car','employee');
 j:=public.register_vehicle(a,si,gen_random_uuid(),'VEH-2','XYZ-456','MX','BC','truck','supplier');
 o:=public.register_vehicle(a,current_setting('visitors.other_site')::uuid,gen_random_uuid(),'VEH-3','OTH-1','MX','BC','van','company');
 c:=public.register_vehicle(a,si,gen_random_uuid(),'VEH-4','RET-1','MX','BC','car','employee');
 perform public.retire_vehicle(a,si,c);
 perform set_config('vh.car',i::text,true);perform set_config('vh.truck',j::text,true);
end $$;

do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;p uuid:=current_setting('visitors.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');r uuid;
begin
 perform public.register_vehicle(a,si,gen_random_uuid(),'LINK-1','LNK-1','MX','BC','car','visitor');
 perform public.register_vehicle(a,si,gen_random_uuid(),'LINK-2','LNK-2','MX','BC','car','visitor');
 perform public.register_vehicle(a,si,gen_random_uuid(),'LINK-3','LNK-3','MX','BC','car','visitor');
 update public.organization_modules set enabled=true where organization_id=a and module_key='preregistration';
 r:=public.create_visitor_preregistration(a,si,p,gen_random_uuid(),'Scheduled synthetic','meeting',t-interval '5 minutes',t+interval '1 hour','UTC');
 perform set_config('vh.inv',public.issue_visitor_invitation(a,si,r,gen_random_uuid())->>'reference',true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
select public.submit_attendance_operation(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000994',true);
select public.submit_attendance_operation(current_setting('visitors.a')::uuid,current_setting('vi.other_shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000995',true);
select public.submit_attendance_operation(current_setting('visitors.a')::uuid,current_setting('vi.relief')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
select set_config('vh.visit',public.confirm_visitor_arrival(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,current_setting('vh.inv')::uuid,gen_random_uuid(),true)::text,true);
select set_config('vh.manual',public.register_visitor_entry(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,gen_random_uuid(),'Manual synthetic','meeting')::text,true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000994',true);
select set_config('vh.other_visit',public.register_visitor_entry(current_setting('visitors.a')::uuid,current_setting('vi.other_shift')::uuid,gen_random_uuid(),'Other post synthetic','meeting')::text,true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.shift')::uuid;m uuid;v uuid:=current_setting('vh.visit')::uuid;
begin
 m:=public.register_vehicle_entry_linked(a,s,gen_random_uuid(),'LNK1','MX','BC',true,v);
 perform set_config('vh.link_move',m::text,true);
 m:=public.register_vehicle_entry(a,s,gen_random_uuid(),'XYZ456','MX','BC',true);
 perform public.register_vehicle_exit(a,s,m,gen_random_uuid(),true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000994',true);
select public.register_vehicle_entry(current_setting('visitors.a')::uuid,current_setting('vi.other_shift')::uuid,gen_random_uuid(),'ABC123','MX','BC',true);
reset role;
select set_config('vr.from',((clock_timestamp() at time zone 'UTC')::date-1)::text,true);
select set_config('vr.until',((clock_timestamp() at time zone 'UTC')::date+2)::text,true);
-- Synthetic closed fixtures to exercise the export ceiling; never in live databases.
insert into sv_private.vehicle_movements(organization_id,site_id,post_id,vehicle_id,entry_shift_id,entry_user_id,entry_request,entered_at,exit_shift_id,exit_user_id,exit_request,exited_at,access_validation)
select current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('visitors.post')::uuid,current_setting('vh.truck')::uuid,current_setting('vi.shift')::uuid,'00000000-0000-4000-8000-000000000993',gen_random_uuid(),'2099-01-01 12:00+00',current_setting('vi.shift')::uuid,'00000000-0000-4000-8000-000000000993',gen_random_uuid(),'2099-01-01 13:00+00','legacy_recorded' from generate_series(1,501);
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
do $$ begin
 begin perform public.report_vehicle_movements(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('vr.from')::date,current_setting('vr.until')::date,null,'all',null,null,0);raise exception 'Guard report';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000995',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;f date:=current_setting('vr.from')::date;u date:=current_setting('vr.until')::date;r jsonb;
begin
 r:=public.report_vehicle_movements(a,si,f,u,null,'all',null,null,0);
 if r->'summary'<>jsonb_build_object('total',3,'present',2,'departed',1,'linked',1,'legacy',0,'matching',3,'current_present',2) or jsonb_array_length(r->'rows')<>3 then raise exception 'Wrong report totals %',r->'summary';end if;
 if not exists(select 1 from jsonb_array_elements(r->'rows') x where x->>'movement_id'=current_setting('vh.link_move') and x->>'visitor_visit_id'=current_setting('vh.visit') and x->>'plate'='LNK1' and x->>'state'='present' and x->>'access_validation'='visitor_confirmed') then raise exception 'Linked history missing';end if;
 if r::text like '%visitor_name%' or r::text like '%Scheduled synthetic%' or r::text like '%'||current_setting('vh.inv')||'%' then raise exception 'Unnecessary visitor disclosure';end if;
 r:=public.report_vehicle_movements(a,si,f,u,current_setting('visitors.post')::uuid,'departed','truck','supplier',0);
 if r->'summary'->>'total'<>'1' or r->'summary'->>'matching'<>'1' or r->'summary'->>'current_present'<>'0' or r->'rows'->0->>'plate'<>'XYZ456' then raise exception 'Filter mismatch';end if;
 r:=public.report_vehicle_movements(a,si,u,u+1,null,'all',null,null,0);
 if r->'summary'->>'total'<>'0' or r->'summary'->>'current_present'<>'2' then raise exception 'Earlier arrivals lost from current count';end if;
 if jsonb_array_length(public.report_vehicle_movements(a,si,f,u,null,'all',null,null,3)->'rows')<>0 then raise exception 'Offset mismatch';end if;
 begin perform public.export_vehicle_movements(a,si,f,u,null,'all',null,null);raise exception 'Supervisor export';exception when insufficient_privilege then null;end;
 begin perform public.report_vehicle_movements(a,current_setting('visitors.other_site')::uuid,f,u,null,'all',null,null,0);raise exception 'Unassigned site';exception when insufficient_privilege then null;end;
 begin perform public.report_vehicle_movements(a,si,f,u,'93000000-0000-4000-8000-000000000992','all',null,null,0);raise exception 'Foreign site post';exception when insufficient_privilege then null;end;
 begin perform public.report_vehicle_movements(a,si,f,f+32,null,'all',null,null,0);raise exception 'Unbounded dates';exception when invalid_parameter_value then null;end;
 begin perform public.report_vehicle_movements(a,si,f,u,null,'all','invalid',null,0);raise exception 'Invalid type';exception when invalid_parameter_value then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000992',true);
do $$ begin
 begin perform public.report_vehicle_movements(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('vr.from')::date,current_setting('vr.until')::date,null,'all',null,null,0);raise exception 'Foreign tenant read';exception when insufficient_privilege then null;end;
 begin perform public.export_vehicle_movements(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('vr.from')::date,current_setting('vr.until')::date,null,'all',null,null);raise exception 'Foreign tenant export';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;f date:=current_setting('vr.from')::date;u date:=current_setting('vr.until')::date;r jsonb;
begin
 r:=public.export_vehicle_movements(a,si,f,u,null,'present','car','visitor');
 if r->'summary'->>'matching'<>'1' or jsonb_array_length(r->'rows')<>1 or r->'rows'->0->>'linked'<>'true' or r->'rows'->0->>'movement_id'<>current_setting('vh.link_move') then raise exception 'Incorrect export';end if;
 if exists(select 1 from jsonb_array_elements(r->'rows') x where x ?| array['plate','vehicle_code','country_code','region_code','visitor_visit_id','visitor_name']) then raise exception 'Export disclosed identifiers';end if;
 r:=public.report_vehicle_movements(a,si,date '2099-01-01',date '2099-01-02',null,'all',null,null,0);
 if r->'summary'->>'matching'<>'501' or r->'summary'->>'legacy'<>'501' or jsonb_array_length(r->'rows')<>51 then raise exception 'Page bound or legacy state';end if;
 begin perform public.export_vehicle_movements(a,si,date '2099-01-01',date '2099-01-02',null,'all',null,null);raise exception 'Oversized export';exception when object_not_in_prerequisite_state then null;end;
 update public.organization_modules set enabled=false where organization_id=a and module_key='vehicles';
 begin perform public.report_vehicle_movements(a,si,f,u,null,'all',null,null,0);raise exception 'Disabled report';exception when insufficient_privilege then null;end;
 begin perform public.export_vehicle_movements(a,si,f,u,null,'all',null,null);raise exception 'Disabled export';exception when insufficient_privilege then null;end;
end $$;
set constraints all immediate;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;
begin
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='vehicle_movement_report' and action='export')<>1 or not exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='vehicle_movement_report' and details->>'rows'='1' and details->>'usage_type'='visitor' and (details-'site_id'-'from'-'until'-'post_id'-'state'-'vehicle_type'-'usage_type'-'rows')='{}'::jsonb) then raise exception 'Wrong audit';end if;
 if has_function_privilege('anon','public.report_vehicle_movements(uuid,uuid,date,date,uuid,text,text,text,integer)','EXECUTE') or has_function_privilege('service_role','public.export_vehicle_movements(uuid,uuid,date,date,uuid,text,text,text)','EXECUTE') or has_function_privilege('authenticated','sv_private.vehicle_movement_report(uuid,uuid,date,date,uuid,text,text,text,integer,integer,boolean)','EXECUTE') then raise exception 'Unexpected grants';end if;
end $$;
rollback;
select 'F12.04 vehicle reporting checks passed' as result;
