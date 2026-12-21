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

do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;i uuid:=current_setting('vi.i')::uuid;receipt jsonb;
begin
 perform public.revoke_visitor_invitation(a,si,i,current_setting('vi.inv')::uuid);
 receipt:=public.issue_visitor_invitation(a,si,i,gen_random_uuid());
 perform set_config('vi.reissued',receipt->>'reference',true);
 perform set_config('vi.reissued_id',receipt->>'invitation_id',true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000793',true);
select public.submit_attendance_operation(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.shift')::uuid;r uuid:=current_setting('vi.reissued')::uuid;k uuid:=gen_random_uuid();v uuid;
begin
 if public.resolve_visitor_invitation(a,s,current_setting('vi.ref')::uuid) is not null or public.confirm_visitor_arrival(a,s,current_setting('vi.ref')::uuid,k,true) is not null then raise exception 'Old reference accepted';end if;
 begin
  v:=public.confirm_visitor_arrival(a,s,r,k,true);
  if v is null then raise exception 'Expected arrival';end if;
  raise exception 'Force transaction rollback' using errcode='P1111';
 exception when sqlstate 'P1111' then null;end;
 if public.resolve_visitor_invitation(a,s,r) is null or exists(select 1 from public.list_visitors_on_shift(a,s,0) where visitor_name='Synthetic Active') then raise exception 'Rollback left consumed reference or visit';end if;
 perform set_config('vi.request',k::text,true);
end $$;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;
begin
 if exists(select 1 from sv_private.visitor_preregistrations where id=current_setting('vi.i')::uuid and arrival_visit_id is not null) or exists(select 1 from sv_private.audit_events where organization_id=a and details->>'event'='preregistered_entry') then raise exception 'Rollback left a marker or audit';end if;
 begin
  insert into sv_private.visitor_visits(organization_id,site_id,post_id,visitor_name,purpose,entry_shift_id,entry_user_id,entry_request,preregistration_id,invitation_id)
  values(a,current_setting('visitors.site')::uuid,current_setting('visitors.post')::uuid,'Synthetic Active','meeting',current_setting('vi.shift')::uuid,'00000000-0000-4000-8000-000000000793',gen_random_uuid(),current_setting('vi.i')::uuid,current_setting('vi.reissued_id')::uuid);
  set constraints all immediate;
  raise exception 'Orphan arrival allowed';
 exception when foreign_key_violation then null;end;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000793',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.shift')::uuid;r uuid:=current_setting('vi.reissued')::uuid;k uuid:=current_setting('vi.request')::uuid;v uuid;
begin
 v:=public.confirm_visitor_arrival(a,s,r,k,true);
 if v is null or public.confirm_visitor_arrival(a,s,r,k,true) is distinct from v or public.confirm_visitor_arrival(a,s,r,gen_random_uuid(),true) is not null then raise exception 'Retry or double arrival contract';end if;
 perform public.register_visitor_exit(a,s,v,gen_random_uuid());
 perform set_config('vi.visit',v::text,true);
end $$;
set constraints all immediate;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000791',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;f date:=(clock_timestamp() at time zone 'UTC')::date-1;u date:=f+3;r jsonb;
begin
 r:=public.export_visitor_preregistrations(a,si,f,u,null,'departed');
 if r->'summary'->>'matching'<>'1' or r->'rows'->0->>'visit_id'<>current_setting('vi.visit') or r->'rows'->0->>'state'<>'departed' or r::text like '%visitor_name%' or r::text like '%'||current_setting('vi.reissued')||'%' then raise exception 'Export not linked or leaked';end if;
 if public.get_visitor_invitation_history(a,si,current_setting('vi.i')::uuid)->>'state'<>'arrived' then raise exception 'Arrival history missing';end if;
end $$;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;v uuid:=current_setting('vi.visit')::uuid;
begin
 if not exists(select 1 from sv_private.visitor_visits x join sv_private.visitor_preregistrations r on r.id=x.preregistration_id and r.arrival_visit_id=x.id where x.id=v and x.exited_at is not null) then raise exception 'Missing reciprocal linkage';end if;
 begin update sv_private.visitor_visits set exit_shift_id=null,exit_user_id=null,exit_request=null,exited_at=null where id=v;raise exception 'Departure reopened';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.visitor_visits where id=v;raise exception 'Arrival deleted';exception when object_not_in_prerequisite_state then null;end;
 if (select count(*) from sv_private.audit_events where organization_id=a and details->>'event'='preregistered_entry')<>1 or (select count(*) from sv_private.audit_events where organization_id=a and details->>'event'='exit')<>1 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='visitor_preregistration_report')<>1 then raise exception 'Non-atomic audit';end if;
end $$;
rollback;
select 'F11.05 end-to-end rollback, receipt and export checks passed' as result;
