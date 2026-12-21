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
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000793',true);
do $$ begin
 begin perform public.confirm_visitor_arrival(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,current_setting('vi.ref')::uuid,gen_random_uuid(),true);raise exception 'Unconfirmed shift accepted';exception when object_not_in_prerequisite_state then null;end;
end $$;
select public.submit_attendance_operation(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
do $$
declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.shift')::uuid;r uuid:=current_setting('vi.ref')::uuid;k uuid:=gen_random_uuid();v uuid;manual uuid;
begin
 begin perform public.confirm_visitor_arrival(a,s,r,k,false);raise exception 'Missing confirmation accepted';exception when invalid_parameter_value then null;end;
 if public.confirm_visitor_arrival(a,s,current_setting('vi.future')::uuid,k,true) is not null or public.confirm_visitor_arrival(a,s,current_setting('vi.other')::uuid,k,true) is not null or public.confirm_visitor_arrival(a,s,current_setting('vi.cancel')::uuid,k,true) is not null or public.confirm_visitor_arrival(a,s,gen_random_uuid(),k,true) is not null then raise exception 'Unavailable reference admitted';end if;
 begin perform public.confirm_visitor_arrival(a,current_setting('vi.other_shift')::uuid,r,k,true);raise exception 'Forged shift';exception when insufficient_privilege then null;end;
 manual:=public.register_visitor_entry(a,s,k,'Synthetic Active','meeting');
 begin perform public.confirm_visitor_arrival(a,s,r,k,true);raise exception 'Manual key reused';exception when invalid_parameter_value then null;end;
 k:=gen_random_uuid();v:=public.confirm_visitor_arrival(a,s,r,k,true);
 if v is null or public.confirm_visitor_arrival(a,s,r,k,true) is distinct from v then raise exception 'Arrival idempotency';end if;
 if public.confirm_visitor_arrival(a,s,r,gen_random_uuid(),true) is not null then raise exception 'Duplicate admission';end if;
 if public.resolve_visitor_invitation(a,s,r) is not null or (select count(*) from public.list_shift_visitor_invitations(a,s,0))<>1 then raise exception 'Consumed invitation still visible';end if;
 if not exists(select 1 from public.list_visitors_on_shift(a,s,0) where visit_id=v and visitor_name='Synthetic Active' and purpose='meeting') then raise exception 'Visit missing';end if;
 begin perform public.register_visitor_entry(a,s,k,'Synthetic Active','meeting');raise exception 'Arrival key reused manually';exception when invalid_parameter_value then null;end;
 perform public.register_visitor_exit(a,s,v,gen_random_uuid());
 if public.confirm_visitor_arrival(a,s,r,gen_random_uuid(),true) is not null then raise exception 'Reentry allowed';end if;
 perform set_config('vi.visit',v::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000791',true);
do $$
declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;i uuid:=current_setting('vi.i')::uuid;
begin
 if public.get_visitor_invitation_history(a,si,i)->>'state' is distinct from 'arrived' or not exists(select 1 from public.list_visitor_preregistrations(a,si,'arrived',null) where preregistration_id=i) then raise exception 'Arrival status missing';end if;
 begin perform public.cancel_visitor_preregistration(a,si,i);raise exception 'Cancelled arrival';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.revoke_visitor_invitation(a,si,i,current_setting('vi.inv')::uuid);raise exception 'Revoked arrival';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.issue_visitor_invitation(a,si,i,gen_random_uuid());raise exception 'Reissued arrival';exception when object_not_in_prerequisite_state then null;end;
 update public.organization_modules set enabled=false where organization_id=a and module_key='preregistration';
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000793',true);
do $$ begin
 begin perform public.confirm_visitor_arrival(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,current_setting('vi.ref')::uuid,gen_random_uuid(),true);raise exception 'Disabled module arrival';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$
declare a uuid:=current_setting('visitors.a')::uuid;i uuid:=current_setting('vi.i')::uuid;v uuid:=current_setting('vi.visit')::uuid;
begin
 if (select count(*) from sv_private.visitor_visits where preregistration_id=i)<>1 or not exists(select 1 from sv_private.visitor_visits where id=v and exited_at is not null and invitation_id=current_setting('vi.inv')::uuid) or not exists(select 1 from sv_private.visitor_preregistrations where id=i and arrival_visit_id=v) then raise exception 'Invalid linked receipt';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_id=v::text and details->>'event'='preregistered_entry')<>1 or exists(select 1 from sv_private.audit_events where entity_id=v::text and details::text like '%'||current_setting('vi.ref')||'%') then raise exception 'Bad arrival audit';end if;
 begin update sv_private.visitor_visits set invitation_id=null where id=v;raise exception 'Link mutable';exception when object_not_in_prerequisite_state then null;end;
 if has_function_privilege('anon','public.confirm_visitor_arrival(uuid,uuid,uuid,uuid,boolean)','EXECUTE') or has_function_privilege('service_role','public.confirm_visitor_arrival(uuid,uuid,uuid,uuid,boolean)','EXECUTE') then raise exception 'Unexpected grants';end if;
end $$;
rollback;
select 'F11.03 visitor arrival checks passed' as result;
