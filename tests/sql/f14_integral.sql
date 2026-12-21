\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000991','integral-comm-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000992','integral-comm-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000993','integral-comm-guard@example.test',now()),
('00000000-0000-4000-8000-000000000994','integral-comm-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000995','integral-comm-supervisor@example.test',now());
set local role service_role;
select set_config('visitors.a',public.provision_organization('90000000-0000-4000-8000-000000000991','Integral Communication A','00000000-0000-4000-8000-000000000991')::text,true);
select set_config('visitors.b',public.provision_organization('90000000-0000-4000-8000-000000000992','Integral Communication B','00000000-0000-4000-8000-000000000992')::text,true);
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
select set_config('com.from',((clock_timestamp() at time zone 'UTC')::date-1)::text,true);
select set_config('com.until',((clock_timestamp() at time zone 'UTC')::date+2)::text,true);
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;f date:=current_setting('com.from')::date;u date:=current_setting('com.until')::date;
 k uuid:=gen_random_uuid();p uuid:=gen_random_uuid();c uuid;m uuid;q jsonb;
 owner_id uuid:='00000000-0000-4000-8000-000000000991';guard_id uuid:='00000000-0000-4000-8000-000000000993';
begin
 if (select enabled from public.organization_modules where organization_id=a and module_key='communication') is distinct from false then raise exception 'Module not opt-in';end if;
 update public.organization_modules set enabled=true where organization_id=a and module_key='communication';
 begin
  c:=public.create_communication_channel(a,s,k,'INTEGRAL','announcements');
  m:=(public.post_communication_message(a,s,c,p,'Synthetic rollback')->>'message_id')::uuid;
  perform set_config('request.jwt.claim.sub',guard_id::text,true);
  q:=public.read_communication_inbox_thread(a,s,c,null);
  if q->'messages'->0->>'acknowledged_at' is not null then raise exception 'Implicit acknowledgment';end if;
  perform public.acknowledge_communication_read(a,s,c,m,true);
  q:=public.list_communication_history(a,s,f,u,null,'active','personal',null);
  if jsonb_array_length(q->'rows')<>1 then raise exception 'Missing personal history';end if;
  perform set_config('request.jwt.claim.sub',owner_id::text,true);
  perform public.archive_communication_channel(a,s,c);
  q:=public.list_communication_history(a,s,f,u,null,'archived','site',null);
  if jsonb_array_length(q->'rows')<>1 or q->'rows'->0 ? 'body' then raise exception 'Archived projection';end if;
  raise exception 'Force rollback' using errcode='P1450';
 exception when sqlstate 'P1450' then null;end;
 perform set_config('com.key',k::text,true);perform set_config('com.request',p::text,true);
end $$;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;
begin
 if exists(select 1 from sv_private.communication_channels where organization_id=a) or exists(select 1 from sv_private.communication_messages where organization_id=a) or exists(select 1 from sv_private.communication_read_receipts where organization_id=a)
 or exists(select 1 from sv_private.audit_events where organization_id=a and entity_type in ('communication_channel','communication_message','communication_read_receipt','communication_history')) then raise exception 'Integral rollback left state';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid;k uuid:=current_setting('com.key')::uuid;p uuid:=current_setting('com.request')::uuid;q jsonb;
begin
 c:=public.create_communication_channel(a,s,k,'INTEGRAL','announcements');
 if c is distinct from public.create_communication_channel(a,s,k,'INTEGRAL','announcements') then raise exception 'Channel retry';end if;
 q:=public.post_communication_message(a,s,c,p,'Synthetic final');
 if q is distinct from public.post_communication_message(a,s,c,p,'Synthetic final') then raise exception 'Message retry';end if;
 perform set_config('com.channel',c::text,true);perform set_config('com.message',q->>'message_id',true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid:=current_setting('com.channel')::uuid;m uuid:=current_setting('com.message')::uuid;q jsonb;
begin
 q:=public.acknowledge_communication_read(a,s,c,m,true);
 if q is distinct from public.acknowledge_communication_read(a,s,c,m,true) then raise exception 'Receipt retry';end if;
 q:=public.list_communication_history(a,s,current_setting('com.from')::date,current_setting('com.until')::date,null,'active','personal',null);
 if jsonb_array_length(q->'rows')<>1 or q->'rows'->0->>'acknowledged_at' is null then raise exception 'Missing own activity';end if;
end $$;
reset role;
-- Structural integrity also rejects inconsistent privileged internal writes.
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid:=current_setting('com.channel')::uuid;m uuid:=current_setting('com.message')::uuid;
 owner_id uuid:='00000000-0000-4000-8000-000000000991';guard_id uuid:='00000000-0000-4000-8000-000000000993';other_id uuid:='00000000-0000-4000-8000-000000000994';v bigint;
begin
 select workflow_version into v from sv_private.communication_channels where id=c;
 if v<>2 then raise exception 'Unexpected version after retries';end if;
 begin insert into sv_private.communication_messages(organization_id,site_id,channel_id,sender_user_id,sender_role,request_id,body,sent_at) values(a,s,c,owner_id,'owner',gen_random_uuid(),'Backdated','2000-01-01');raise exception 'Accepted backdated message';exception when object_not_in_prerequisite_state then null;end;
 begin insert into sv_private.communication_messages(organization_id,site_id,channel_id,sender_user_id,sender_role,request_id,body) values(a,s,c,guard_id,'guard',gen_random_uuid(),'Wrong role');raise exception 'Accepted guard announcement';exception when object_not_in_prerequisite_state then null;end;
 begin insert into sv_private.communication_read_receipts(organization_id,site_id,channel_id,message_id,reader_user_id,reader_role) values(a,s,c,m,owner_id,'owner');raise exception 'Accepted self-receipt';exception when object_not_in_prerequisite_state then null;end;
 begin insert into sv_private.communication_read_receipts(organization_id,site_id,channel_id,message_id,reader_user_id,reader_role,acknowledged_at) values(a,s,c,m,other_id,'guard','2000-01-01');raise exception 'Accepted backdated receipt';exception when object_not_in_prerequisite_state then null;end;
 begin update sv_private.communication_channels set archived_at=(select created_at from sv_private.communication_channels where id=c),archived_by=owner_id where id=c;raise exception 'Accepted archive before events';exception when object_not_in_prerequisite_state then null;end;
 begin
  insert into sv_private.communication_read_receipts(organization_id,site_id,channel_id,message_id,reader_user_id,reader_role) values(a,s,c,m,other_id,'guard');
  raise exception 'Test version rollback' using errcode='P1451';
 exception when sqlstate 'P1451' then null;end;
 if (select workflow_version from sv_private.communication_channels where id=c)<>v or (select count(*) from sv_private.communication_read_receipts where channel_id=c)<>1 then raise exception 'Version/receipt rollback failed';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid:=current_setting('com.channel')::uuid;q jsonb;
begin
 perform public.archive_communication_channel(a,s,c);perform public.archive_communication_channel(a,s,c);
 q:=public.list_communication_history(a,s,current_setting('com.from')::date,current_setting('com.until')::date,null,'archived','site',null);
 if jsonb_array_length(q->'rows')<>1 or q->'rows'->0 ? 'body' or q->'rows'->0->>'acknowledged_at' is not null then raise exception 'Archive privacy';end if;
 begin perform public.read_communication_thread(a,s,c,null);raise exception 'Archive body exposed';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid:=current_setting('com.channel')::uuid;m uuid:=current_setting('com.message')::uuid;
 owner_id uuid:='00000000-0000-4000-8000-000000000991';other_id uuid:='00000000-0000-4000-8000-000000000994';
begin
 begin insert into sv_private.communication_messages(organization_id,site_id,channel_id,sender_user_id,sender_role,request_id,body) values(a,s,c,owner_id,'owner',gen_random_uuid(),'Archive bypass');raise exception 'Accepted archived message';exception when object_not_in_prerequisite_state then null;end;
 begin insert into sv_private.communication_read_receipts(organization_id,site_id,channel_id,message_id,reader_user_id,reader_role) values(a,s,c,m,other_id,'guard');raise exception 'Accepted archived receipt';exception when object_not_in_prerequisite_state then null;end;
 if (select count(*) from sv_private.communication_messages where organization_id=a)<>1 or (select count(*) from sv_private.communication_read_receipts where organization_id=a)<>1
 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type in ('communication_channel','communication_message','communication_read_receipt','communication_history'))<>6 then raise exception 'Unexpected workflow or audit state';end if;
 if not exists(select 1 from sv_private.communication_channels where id=c and workflow_version=2 and archived_at is not null) then raise exception 'Archive/version missing';end if;
end $$;
rollback;
select 'F14.05 integral lifecycle, rollback, privacy and invariants passed' as result;
