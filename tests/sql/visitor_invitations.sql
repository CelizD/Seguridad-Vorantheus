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
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.shift')::uuid;r uuid:=current_setting('vi.ref')::uuid;d jsonb;
begin
 begin perform public.resolve_visitor_invitation(a,s,r);raise exception 'Unconfirmed shift accepted';exception when insufficient_privilege then null;end;
end $$;
select public.submit_attendance_operation(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.shift')::uuid;r uuid:=current_setting('vi.ref')::uuid;d jsonb;
begin
 if (select count(*) from public.list_shift_visitor_invitations(a,s,0))<>2 then raise exception 'Wrong current shift agenda';end if;
 d:=public.resolve_visitor_invitation(a,s,r);
 if d->>'preregistration_id' is distinct from current_setting('vi.i') or d->>'invitation_id' is distinct from current_setting('vi.inv') then raise exception 'Lookup wrong visitor';end if;
 if public.resolve_visitor_invitation(a,s,current_setting('vi.future')::uuid) is not null or public.resolve_visitor_invitation(a,s,current_setting('vi.other')::uuid) is not null or public.resolve_visitor_invitation(a,s,current_setting('vi.cancel')::uuid) is not null or public.resolve_visitor_invitation(a,s,gen_random_uuid()) is not null then raise exception 'Unavailable reference leaked';end if;
 if d::text like '%'||r::text||'%' or d::text like '%reference_hash%' then raise exception 'Lookup echoed reference';end if;
 begin perform public.resolve_visitor_invitation(a,current_setting('vi.other_shift')::uuid,r);raise exception 'Other shift accepted';exception when insufficient_privilege then null;end;
 begin perform public.get_visitor_invitation_history(a,current_setting('visitors.site')::uuid,current_setting('vi.i')::uuid);raise exception 'Guard read manager history';exception when insufficient_privilege then null;end;
 begin perform public.issue_visitor_invitation(a,current_setting('visitors.site')::uuid,current_setting('vi.i')::uuid,gen_random_uuid());raise exception 'Guard issued';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000794',true);
select public.submit_attendance_operation(current_setting('visitors.a')::uuid,current_setting('vi.other_shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.other_shift')::uuid;
begin
 if public.resolve_visitor_invitation(a,s,current_setting('vi.ref')::uuid) is not null or public.resolve_visitor_invitation(a,s,current_setting('vi.other')::uuid) is null or (select count(*) from public.list_shift_visitor_invitations(a,s,0))<>1 then raise exception 'Post isolation failed';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000795',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;i uuid:=current_setting('vi.i')::uuid;
begin
 if jsonb_array_length(public.get_visitor_invitation_history(a,si,i)->'invitations')<>1 then raise exception 'Supervisor cannot read metadata';end if;
 begin perform public.revoke_visitor_invitation(a,si,i,current_setting('vi.inv')::uuid);raise exception 'Supervisor revoked';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000792',true);
do $$ begin
 begin perform public.get_visitor_invitation_history(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('vi.i')::uuid);raise exception 'Foreign tenant history';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000791',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;i uuid:=current_setting('vi.i')::uuid;rec jsonb;
begin
 perform public.revoke_visitor_invitation(a,si,i,current_setting('vi.inv')::uuid);perform public.revoke_visitor_invitation(a,si,i,current_setting('vi.inv')::uuid);
 rec:=public.issue_visitor_invitation(a,si,i,gen_random_uuid());
 perform set_config('vi.new',rec->>'reference',true);perform set_config('vi.new_inv',rec->>'invitation_id',true);
 if rec->>'reference'=current_setting('vi.ref') then raise exception 'Reference reused';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000793',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.shift')::uuid;
begin
 if public.resolve_visitor_invitation(a,s,current_setting('vi.ref')::uuid) is not null or public.resolve_visitor_invitation(a,s,current_setting('vi.new')::uuid) is null then raise exception 'Revocation or reissue failed';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000791',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;i uuid:=current_setting('vi.i')::uuid;id uuid:=current_setting('vi.new_inv')::uuid;n integer;
begin
 for n in 3..10 loop
  perform public.revoke_visitor_invitation(a,si,i,id);id:=(public.issue_visitor_invitation(a,si,i,gen_random_uuid())->>'invitation_id')::uuid;
 end loop;
 perform public.revoke_visitor_invitation(a,si,i,id);
 begin perform public.issue_visitor_invitation(a,si,i,gen_random_uuid());raise exception 'Quota exceeded';exception when object_not_in_prerequisite_state then null;end;
 update public.organization_modules set enabled=false where organization_id=a and module_key='preregistration';
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000793',true);
do $$ begin
 begin perform public.list_shift_visitor_invitations(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,0);raise exception 'Disabled module list';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;i uuid:=current_setting('vi.i')::uuid;
begin
 if (select count(*) from sv_private.visitor_invitations where preregistration_id=i)<>10 or exists(select 1 from sv_private.visitor_invitations where preregistration_id=i and revoked_at is null) then raise exception 'Quota or revocation state';end if;
 if not exists(select 1 from sv_private.visitor_invitations where id=current_setting('vi.inv')::uuid and reference_hash=sha256(convert_to(current_setting('vi.ref'),'UTF8'))) then raise exception 'Hash incorrect';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='visitor_invitation' and (details-'site_id'-'preregistration_id')<>'{}'::jsonb) or exists(select 1 from sv_private.visitor_visits where organization_id=a) then raise exception 'Secret leak or fabricated entry';end if;
 begin update sv_private.visitor_invitations set reference_hash=sha256('changed'::bytea) where id=current_setting('vi.inv')::uuid;raise exception 'Hash mutable';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.visitor_invitations where preregistration_id=i;raise exception 'Deleted invitation';exception when object_not_in_prerequisite_state then null;end;
 if has_table_privilege('authenticated','sv_private.visitor_invitations','SELECT,INSERT,UPDATE,DELETE') or has_table_privilege('service_role','sv_private.visitor_invitations','SELECT,INSERT,UPDATE,DELETE') or has_function_privilege('anon','public.resolve_visitor_invitation(uuid,uuid,uuid)','EXECUTE') or has_function_privilege('service_role','public.issue_visitor_invitation(uuid,uuid,uuid,uuid)','EXECUTE') then raise exception 'Unexpected grants';end if;
end $$;
rollback;
select 'F11.02 visitor invitation checks passed' as result;
