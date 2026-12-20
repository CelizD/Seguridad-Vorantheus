\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000201','instructions-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000202','instructions-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000203','instructions-guard-a@example.test',now()),
('00000000-0000-4000-8000-000000000204','instructions-guard-b@example.test',now()),
('00000000-0000-4000-8000-000000000205','instructions-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000000206','instructions-other-site@example.test',now()),
('00000000-0000-4000-8000-000000000207','instructions-admin@example.test',now());
set local role service_role;
select set_config('ins.a',public.provision_organization('90000000-0000-4000-8000-000000000201','Instructions A','00000000-0000-4000-8000-000000000201')::text,true);
select set_config('ins.b',public.provision_organization('90000000-0000-4000-8000-000000000202','Instructions B','00000000-0000-4000-8000-000000000202')::text,true);
reset role;
select set_config('ins.site1','92000000-0000-4000-8000-000000000201',true);
select set_config('ins.site2','92000000-0000-4000-8000-000000000202',true);
select set_config('ins.siteb','92000000-0000-4000-8000-000000000203',true);
select set_config('ins.post1','93000000-0000-4000-8000-000000000201',true);
select set_config('ins.post2','93000000-0000-4000-8000-000000000202',true);
select set_config('ins.post3','93000000-0000-4000-8000-000000000203',true);
select set_config('ins.general','97000000-0000-4000-8000-000000000201',true);
select set_config('ins.targeted','97000000-0000-4000-8000-000000000202',true);
select set_config('ins.other','97000000-0000-4000-8000-000000000203',true);
select set_config('ins.general2','97000000-0000-4000-8000-000000000204',true);
select set_config('ins.targeted2','97000000-0000-4000-8000-000000000205',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('ins.a')::uuid,'00000000-0000-4000-8000-000000000203','guard'),
(current_setting('ins.a')::uuid,'00000000-0000-4000-8000-000000000204','guard'),
(current_setting('ins.a')::uuid,'00000000-0000-4000-8000-000000000205','supervisor'),
(current_setting('ins.a')::uuid,'00000000-0000-4000-8000-000000000206','guard'),
(current_setting('ins.a')::uuid,'00000000-0000-4000-8000-000000000207','admin');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000201',current_setting('ins.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000202',current_setting('ins.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('ins.site1')::uuid,current_setting('ins.a')::uuid,'91000000-0000-4000-8000-000000000201','Site A1'),
(current_setting('ins.site2')::uuid,current_setting('ins.a')::uuid,'91000000-0000-4000-8000-000000000201','Site A2'),
(current_setting('ins.siteb')::uuid,current_setting('ins.b')::uuid,'91000000-0000-4000-8000-000000000202','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('ins.post1')::uuid,current_setting('ins.a')::uuid,current_setting('ins.site1')::uuid,'Post A1-1'),
(current_setting('ins.post2')::uuid,current_setting('ins.a')::uuid,current_setting('ins.site1')::uuid,'Post A1-2'),
(current_setting('ins.post3')::uuid,current_setting('ins.a')::uuid,current_setting('ins.site2')::uuid,'Post A2-1');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('ins.a')::uuid,current_setting('ins.site1')::uuid,'00000000-0000-4000-8000-000000000203'),
(current_setting('ins.a')::uuid,current_setting('ins.site1')::uuid,'00000000-0000-4000-8000-000000000204'),
(current_setting('ins.a')::uuid,current_setting('ins.site1')::uuid,'00000000-0000-4000-8000-000000000205'),
(current_setting('ins.a')::uuid,current_setting('ins.site2')::uuid,'00000000-0000-4000-8000-000000000206');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000201',true);
do $$
declare a uuid:=current_setting('ins.a')::uuid;s1 uuid:=current_setting('ins.site1')::uuid;s2 uuid:=current_setting('ins.site2')::uuid;p1 uuid:=current_setting('ins.post1')::uuid;p2 uuid:=current_setting('ins.post2')::uuid;p3 uuid:=current_setting('ins.post3')::uuid;
 g1 uuid:='00000000-0000-4000-8000-000000000203';g2 uuid:='00000000-0000-4000-8000-000000000204';sup uuid:='00000000-0000-4000-8000-000000000205';g3 uuid:='00000000-0000-4000-8000-000000000206';
 general uuid:=current_setting('ins.general')::uuid;target uuid:=current_setting('ins.targeted')::uuid;other uuid:=current_setting('ins.other')::uuid;
begin
 perform public.upsert_personnel_profile(a,g1,'INS-1','Guard One');perform public.set_personnel_post(a,g1,p1,true);
 perform public.upsert_personnel_profile(a,g2,'INS-2','Guard Two');perform public.set_personnel_post(a,g2,p2,true);
 perform public.upsert_personnel_profile(a,sup,'INS-3','Supervisor One');
 perform public.upsert_personnel_profile(a,g3,'INS-4','Guard Elsewhere');perform public.set_personnel_post(a,g3,p3,true);
 if public.publish_instruction(a,s1,null,null,null,null,general,'Site instruction',E'First line\nSYNTHETIC_PRIVATE_BODY','normal') is distinct from general then raise exception 'Initial publication';end if;
 if public.publish_instruction(a,s1,null,null,null,null,general,'Site instruction',E'First line\nSYNTHETIC_PRIVATE_BODY','normal') is distinct from general then raise exception 'Duplicate publication';end if;
 begin perform public.publish_instruction(a,s1,null,null,null,null,general,'Changed payload','Other','normal');raise exception 'Mutable publication request';exception when invalid_parameter_value then null;end;
 perform public.publish_instruction(a,s1,p1,null,null,null,target,'Post instruction','Review assigned instructions','urgent');
 perform public.publish_instruction(a,s2,null,null,null,null,other,'Other site','Not visible to Site A1','normal');
 begin perform public.publish_instruction(a,s1,p3,null,null,null,gen_random_uuid(),'Invalid post','Invalid','normal');raise exception 'Foreign post accepted';exception when invalid_parameter_value then null;end;
 begin perform public.publish_instruction(a,current_setting('ins.siteb')::uuid,null,null,null,null,gen_random_uuid(),'Cross site','Invalid','normal');raise exception 'Cross tenant site accepted';exception when invalid_parameter_value then null;end;
 begin perform public.publish_instruction(a,s1,null,null,null,null,gen_random_uuid(),'Empty',E'\t\n','normal');raise exception 'Whitespace-only body';exception when invalid_parameter_value then null;end;
 begin perform public.publish_instruction(a,s1,null,null,null,null,gen_random_uuid(),'Too long',repeat('x',4001),'normal');raise exception 'Oversize body accepted';exception when invalid_parameter_value then null;end;
 begin perform public.publish_instruction(a,s1,null,null,null,null,gen_random_uuid(),'Invalid priority','Body','critical');raise exception 'Invalid priority accepted';exception when invalid_parameter_value then null;end;
 if (select current_expected from public.list_instructions(a,s1,'active',0) where instruction_id=general) is distinct from 3::bigint or (select current_expected from public.list_instructions(a,s1,'all',0) where instruction_id=target) is distinct from 1::bigint then raise exception 'Audience incorrect';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000203',true);
do $$
declare a uuid:=current_setting('ins.a')::uuid;general uuid:=current_setting('ins.general')::uuid;target uuid:=current_setting('ins.targeted')::uuid;other uuid:=current_setting('ins.other')::uuid;j jsonb;
begin
 if (select count(*) from public.list_my_instructions(a,0))<>2 or (select instruction_id from public.list_my_instructions(a,0) limit 1) is distinct from target then raise exception 'Assigned urgent ordering';end if;
 j:=public.acknowledge_instruction(a,target,target);
 if j->>'user_id' is distinct from auth.uid()::text or j->>'revision_id' is distinct from target::text or public.acknowledge_instruction(a,target,target) is distinct from j then raise exception 'Receipt identity or replay';end if;
 perform set_config('ins.target_receipt',j::text,true);
 j:=public.acknowledge_instruction(a,general,general);perform set_config('ins.general_receipt',j::text,true);
 begin perform public.acknowledge_instruction(a,other,other);raise exception 'Read other site';exception when insufficient_privilege then null;end;
 begin perform public.publish_instruction(a,current_setting('ins.site1')::uuid,null,null,null,null,gen_random_uuid(),'Guard publish','Body','normal');raise exception 'Guard publish';exception when insufficient_privilege then null;end;
 begin perform public.list_instructions(a,current_setting('ins.site1')::uuid,'all',0);raise exception 'Guard team list';exception when insufficient_privilege then null;end;
 begin perform 1 from sv_private.instruction_receipts;raise exception 'Direct receipt access';exception when insufficient_privilege then null;end;
 if public.get_instruction(a,target,null) is not null then raise exception 'Guard team detail';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000204',true);
do $$
declare a uuid:=current_setting('ins.a')::uuid;target uuid:=current_setting('ins.targeted')::uuid;
begin
 if (select count(*) from public.list_my_instructions(a,0))<>1 then raise exception 'Post-specific data leakage';end if;
 begin perform public.acknowledge_instruction(a,target,target);raise exception 'Ack different post';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000205',true);
do $$
declare a uuid:=current_setting('ins.a')::uuid;target uuid:=current_setting('ins.targeted')::uuid;
begin
 if public.get_instruction(a,target,null)->>'title' is distinct from 'Post instruction' or (select count(*) from public.list_instruction_receipts(a,target,target,0))<>1 then raise exception 'Supervisor assigned read';end if;
 if public.get_instruction(a,current_setting('ins.other')::uuid,null) is not null then raise exception 'Supervisor other site';end if;
 begin perform public.list_instruction_versions(a,current_setting('ins.other')::uuid,0);raise exception 'Supervisor foreign versions';exception when insufficient_privilege then null;end;
 begin perform public.archive_instruction(a,target,target);raise exception 'Supervisor archive';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000207',true);
do $$
declare a uuid:=current_setting('ins.a')::uuid;s1 uuid:=current_setting('ins.site1')::uuid;general uuid:=current_setting('ins.general')::uuid;v2 uuid:=current_setting('ins.general2')::uuid;target uuid:=current_setting('ins.targeted')::uuid;
begin
 perform public.publish_instruction(a,s1,null,general,general,true,v2,'Updated site instruction','Updated synthetic body','urgent');
 if public.publish_instruction(a,s1,null,general,general,true,v2,'Updated site instruction','Updated synthetic body','urgent') is distinct from general then raise exception 'Revision retry';end if;
 begin perform public.publish_instruction(a,s1,null,general,general,false,v2,'Updated site instruction','Updated synthetic body','urgent');raise exception 'Mutated state on retry';exception when invalid_parameter_value then null;end;
 if public.get_instruction(a,general,general)->>'body' is distinct from E'First line\nSYNTHETIC_PRIVATE_BODY' or public.get_instruction(a,general,null)->>'version' is distinct from '2' or public.get_instruction(a,general,null)->>'total_read' is distinct from '0' then raise exception 'Revision or historical receipt changed';end if;
 if (select count(*) from public.list_instruction_versions(a,general,0))<>2 then raise exception 'History';end if;
 begin perform public.publish_instruction(a,s1,null,general,general,true,gen_random_uuid(),'Stale version','Body','normal');raise exception 'Old version overwrite';exception when serialization_failure then null;end;
 perform public.archive_instruction(a,target,target);
 perform public.archive_instruction(a,target,target);
 if (select count(*) from public.list_instructions(a,s1,'archived',0))<>1 then raise exception 'Archived filter';end if;
 begin perform public.publish_instruction(a,s1,current_setting('ins.post1')::uuid,target,target,true,gen_random_uuid(),'Stale before archive','Body','normal');raise exception 'Stale active state';exception when serialization_failure then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000204',true);
do $$
declare a uuid:=current_setting('ins.a')::uuid;general uuid:=current_setting('ins.general')::uuid;
begin
 begin perform public.acknowledge_instruction(a,general,general);raise exception 'New receipt for historical revision';exception when serialization_failure then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000203',true);
do $$
declare a uuid:=current_setting('ins.a')::uuid;general uuid:=current_setting('ins.general')::uuid;v2 uuid:=current_setting('ins.general2')::uuid;target uuid:=current_setting('ins.targeted')::uuid;
begin
 if (select count(*) from public.list_my_instructions(a,0))<>1 or (select acknowledged_at from public.list_my_instructions(a,0) where instruction_id=general) is not null then raise exception 'Archive/new revision presentation';end if;
 if public.acknowledge_instruction(a,target,target) is distinct from current_setting('ins.target_receipt')::jsonb or public.acknowledge_instruction(a,general,general) is distinct from current_setting('ins.general_receipt')::jsonb then raise exception 'Historical replay changed';end if;
 perform public.acknowledge_instruction(a,general,v2);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000201',true);
do $$
declare a uuid:=current_setting('ins.a')::uuid;s1 uuid:=current_setting('ins.site1')::uuid;target uuid:=current_setting('ins.targeted')::uuid;v2 uuid:=current_setting('ins.targeted2')::uuid;g1 uuid:='00000000-0000-4000-8000-000000000203';p1 uuid:=current_setting('ins.post1')::uuid;
begin
 perform public.publish_instruction(a,s1,p1,target,target,false,v2,'Restored instructions','New required reading','normal');
 if public.get_instruction(a,target,null)->>'active' is distinct from 'true' or public.get_instruction(a,target,null)->>'current_read' is distinct from '0' then raise exception 'Restoration must require new read';end if;
 perform public.set_personnel_post(a,g1,p1,false);
 if public.get_instruction(a,target,target)->>'current_expected' is distinct from '0' or public.get_instruction(a,target,target)->>'total_read' is distinct from '1' or not exists(select 1 from public.list_instruction_receipts(a,target,target,0) where user_id=g1 and not current_recipient and acknowledged_at is not null) then raise exception 'Historical receipt lost after transfer';end if;
 for i in 1..23 loop perform public.publish_instruction(a,s1,null,null,null,null,gen_random_uuid(),'Paged '||i,'Synthetic text','normal');end loop;
 if (select count(*) from public.list_instructions(a,s1,'all',0))<>21 or (select count(*) from public.list_instructions(a,s1,'all',20))<>5 then raise exception 'Pagination';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000203',true);
do $$
declare a uuid:=current_setting('ins.a')::uuid;target uuid:=current_setting('ins.targeted')::uuid;
begin
 if exists(select 1 from public.list_my_instructions(a,0) where instruction_id=target) then raise exception 'Withdrawn post visible';end if;
 begin perform public.acknowledge_instruction(a,target,target);raise exception 'Replay after assignment withdrawn';exception when insufficient_privilege then null;end;
 if (select count(*) from public.list_my_instructions(a,0))<>21 or (select count(*) from public.list_my_instructions(a,20))<>4 then raise exception 'Own pagination';end if;
end $$;
reset role;
update public.organization_members set status='suspended' where organization_id=current_setting('ins.a')::uuid and user_id='00000000-0000-4000-8000-000000000204';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000204',true);
do $$ begin
 begin perform public.list_my_instructions(current_setting('ins.a')::uuid,0);raise exception 'Suspended operator visible';exception when insufficient_privilege then null;end;
 begin perform public.acknowledge_instruction(current_setting('ins.a')::uuid,current_setting('ins.general')::uuid,current_setting('ins.general2')::uuid);raise exception 'Suspended receipt';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000202',true);
do $$
declare b uuid:=current_setting('ins.b')::uuid;a uuid:=current_setting('ins.a')::uuid;target uuid:=current_setting('ins.targeted')::uuid;
begin
 if public.get_instruction(b,target,null) is not null or public.get_instruction(a,target,null) is not null then raise exception 'Cross tenant body';end if;
 begin perform public.list_instruction_receipts(b,target,target,0);raise exception 'Cross tenant receipts';exception when insufficient_privilege then null;end;
 begin perform public.publish_instruction(a,current_setting('ins.site1')::uuid,null,null,null,null,gen_random_uuid(),'Cross org','Body','normal');raise exception 'Cross organization publish';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$
begin
 if (select count(*) from sv_private.instruction_receipts where organization_id=current_setting('ins.a')::uuid)<>3 then raise exception 'Receipt duplicate or missing';end if;
 if (select count(*) from sv_private.audit_events where organization_id=current_setting('ins.a')::uuid and entity_type='instruction_receipts')<>3 then raise exception 'Receipt audit not idempotent';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=current_setting('ins.a')::uuid and entity_type in ('instruction_revisions','instruction_receipts','operational_instructions') and (details ?| array['title','body','display_name','employee_number'] or details::text like '%SYNTHETIC_PRIVATE_BODY%')) then raise exception 'Sensitive content in audit';end if;
end $$;
set local role anon;
do $$ begin
 begin perform public.list_my_instructions(current_setting('ins.a')::uuid,0);raise exception 'Anon access';exception when insufficient_privilege then null;end;
end $$;
reset role;
rollback;
