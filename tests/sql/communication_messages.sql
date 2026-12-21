\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000991','message-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000992','message-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000993','message-guard@example.test',now()),
('00000000-0000-4000-8000-000000000994','message-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000995','message-supervisor@example.test',now());
set local role service_role;
select set_config('visitors.a',public.provision_organization('90000000-0000-4000-8000-000000000991','Messages A','00000000-0000-4000-8000-000000000991')::text,true);
select set_config('visitors.b',public.provision_organization('90000000-0000-4000-8000-000000000992','Messages B','00000000-0000-4000-8000-000000000992')::text,true);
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
select set_config('msg.ops',public.create_communication_channel(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,gen_random_uuid(),'OPS','operations')::text,true);
select set_config('msg.announce',public.create_communication_channel(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,gen_random_uuid(),'NEWS','announcements')::text,true);
select set_config('msg.other',public.create_communication_channel(current_setting('visitors.a')::uuid,current_setting('visitors.other_site')::uuid,gen_random_uuid(),'OPS','operations')::text,true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000992',true);
update public.organization_modules set enabled=true where organization_id=current_setting('visitors.b')::uuid and module_key='communication';
select set_config('msg.foreign',public.create_communication_channel(current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,gen_random_uuid(),'OPS','operations')::text,true);
select set_config('msg.foreignid',public.post_communication_message(current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,current_setting('msg.foreign')::uuid,gen_random_uuid(),'Foreign synthetic')->>'message_id',true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
select set_config('msg.news',public.post_communication_message(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('msg.announce')::uuid,gen_random_uuid(),'Internal notice')->>'message_id',true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid:=current_setting('msg.ops')::uuid;k uuid:=gen_random_uuid();r jsonb;b text;
begin
 foreach b in array array['',E' \n ',repeat('A',1001),E'a\tb',E'a\rb'] loop
  begin perform public.post_communication_message(a,s,c,k,b);raise exception 'Invalid body accepted';exception when invalid_parameter_value then null;end;
 end loop;
 begin perform public.post_communication_message(a,s,c,null,'Valid');raise exception 'Missing request accepted';exception when invalid_parameter_value then null;end;
 begin perform public.post_communication_message(a,s,current_setting('msg.announce')::uuid,k,'Unauthorized announcement');raise exception 'Guard posted announcement';exception when insufficient_privilege then null;end;
 begin perform public.post_communication_message(a,current_setting('visitors.other_site')::uuid,current_setting('msg.other')::uuid,k,'Other site');raise exception 'Unassigned site post';exception when insufficient_privilege then null;end;
 begin perform public.post_communication_message(a,s,current_setting('msg.other')::uuid,k,'Wrong channel');raise exception 'Wrong channel post';exception when insufficient_privilege then null;end;
 begin perform public.post_communication_message(current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,current_setting('msg.foreign')::uuid,k,'Foreign');raise exception 'Cross tenant post';exception when insufficient_privilege then null;end;
 begin perform public.read_communication_thread(a,s,current_setting('msg.other')::uuid,null);raise exception 'Wrong channel read';exception when insufficient_privilege then null;end;
 begin perform public.read_communication_thread(current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,current_setting('msg.foreign')::uuid,null);raise exception 'Cross tenant read';exception when insufficient_privilege then null;end;
 begin 
  r:=public.post_communication_message(a,s,c,k,'Rollback text');
  if r->>'delivery' is distinct from 'stored' or r->>'message_id' is null then raise exception 'Invalid receipt';end if;
  raise exception 'Force rollback' using errcode='P1420';
 exception when sqlstate 'P1420' then null;end;
 perform set_config('msg.request',k::text,true);
 if jsonb_array_length(public.read_communication_thread(a,s,c,null)->'messages')<>0 then raise exception 'Rollback left message';end if;
 r:=public.read_communication_thread(a,s,current_setting('msg.announce')::uuid,null);
 if (r->>'can_post')::boolean or jsonb_array_length(r->'messages')<>1 or r->'messages'->0->>'body' is distinct from 'Internal notice' then raise exception 'Read-only announcement missing';end if;
end $$;
reset role;
do $$ begin
 if exists(select 1 from sv_private.communication_messages where channel_id=current_setting('msg.ops')::uuid)
 or exists(select 1 from sv_private.audit_events where entity_type='communication_message' and details->>'channel_id'=current_setting('msg.ops')) then raise exception 'Rollback left records';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid:=current_setting('msg.ops')::uuid;k uuid:=current_setting('msg.request')::uuid;r jsonb;q jsonb;
begin
 r:=public.post_communication_message(a,s,c,k,E'  Hello\r\nteam \n');
 if r is distinct from public.post_communication_message(a,s,c,k,E'Hello\nteam') or r->>'delivery' is distinct from 'stored' or r-array['message_id','sent_at','delivery']<>'{}'::jsonb then raise exception 'Invalid idempotent receipt';end if;
 perform set_config('msg.id',r->>'message_id',true);
 begin perform public.post_communication_message(a,s,c,k,'Changed body');raise exception 'Changed request accepted';exception when unique_violation then null;end;
 q:=public.read_communication_thread(a,s,c,null);
 if (q->>'can_post') is distinct from 'true' or jsonb_array_length(q->'messages')<>1
 or q->'messages'->0->>'sender_role' is distinct from 'guard' or q->'messages'->0->>'mine' is distinct from 'true'
 or q->'messages'->0->>'body' is distinct from E'Hello\nteam'
 or (q->'messages'->0)-array['message_id','body','sender_role','sent_at','mine']<>'{}'::jsonb then raise exception 'Incorrect projection';end if;
 begin perform public.read_communication_thread(a,s,c,current_setting('msg.news')::uuid);raise exception 'Foreign channel cursor';exception when invalid_parameter_value then null;end;
 begin perform public.read_communication_thread(a,s,c,current_setting('msg.foreignid')::uuid);raise exception 'Cross tenant cursor';exception when invalid_parameter_value then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000994',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid:=current_setting('msg.ops')::uuid;q jsonb;r jsonb;
begin
 q:=public.read_communication_thread(a,s,c,null);
 if q->'messages'->0->>'mine' is distinct from 'false' then raise exception 'Incorrect sender visibility';end if;
 -- Same UUID from a different actor is a different request.
 r:=public.post_communication_message(a,s,c,current_setting('msg.request')::uuid,'Second synthetic');
 if r->>'message_id'=current_setting('msg.id') then raise exception 'Actor request collision';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000995',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid:=current_setting('msg.ops')::uuid;q jsonb;n jsonb;cursor_id uuid;
begin
 for i in 1..50 loop perform public.post_communication_message(a,s,c,gen_random_uuid(),'Synthetic page '||i);end loop;
 q:=public.read_communication_thread(a,s,c,null)->'messages';
 if jsonb_array_length(q)<>51 then raise exception 'Page bound missing';end if;
 cursor_id:=(q->49->>'message_id')::uuid;
 n:=public.read_communication_thread(a,s,c,cursor_id)->'messages';
 if jsonb_array_length(n)<>2 or n->0->>'message_id' is distinct from q->50->>'message_id' or (select count(distinct x->>'message_id') from jsonb_array_elements((q-50)||n) x)<>52 then raise exception 'Incorrect pagination';end if;
end $$;
reset role;
delete from public.site_assignments where organization_id=current_setting('visitors.a')::uuid and user_id='00000000-0000-4000-8000-000000000993';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid:=current_setting('msg.ops')::uuid;
begin
 begin perform public.read_communication_thread(a,s,c,null);raise exception 'Revoked read';exception when insufficient_privilege then null;end;
 begin perform public.post_communication_message(a,s,c,gen_random_uuid(),'Revoked');raise exception 'Revoked write';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
select public.archive_communication_channel(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('msg.ops')::uuid);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid:=current_setting('msg.ops')::uuid;
begin
 begin perform public.post_communication_message(a,s,c,gen_random_uuid(),'Archived');raise exception 'Archived post';exception when insufficient_privilege then null;end;
 begin perform public.read_communication_thread(a,s,c,null);raise exception 'Archived read';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=false where organization_id=a and module_key='communication';
 begin perform public.post_communication_message(a,s,current_setting('msg.announce')::uuid,gen_random_uuid(),'Disabled');raise exception 'Disabled post';exception when insufficient_privilege then null;end;
 begin perform public.read_communication_thread(a,s,current_setting('msg.announce')::uuid,null);raise exception 'Disabled read';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;c uuid:=current_setting('msg.ops')::uuid;m uuid:=current_setting('msg.id')::uuid;role_name text;fn text;priv text;
begin
 if (select count(*) from sv_private.communication_messages where organization_id=a)<>53 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='communication_message')<>53 then raise exception 'Duplicate or missing message/audit';end if;
 if not exists(select 1 from sv_private.communication_messages where id=m and organization_id=a and channel_id=c and sender_user_id='00000000-0000-4000-8000-000000000993' and sender_role='guard') then raise exception 'Spoofed identity';end if;
 if exists(select 1 from sv_private.audit_events where entity_type='communication_message' and (details ?| array['body','request_id','message'] or action<>'post')) then raise exception 'Sensitive audit';end if;
 begin update sv_private.communication_messages set body='Altered' where id=m;raise exception 'Mutable message';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.communication_messages where id=m;raise exception 'Deleted message';exception when object_not_in_prerequisite_state then null;end;
 if not exists(select 1 from pg_class where oid='sv_private.communication_messages'::regclass and relrowsecurity) then raise exception 'Missing RLS';end if;
 foreach role_name in array array['anon','authenticated','service_role'] loop
  foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
   if has_table_privilege(role_name,'sv_private.communication_messages',priv) then raise exception 'Direct grant % %',role_name,priv;end if;
  end loop;
  if has_any_column_privilege(role_name,'sv_private.communication_messages','SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Column grant %',role_name;end if;
  foreach fn in array array['guard_communication_message()','communication_can_post(text,text)','lock_communication_sender(uuid,uuid,uuid)'] loop
   if has_function_privilege(role_name,'sv_private.'||fn,'EXECUTE') then raise exception 'Helper exposed %',fn;end if;
  end loop;
 end loop;
 foreach fn in array array['post_communication_message(uuid,uuid,uuid,uuid,text)','read_communication_thread(uuid,uuid,uuid,uuid)'] loop
  if not has_function_privilege('authenticated','public.'||fn,'EXECUTE') or has_function_privilege('anon','public.'||fn,'EXECUTE') or has_function_privilege('service_role','public.'||fn,'EXECUTE') then raise exception 'RPC grant %',fn;end if;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||fn) and p.prosecdef and exists(select 1 from unnest(p.proconfig) setting(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',fn;end if;
 end loop;
end $$;
rollback;
select 'F14.02 message authorization, privacy, rollback, pagination and audit passed' as result;
