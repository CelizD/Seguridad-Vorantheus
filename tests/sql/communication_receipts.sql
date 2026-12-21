\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000991','receipt-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000992','receipt-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000993','receipt-guard@example.test',now()),
('00000000-0000-4000-8000-000000000994','receipt-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000995','receipt-supervisor@example.test',now());
set local role service_role;
select set_config('visitors.a',public.provision_organization('90000000-0000-4000-8000-000000000991','Receipts A','00000000-0000-4000-8000-000000000991')::text,true);
select set_config('visitors.b',public.provision_organization('90000000-0000-4000-8000-000000000992','Receipts B','00000000-0000-4000-8000-000000000992')::text,true);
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
update public.organization_modules set enabled=true where organization_id=current_setting('visitors.a')::uuid and module_key='communication';
select set_config('read.ops',public.create_communication_channel(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,gen_random_uuid(),'OPS','operations')::text,true);
select set_config('read.news',public.create_communication_channel(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,gen_random_uuid(),'NEWS','announcements')::text,true);
select set_config('read.cap',public.create_communication_channel(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,gen_random_uuid(),'CAP','operations')::text,true);
select set_config('read.other',public.create_communication_channel(current_setting('visitors.a')::uuid,current_setting('visitors.other_site')::uuid,gen_random_uuid(),'OTHER','operations')::text,true);
select set_config('read.notice',public.post_communication_message(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('read.news')::uuid,gen_random_uuid(),'Synthetic notice')->>'message_id',true);
select set_config('read.otherid',public.post_communication_message(current_setting('visitors.a')::uuid,current_setting('visitors.other_site')::uuid,current_setting('read.other')::uuid,gen_random_uuid(),'Other site')->>'message_id',true);
do $$ begin
 for i in 1..102 loop perform public.post_communication_message(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('read.cap')::uuid,gen_random_uuid(),'Synthetic cap '||i);end loop;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000992',true);
update public.organization_modules set enabled=true where organization_id=current_setting('visitors.b')::uuid and module_key='communication';
select set_config('read.foreign',public.create_communication_channel(current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,gen_random_uuid(),'NEWS','announcements')::text,true);
select set_config('read.foreignid',public.post_communication_message(current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,current_setting('read.foreign')::uuid,gen_random_uuid(),'Foreign notice')->>'message_id',true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000994',true);
select set_config('read.second',public.post_communication_message(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('read.ops')::uuid,gen_random_uuid(),'Second guard')->>'message_id',true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
select set_config('read.own',public.post_communication_message(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('read.ops')::uuid,gen_random_uuid(),'Own')->>'message_id',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid:=current_setting('read.news')::uuid;m uuid:=current_setting('read.notice')::uuid;q jsonb;r jsonb;
begin
 if (select pending_count from public.list_communication_inbox(a,s,null) where channel_id=c) is distinct from 1 then raise exception 'Incorrect news pending';end if;
 if (select pending_count from public.list_communication_inbox(a,s,null) where channel_id=current_setting('read.ops')::uuid) is distinct from 1 then raise exception 'Own message pending';end if;
 if (select pending_count from public.list_communication_inbox(a,s,null) where channel_id=current_setting('read.cap')::uuid) is distinct from 101 then raise exception 'Pending cap missing';end if;
 q:=public.read_communication_inbox_thread(a,s,c,null);
 if q->>'can_post' is distinct from 'false' or q->'messages'->0->>'acknowledged_at' is not null or q->'messages'->0->>'acknowledgment_count' is not null then raise exception 'Read or counts inferred';end if;
 if (select pending_count from public.list_communication_inbox(a,s,null) where channel_id=c) is distinct from 1 then raise exception 'Opening marked read';end if;
 begin perform public.acknowledge_communication_read(a,s,c,m,false);raise exception 'Unconfirmed acknowledgment';exception when invalid_parameter_value then null;end;
 begin perform public.acknowledge_communication_read(a,s,current_setting('read.ops')::uuid,current_setting('read.own')::uuid,true);raise exception 'Self acknowledgment';exception when insufficient_privilege then null;end;
 begin perform public.acknowledge_communication_read(a,s,c,current_setting('read.second')::uuid,true);raise exception 'Wrong channel message';exception when insufficient_privilege then null;end;
 begin perform public.acknowledge_communication_read(a,s,c,current_setting('read.otherid')::uuid,true);raise exception 'Other site message';exception when insufficient_privilege then null;end;
 begin perform public.acknowledge_communication_read(a,s,c,current_setting('read.foreignid')::uuid,true);raise exception 'Foreign message';exception when insufficient_privilege then null;end;
 begin perform public.acknowledge_communication_read(current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,current_setting('read.foreign')::uuid,current_setting('read.foreignid')::uuid,true);raise exception 'Cross tenant';exception when insufficient_privilege then null;end;
 begin perform public.list_communication_inbox(a,current_setting('visitors.other_site')::uuid,null);raise exception 'Cross site inbox';exception when insufficient_privilege then null;end;
 begin perform public.read_communication_inbox_thread(a,current_setting('visitors.other_site')::uuid,current_setting('read.other')::uuid,null);raise exception 'Cross site thread';exception when insufficient_privilege then null;end;
 begin 
  r:=public.acknowledge_communication_read(a,s,c,m,true);
  if r->>'message_id' is distinct from m::text or r->>'acknowledged_at' is null then raise exception 'Invalid receipt';end if;
  raise exception 'Force rollback' using errcode='P1430';
 exception when sqlstate 'P1430' then null;end;
end $$;
reset role;
do $$ begin
 if exists(select 1 from sv_private.communication_read_receipts) or exists(select 1 from sv_private.audit_events where entity_type='communication_read_receipt') then raise exception 'Rollback left receipt or audit';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid:=current_setting('read.news')::uuid;m uuid:=current_setting('read.notice')::uuid;q jsonb;r jsonb;
begin
 r:=public.acknowledge_communication_read(a,s,c,m,true);
 if r is distinct from public.acknowledge_communication_read(a,s,c,m,true) or (r-array['message_id','acknowledged_at'])<>'{}'::jsonb then raise exception 'Non-idempotent acknowledgment';end if;
 q:=public.read_communication_inbox_thread(a,s,c,null);
 if q->'messages'->0->>'acknowledged_at' is distinct from r->>'acknowledged_at' or q->'messages'->0->>'acknowledgment_count' is not null
 or (q->'messages'->0)-array['message_id','body','sender_role','sent_at','mine','acknowledged_at','acknowledgment_count']<>'{}'::jsonb then raise exception 'Receipt projection incorrect';end if;
 if (select pending_count from public.list_communication_inbox(a,s,null) where channel_id=c) is distinct from 0 then raise exception 'Acknowledged still pending';end if;
 perform public.acknowledge_communication_read(a,s,current_setting('read.ops')::uuid,current_setting('read.second')::uuid,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000995',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid:=current_setting('read.news')::uuid;m uuid:=current_setting('read.notice')::uuid;q jsonb;
begin
 q:=public.read_communication_inbox_thread(a,s,c,null);
 if q->'messages'->0->>'acknowledged_at' is not null or q->'messages'->0->>'acknowledgment_count' is not null then raise exception 'Other reader leaked';end if;
 perform public.acknowledge_communication_read(a,s,c,m,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000994',true);
do $$ declare q jsonb;
begin
 q:=public.read_communication_inbox_thread(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('read.ops')::uuid,null)->'messages';
 if not exists(select 1 from jsonb_array_elements(q) x where x->>'message_id'=current_setting('read.second') and x->>'acknowledgment_count'='1' and x->>'acknowledged_at' is null)
 or not exists(select 1 from jsonb_array_elements(q) x where x->>'message_id'=current_setting('read.own') and x->>'acknowledgment_count' is null) then raise exception 'Sender count not scoped';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid:=current_setting('read.news')::uuid;q jsonb;
begin
 q:=public.read_communication_inbox_thread(a,s,c,null);
 if q->'messages'->0->>'acknowledgment_count' is distinct from '2' then raise exception 'Sender count incorrect';end if;
 q:=public.read_communication_inbox_thread(a,s,current_setting('read.ops')::uuid,null)->'messages';
 if not exists(select 1 from jsonb_array_elements(q) x where x->>'message_id'=current_setting('read.second') and x->>'acknowledgment_count'='1') then raise exception 'Manager count incorrect';end if;
 perform public.archive_communication_channel(a,s,c);
 if not exists(select 1 from public.list_communication_inbox(a,s,null) where channel_id=c and archived_at is not null and pending_count is null) then raise exception 'Archived pending exposed';end if;
 begin perform public.read_communication_inbox_thread(a,s,c,null);raise exception 'Archived read';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
do $$ begin
 begin perform public.acknowledge_communication_read(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('read.news')::uuid,current_setting('read.notice')::uuid,true);raise exception 'Archived ack replay';exception when insufficient_privilege then null;end;
end $$;
reset role;
delete from public.site_assignments where organization_id=current_setting('visitors.a')::uuid and user_id='00000000-0000-4000-8000-000000000993';
set local role authenticated;
do $$ begin
 begin perform public.acknowledge_communication_read(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('read.ops')::uuid,current_setting('read.second')::uuid,true);raise exception 'Revoked ack replay';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
update public.organization_modules set enabled=false where organization_id=current_setting('visitors.a')::uuid and module_key='communication';
do $$ begin
 begin perform public.acknowledge_communication_read(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('read.ops')::uuid,current_setting('read.second')::uuid,true);raise exception 'Disabled ack';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid:=current_setting('read.news')::uuid;m uuid:=current_setting('read.notice')::uuid;r text;fn text;priv text;
begin
 if (select count(*) from sv_private.communication_read_receipts where organization_id=a)<>3 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='communication_read_receipt' and action='acknowledge_read')<>3 then raise exception 'Receipt/audit count incorrect';end if;
 if not exists(select 1 from sv_private.communication_read_receipts where message_id=m and reader_user_id='00000000-0000-4000-8000-000000000993' and reader_role='guard') then raise exception 'Reader spoofed';end if;
 if exists(select 1 from sv_private.audit_events where entity_type='communication_read_receipt' and details ?| array['body','reader_user_id','request_id']) then raise exception 'Sensitive receipt audit';end if;
 begin insert into sv_private.communication_read_receipts(organization_id,site_id,channel_id,message_id,reader_user_id,reader_role) values(a,s,c,m,'00000000-0000-4000-8000-000000000991','owner');raise exception 'Internal self receipt';exception when object_not_in_prerequisite_state then null;end;
 begin insert into sv_private.communication_read_receipts(organization_id,site_id,channel_id,message_id,reader_user_id,reader_role,acknowledged_at) values(a,s,c,m,gen_random_uuid(),'guard','2000-01-01');raise exception 'Backdated receipt';exception when object_not_in_prerequisite_state then null;end;
 begin update sv_private.communication_read_receipts set reader_role='admin' where message_id=m;raise exception 'Mutable receipt';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.communication_read_receipts where message_id=m;raise exception 'Deleted receipt';exception when object_not_in_prerequisite_state then null;end;
 if not exists(select 1 from pg_class where oid='sv_private.communication_read_receipts'::regclass and relrowsecurity) then raise exception 'Missing RLS';end if;
 foreach r in array array['anon','authenticated','service_role'] loop
  foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
   if has_table_privilege(r,'sv_private.communication_read_receipts',priv) then raise exception 'Direct grant % %',r,priv;end if;
  end loop;
  if has_any_column_privilege(r,'sv_private.communication_read_receipts','SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Column grant %',r;end if;
  foreach fn in array array['guard_communication_receipt()','check_communication_receipt()','lock_communication_reader(uuid,uuid,uuid)','lock_communication_sender(uuid,uuid,uuid)'] loop
   if has_function_privilege(r,'sv_private.'||fn,'EXECUTE') then raise exception 'Helper exposed %',fn;end if;
  end loop;
 end loop;
 foreach fn in array array['acknowledge_communication_read(uuid,uuid,uuid,uuid,boolean)','read_communication_inbox_thread(uuid,uuid,uuid,uuid)','list_communication_inbox(uuid,uuid,text)'] loop
  if not has_function_privilege('authenticated','public.'||fn,'EXECUTE') or has_function_privilege('anon','public.'||fn,'EXECUTE') or has_function_privilege('service_role','public.'||fn,'EXECUTE') then raise exception 'RPC grant %',fn;end if;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||fn) and p.prosecdef and exists(select 1 from unnest(p.proconfig) setting(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',fn;end if;
 end loop;
end $$;
rollback;
select 'F14.03 explicit receipts, privacy, pending count and audit passed' as result;
