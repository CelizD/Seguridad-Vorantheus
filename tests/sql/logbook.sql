\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000091','logbook-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000092','logbook-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000093','logbook-guard@example.test',now()),
('00000000-0000-4000-8000-000000000094','logbook-admin@example.test',now()),
('00000000-0000-4000-8000-000000000095','logbook-supervisor@example.test',now());
set local role service_role;
select set_config('logbook.a',public.provision_organization('90000000-0000-4000-8000-000000000091','Patrol A','00000000-0000-4000-8000-000000000091')::text,true);
select set_config('logbook.b',public.provision_organization('90000000-0000-4000-8000-000000000092','Patrol B','00000000-0000-4000-8000-000000000092')::text,true);
reset role;
select set_config('logbook.site','92000000-0000-4000-8000-000000000091',true);
select set_config('logbook.other_site','92000000-0000-4000-8000-000000000092',true);
select set_config('logbook.bsite','92000000-0000-4000-8000-000000000093',true);
select set_config('logbook.post','93000000-0000-4000-8000-000000000091',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('logbook.a')::uuid,'00000000-0000-4000-8000-000000000093','guard'),
(current_setting('logbook.a')::uuid,'00000000-0000-4000-8000-000000000094','admin'),
(current_setting('logbook.a')::uuid,'00000000-0000-4000-8000-000000000095','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000091',current_setting('logbook.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000092',current_setting('logbook.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('logbook.site')::uuid,current_setting('logbook.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A1'),
(current_setting('logbook.other_site')::uuid,current_setting('logbook.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A2'),
(current_setting('logbook.bsite')::uuid,current_setting('logbook.b')::uuid,'91000000-0000-4000-8000-000000000092','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('logbook.post')::uuid,current_setting('logbook.a')::uuid,current_setting('logbook.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000092',current_setting('logbook.a')::uuid,current_setting('logbook.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000093',current_setting('logbook.b')::uuid,current_setting('logbook.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('logbook.a')::uuid,current_setting('logbook.site')::uuid,'00000000-0000-4000-8000-000000000095'),
(current_setting('logbook.a')::uuid,current_setting('logbook.site')::uuid,'00000000-0000-4000-8000-000000000093');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$
declare a uuid:=current_setting('logbook.a')::uuid;g uuid:='00000000-0000-4000-8000-000000000093';post uuid:=current_setting('logbook.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');
begin
 perform public.upsert_personnel_profile(a,g,'LOG-93','Guard Fictitious');
 perform public.set_personnel_post(a,g,post,true);
 perform set_config('logbook.shift',public.schedule_work_shift(a,g,post,t-interval '30 minutes',t+interval '2 hours','UTC',5)::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$
declare a uuid:=current_setting('logbook.a')::uuid;s uuid:=current_setting('logbook.shift')::uuid;r uuid:=gen_random_uuid();j jsonb;
begin
 if exists(select 1 from public.list_logbook_shift_options(a)) then raise exception 'Shift without entry';end if;
 begin perform public.append_logbook_entry(a,s,r,'routine','Synthetic');raise exception 'Unconfirmed shift';exception when object_not_in_prerequisite_state then null;end;
 perform public.submit_attendance_operation(a,s,'in',gen_random_uuid(),clock_timestamp(),true);
 if (select count(*) from public.list_logbook_shift_options(a))<>1 then raise exception 'Eligible shift missing';end if;
 j:=public.append_logbook_entry(a,s,r,'routine','SYNTHETIC_PRIVATE_LOG');
 if j->>'user_id' is distinct from auth.uid()::text or public.append_logbook_entry(a,s,r,'routine','SYNTHETIC_PRIVATE_LOG') is distinct from j then raise exception 'Receipt identity/replay';end if;
 perform set_config('logbook.request',r::text,true);
 perform set_config('logbook.receipt',j::text,true);
 begin perform public.append_logbook_entry(a,s,r,'routine','Changed');raise exception 'Changed replay';exception when invalid_parameter_value then null;end;
 begin perform public.append_logbook_entry(a,s,gen_random_uuid(),'routine',repeat('x',2001));raise exception 'Oversize';exception when invalid_parameter_value then null;end;
 begin perform public.append_logbook_entry(a,s,gen_random_uuid(),'invalid','Test');raise exception 'Category';exception when invalid_parameter_value then null;end;
 begin perform public.list_logbook_entries(a,current_setting('logbook.site')::uuid,false,0);raise exception 'Guard team read';exception when insufficient_privilege then null;end;
 begin perform public.list_logbook_entries(current_setting('logbook.b')::uuid,null,true,0);raise exception 'Foreign organization';exception when insufficient_privilege then null;end;
 begin perform 1 from sv_private.logbook_entries;raise exception 'Direct read';exception when insufficient_privilege then null;end;
 if (select count(*) from public.list_logbook_entries(a,null,true,0))<>1 then raise exception 'Own history';end if;
 perform public.submit_attendance_operation(a,s,'out',gen_random_uuid(),clock_timestamp(),true);
 if public.append_logbook_entry(a,s,r,'routine','SYNTHETIC_PRIVATE_LOG') is distinct from j then raise exception 'Late receipt';end if;
 begin perform public.append_logbook_entry(a,s,gen_random_uuid(),'routine','Late');raise exception 'Closed shift';exception when object_not_in_prerequisite_state then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$
declare a uuid:=current_setting('logbook.a')::uuid;
begin
 if (select count(*) from public.list_logbook_entries(a,current_setting('logbook.site')::uuid,false,0))<>1 then raise exception 'Supervisor assigned history';end if;
 begin perform public.list_logbook_entries(a,current_setting('logbook.other_site')::uuid,false,0);raise exception 'Supervisor other site';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000092',true);
do $$ begin
 begin perform public.list_logbook_entries(current_setting('logbook.a')::uuid,current_setting('logbook.site')::uuid,false,0);raise exception 'Foreign administrator';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ begin
 if (select count(*) from sv_private.logbook_entries where organization_id=current_setting('logbook.a')::uuid)<>1 then raise exception 'Duplicate entry';end if;
 if (select count(*) from sv_private.audit_events where organization_id=current_setting('logbook.a')::uuid and entity_type='logbook_entries')<>1 or exists(select 1 from sv_private.audit_events where details::text like '%SYNTHETIC_PRIVATE_LOG%') then raise exception 'Audit privacy/replay';end if;
end $$;
rollback;
