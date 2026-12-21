\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000691','pre-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000692','pre-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000693','pre-guard@example.test',now()),
('00000000-0000-4000-8000-000000000694','pre-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000695','pre-supervisor@example.test',now());
set local role service_role;
select set_config('visitors.a',public.provision_organization('90000000-0000-4000-8000-000000000691','Patrol A','00000000-0000-4000-8000-000000000691')::text,true);
select set_config('visitors.b',public.provision_organization('90000000-0000-4000-8000-000000000692','Patrol B','00000000-0000-4000-8000-000000000692')::text,true);
reset role;
select set_config('visitors.site','92000000-0000-4000-8000-000000000691',true);
select set_config('visitors.other_site','92000000-0000-4000-8000-000000000692',true);
select set_config('visitors.bsite','92000000-0000-4000-8000-000000000693',true);
select set_config('visitors.post','93000000-0000-4000-8000-000000000691',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000693','guard'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000694','admin'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000695','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000691',current_setting('visitors.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000692',current_setting('visitors.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('visitors.site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000000691','Site A1'),
(current_setting('visitors.other_site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000000691','Site A2'),
(current_setting('visitors.bsite')::uuid,current_setting('visitors.b')::uuid,'91000000-0000-4000-8000-000000000692','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('visitors.post')::uuid,current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000692',current_setting('visitors.a')::uuid,current_setting('visitors.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000693',current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000695'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000693'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000694');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000691',true);
do $$
declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;p uuid:=current_setting('visitors.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');k uuid:=gen_random_uuid();i uuid;j uuid;
begin
 if exists(select 1 from public.organization_modules where organization_id=a and module_key='preregistration' and enabled) or not exists(select 1 from public.organization_modules where organization_id=a and module_key='preregistration') then raise exception 'Module not disabled by default';end if;
 begin perform public.create_visitor_preregistration(a,si,p,k,'Synthetic','meeting',t+interval '1 hour',t+interval '2 hours','UTC');raise exception 'Disabled module write';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='preregistration';
 i:=public.create_visitor_preregistration(a,si,p,k,' Synthetic Visitor ','meeting',t+interval '1 hour',t+interval '2 hours','UTC');
 if public.create_visitor_preregistration(a,si,p,k,'Synthetic Visitor','meeting',t+interval '1 hour',t+interval '2 hours','UTC') is distinct from i then raise exception 'Replay failed';end if;
 begin perform public.create_visitor_preregistration(a,si,p,k,'Changed','meeting',t+interval '1 hour',t+interval '2 hours','UTC');raise exception 'Conflicting replay';exception when unique_violation then null;end;
 begin perform public.create_visitor_preregistration(a,si,p,gen_random_uuid(),E'Synthetic\nVisitor','meeting',t+interval '1 hour',t+interval '2 hours','UTC');raise exception 'Control character accepted';exception when invalid_parameter_value then null;end;
 begin perform public.create_visitor_preregistration(a,si,p,gen_random_uuid(),'   ','meeting',t+interval '1 hour',t+interval '2 hours','UTC');raise exception 'Blank name accepted';exception when invalid_parameter_value then null;end;
 begin perform public.create_visitor_preregistration(a,si,p,gen_random_uuid(),'Synthetic','unknown',t+interval '1 hour',t+interval '2 hours','UTC');raise exception 'Unsupported purpose';exception when invalid_parameter_value then null;end;
 begin perform public.create_visitor_preregistration(a,si,p,gen_random_uuid(),'Synthetic','meeting',t+interval '2 hours',t+interval '1 hour','UTC');raise exception 'Reverse window';exception when invalid_parameter_value then null;end;
 begin perform public.create_visitor_preregistration(a,si,p,gen_random_uuid(),'Synthetic','meeting',t+interval '1 hour',t+interval '26 hours','UTC');raise exception 'Window exceeds limit';exception when invalid_parameter_value then null;end;
 begin perform public.create_visitor_preregistration(a,si,p,gen_random_uuid(),'Synthetic','meeting',t+interval '91 days',t+interval '91 days 1 hour','UTC');raise exception 'Horizon exceeded';exception when invalid_parameter_value then null;end;
 begin perform public.create_visitor_preregistration(a,si,p,gen_random_uuid(),'Synthetic','meeting',t,t+interval '1 hour','Invalid/Zone');raise exception 'Invalid zone';exception when invalid_parameter_value then null;end;
 begin perform public.create_visitor_preregistration(a,si,'93000000-0000-4000-8000-000000000692',gen_random_uuid(),'Synthetic','meeting',t,t+interval '1 hour','UTC');raise exception 'Wrong post';exception when insufficient_privilege then null;end;
 j:=public.create_visitor_preregistration(a,si,p,gen_random_uuid(),'Synthetic Active','delivery',t-interval '5 minutes',t+interval '2 hours','UTC');
 if (select count(*) from public.list_visitor_preregistrations(a,si,'planned',null))<>1 or (select count(*) from public.list_visitor_preregistrations(a,si,'active',null))<>1 then raise exception 'Window states incorrect';end if;
 if (select preregistration_id from public.list_visitor_preregistrations(a,si,'all',j) limit 1) is distinct from i then raise exception 'Cursor incorrect';end if;
 perform set_config('pre.i',i::text,true);perform set_config('pre.j',j::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000695',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;p uuid:=current_setting('visitors.post')::uuid;t timestamp:=clock_timestamp() at time zone 'UTC';
begin
 if (select count(*) from public.list_visitor_preregistrations(a,si,'all',null))<>2 then raise exception 'Supervisor cannot read assigned site';end if;
 begin perform public.create_visitor_preregistration(a,si,p,gen_random_uuid(),'Synthetic','meeting',t,t+interval '1 hour','UTC');raise exception 'Supervisor created';exception when insufficient_privilege then null;end;
 begin perform public.cancel_visitor_preregistration(a,si,current_setting('pre.i')::uuid);raise exception 'Supervisor cancelled';exception when insufficient_privilege then null;end;
 begin perform public.list_visitor_preregistrations(a,current_setting('visitors.other_site')::uuid,'all',null);raise exception 'Unassigned site read';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000693',true);
do $$ begin
 begin perform public.list_visitor_preregistrations(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'all',null);raise exception 'Guard read early preregistration';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000692',true);
do $$ begin
 begin perform public.list_visitor_preregistrations(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'all',null);raise exception 'Foreign tenant read';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000694',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;i uuid:=current_setting('pre.i')::uuid;
begin
 perform public.cancel_visitor_preregistration(a,si,i);perform public.cancel_visitor_preregistration(a,si,i);
 if (select count(*) from public.list_visitor_preregistrations(a,si,'cancelled',null))<>1 then raise exception 'Cancellation incorrect';end if;
end $$;
reset role;
insert into sv_private.visitor_preregistrations(organization_id,site_id,post_id,visitor_name,purpose,starts_at,ends_at,time_zone,created_by,request_id)
values(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('visitors.post')::uuid,'Historical synthetic','other',clock_timestamp()-interval '2 hours',clock_timestamp()-interval '1 hour','UTC','00000000-0000-4000-8000-000000000691',gen_random_uuid());
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000691',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;x uuid;
begin
 select preregistration_id into x from public.list_visitor_preregistrations(a,si,'expired',null);
 if x is null then raise exception 'Expired state missing';end if;
 begin perform public.cancel_visitor_preregistration(a,si,x);raise exception 'Expired preregistration cancelled';exception when object_not_in_prerequisite_state then null;end;
 update public.organization_modules set enabled=false where organization_id=a and module_key='preregistration';
 begin perform public.list_visitor_preregistrations(a,si,'all',null);raise exception 'Disabled module read';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;
begin
 if (select count(*) from sv_private.visitor_preregistrations where organization_id=a)<>3 or exists(select 1 from sv_private.visitor_visits where organization_id=a) then raise exception 'Preregistration fabricated admission or count';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='visitor_preregistration')<>3 then raise exception 'Wrong audit count';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='visitor_preregistration' and (details-'site_id'-'post_id')<>'{}'::jsonb) then raise exception 'Name leaked to audit';end if;
 begin update sv_private.visitor_preregistrations set visitor_name='Changed' where id=current_setting('pre.j')::uuid;raise exception 'Mutable identity';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.visitor_preregistrations where organization_id=a;raise exception 'Deleted history';exception when object_not_in_prerequisite_state then null;end;
 if has_table_privilege('authenticated','sv_private.visitor_preregistrations','SELECT,INSERT,UPDATE,DELETE') or has_table_privilege('service_role','sv_private.visitor_preregistrations','SELECT,INSERT,UPDATE,DELETE') or has_function_privilege('anon','public.list_visitor_preregistrations(uuid,uuid,text,uuid)','EXECUTE') or has_function_privilege('service_role','public.create_visitor_preregistration(uuid,uuid,uuid,uuid,text,text,timestamp,timestamp,text)','EXECUTE') then raise exception 'Unexpected grants';end if;
end $$;
rollback;
select 'F11.01 visitor preregistration checks passed' as result;
