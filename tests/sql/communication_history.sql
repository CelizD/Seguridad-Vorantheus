\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000991','history-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000992','history-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000993','history-guard@example.test',now()),
('00000000-0000-4000-8000-000000000994','history-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000995','history-supervisor@example.test',now());
set local role service_role;
select set_config('visitors.a',public.provision_organization('90000000-0000-4000-8000-000000000991','History A','00000000-0000-4000-8000-000000000991')::text,true);
select set_config('visitors.b',public.provision_organization('90000000-0000-4000-8000-000000000992','History B','00000000-0000-4000-8000-000000000992')::text,true);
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
select set_config('hist.from',((clock_timestamp() at time zone 'UTC')::date-1)::text,true);
select set_config('hist.until',((clock_timestamp() at time zone 'UTC')::date+2)::text,true);
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
update public.organization_modules set enabled=true where organization_id=current_setting('visitors.a')::uuid and module_key='communication';
select set_config('hist.ops',public.create_communication_channel(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,gen_random_uuid(),'OPS','operations')::text,true);
select set_config('hist.news',public.create_communication_channel(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,gen_random_uuid(),'NEWS','announcements')::text,true);
select set_config('hist.other',public.create_communication_channel(current_setting('visitors.a')::uuid,current_setting('visitors.other_site')::uuid,gen_random_uuid(),'OTHER','operations')::text,true);
select set_config('hist.notice',public.post_communication_message(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('hist.news')::uuid,gen_random_uuid(),'Archived secret synthetic')->>'message_id',true);
select set_config('hist.otherid',public.post_communication_message(current_setting('visitors.a')::uuid,current_setting('visitors.other_site')::uuid,current_setting('hist.other')::uuid,gen_random_uuid(),'Other site')->>'message_id',true);
select set_config('hist.read',public.post_communication_message(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('hist.ops')::uuid,gen_random_uuid(),'Synthetic read body')->>'message_id',true);
select set_config('hist.unread',public.post_communication_message(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('hist.ops')::uuid,gen_random_uuid(),'Synthetic unread body')->>'message_id',true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000992',true);
update public.organization_modules set enabled=true where organization_id=current_setting('visitors.b')::uuid and module_key='communication';
select set_config('hist.foreign',public.create_communication_channel(current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,gen_random_uuid(),'OPS','operations')::text,true);
select set_config('hist.foreignid',public.post_communication_message(current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,current_setting('hist.foreign')::uuid,gen_random_uuid(),'Foreign body')->>'message_id',true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
select set_config('hist.own',public.post_communication_message(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('hist.ops')::uuid,gen_random_uuid(),'Own body')->>'message_id',true);
select set_config('hist.ack',public.acknowledge_communication_read(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('hist.ops')::uuid,current_setting('hist.read')::uuid,true)->>'acknowledged_at',true);
select public.acknowledge_communication_read(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('hist.news')::uuid,current_setting('hist.notice')::uuid,true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
select public.archive_communication_channel(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('hist.news')::uuid);
-- Rollback of a successful historical query must roll back the audit; no receipt side effect.
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;f date:=current_setting('hist.from')::date;u date:=current_setting('hist.until')::date;
begin
 begin perform public.list_communication_history(a,s,f,u,null,'all','site',null);raise exception 'Force rollback' using errcode='P1440';exception when sqlstate 'P1440' then null;end;
end $$;
reset role;
do $$ begin
 if exists(select 1 from sv_private.audit_events where entity_type='communication_history') then raise exception 'Rolled back query audit persisted';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;f date:=current_setting('hist.from')::date;u date:=current_setting('hist.until')::date;q jsonb;
begin
 q:=public.list_communication_history(a,s,f,u,null,'active','personal',null);
 if jsonb_array_length(q->'rows')<>2 or q->>'scope'<>'personal' or q->>'site_id'<>s::text or (q-array['format','organization_id','site_id','scope','state','kind','from','until','as_of','rows'])<>'{}'::jsonb then raise exception 'Incorrect personal history';end if;
 if not exists(select 1 from jsonb_array_elements(q->'rows') x where x->>'message_id'=current_setting('hist.own') and x->>'mine'='true' and x->>'acknowledged_at' is null)
 or not exists(select 1 from jsonb_array_elements(q->'rows') x where x->>'message_id'=current_setting('hist.read') and x->>'acknowledged_at'=current_setting('hist.ack') and x->>'mine'='false')
 or exists(select 1 from jsonb_array_elements(q->'rows') x where (x-array['message_id','channel_id','channel_code','channel_kind','archived','sent_at','mine','acknowledged_at'])<>'{}'::jsonb) then raise exception 'History projection leaked or missing records';end if;
 begin perform public.list_communication_history(a,s,f,u,null,'active','site',null);raise exception 'Guard site history';exception when insufficient_privilege then null;end;
 begin perform public.list_communication_history(a,s,f,u,null,'archived','personal',null);raise exception 'Guard archived history';exception when insufficient_privilege then null;end;
 begin perform public.list_communication_history(a,s,f,u,null,'all','personal',null);raise exception 'Guard all channels';exception when insufficient_privilege then null;end;
 begin perform public.list_communication_history(a,current_setting('visitors.other_site')::uuid,f,u,null,'active','personal',null);raise exception 'Unassigned site';exception when insufficient_privilege then null;end;
 begin perform public.list_communication_history(current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,f,u,null,'active','personal',null);raise exception 'Cross tenant';exception when insufficient_privilege then null;end;
 begin perform public.list_communication_history(a,s,f,u,null,'active','personal',current_setting('hist.unread')::uuid);raise exception 'Unconfirmed personal cursor';exception when invalid_parameter_value then null;end;
 begin perform public.list_communication_history(a,s,f,u,null,'active','personal',current_setting('hist.foreignid')::uuid);raise exception 'Cross tenant cursor';exception when invalid_parameter_value then null;end;
 begin perform public.list_communication_history(a,s,f,u,null,'active','personal',current_setting('hist.notice')::uuid);raise exception 'Archived cursor';exception when invalid_parameter_value then null;end;
 begin perform public.list_communication_history(a,s,f,f+32,null,'active','personal',null);raise exception 'Oversize date range';exception when invalid_parameter_value then null;end;
 begin perform public.list_communication_history(a,s,f,f,null,'active','personal',null);raise exception 'Empty date range';exception when invalid_parameter_value then null;end;
 begin perform public.list_communication_history(a,s,f,u,'private','active','personal',null);raise exception 'Invalid kind';exception when invalid_parameter_value then null;end;
 if jsonb_array_length(public.list_communication_history(a,s,f,u,'announcements','active','personal',null)->'rows')<>0 then raise exception 'Archived excluded from personal history';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000994',true);
do $$ begin
 if jsonb_array_length(public.list_communication_history(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('hist.from')::date,current_setting('hist.until')::date,null,'active','personal',null)->'rows')<>0 then raise exception 'Other guard activity leaked';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;f date:=current_setting('hist.from')::date;u date:=current_setting('hist.until')::date;q jsonb;n jsonb;cur uuid;
begin
 q:=public.list_communication_history(a,s,f,u,'announcements','archived','site',null);
 if jsonb_array_length(q->'rows')<>1 or q->'rows'->0->>'message_id' is distinct from current_setting('hist.notice') or q->'rows'->0->>'acknowledged_at' is not null or q->'rows'->0->>'archived' is distinct from 'true' or q->'rows'->0 ? 'body' then raise exception 'Archived metadata incorrect';end if;
 begin perform public.read_communication_thread(a,s,current_setting('hist.news')::uuid,null);raise exception 'Archived body available';exception when insufficient_privilege then null;end;
 begin perform public.read_communication_inbox_thread(a,s,current_setting('hist.news')::uuid,null);raise exception 'Archived inbox available';exception when insufficient_privilege then null;end;
 q:=public.list_communication_history(a,s,f,u,null,'all','site',null);
 if jsonb_array_length(q->'rows')<>4 or exists(select 1 from jsonb_array_elements(q->'rows') x where x->>'acknowledged_at' is not null or x->>'message_id' in (current_setting('hist.otherid'),current_setting('hist.foreignid')) or (x-array['message_id','channel_id','channel_code','channel_kind','archived','sent_at','mine','acknowledged_at'])<>'{}'::jsonb) then raise exception 'Site scope leaked another reader or site';end if;
 if jsonb_array_length(public.list_communication_history(a,s,f-31,f,null,'all','site',null)->'rows')<>0 then raise exception 'Outside date range';end if;
 begin perform public.list_communication_history(a,s,f,u,'operations','all','site',current_setting('hist.notice')::uuid);raise exception 'Filtered cursor';exception when invalid_parameter_value then null;end;
 begin perform public.list_communication_history(a,s,f,u,null,'all','site',current_setting('hist.otherid')::uuid);raise exception 'Foreign site cursor';exception when invalid_parameter_value then null;end;
 for i in 1..52 loop perform public.post_communication_message(a,s,current_setting('hist.ops')::uuid,gen_random_uuid(),'Page synthetic '||i);end loop;
 q:=public.list_communication_history(a,s,f,u,null,'all','site',null)->'rows';
 if jsonb_array_length(q)<>51 then raise exception 'Missing page bound';end if;
 cur:=(q->49->>'message_id')::uuid;
 n:=public.list_communication_history(a,s,f,u,null,'all','site',cur)->'rows';
 if jsonb_array_length(n)<>6 or n->0->>'message_id' is distinct from q->50->>'message_id' or (select count(distinct x->>'message_id') from jsonb_array_elements((q-50)||n) x)<>56 then raise exception 'History pagination incorrect';end if;
end $$;
reset role;
delete from public.site_assignments where organization_id=current_setting('visitors.a')::uuid and user_id='00000000-0000-4000-8000-000000000993';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
do $$ begin
 begin perform public.list_communication_history(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('hist.from')::date,current_setting('hist.until')::date,null,'active','personal',null);raise exception 'Revoked history';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
update public.organization_modules set enabled=false where organization_id=current_setting('visitors.a')::uuid and module_key='communication';
do $$ begin
 begin perform public.list_communication_history(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('hist.from')::date,current_setting('hist.until')::date,null,'all','site',null);raise exception 'Disabled history';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;r text;fn text:='public.list_communication_history(uuid,uuid,date,date,text,text,text,uuid)';
begin
 if (select count(*) from sv_private.communication_read_receipts where organization_id=a)<>2 then raise exception 'History altered read receipts';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='communication_history' and action='query')<>8 then raise exception 'Missing or unexpected query audit';end if;
 if exists(select 1 from sv_private.audit_events where entity_type='communication_history' and (details-array['site_id','from','until','kind','state','scope','returned'])<>'{}'::jsonb) then raise exception 'History audit contains sensitive fields';end if;
 foreach r in array array['anon','authenticated','service_role'] loop
  if has_function_privilege(r,'sv_private.lock_communication_site_reader(uuid,uuid)','EXECUTE') then raise exception 'Helper exposed %',r;end if;
 end loop;
 if not has_function_privilege('authenticated',fn,'EXECUTE') or has_function_privilege('anon',fn,'EXECUTE') or has_function_privilege('service_role',fn,'EXECUTE') then raise exception 'RPC privilege incorrect';end if;
 if not exists(select 1 from pg_proc p where p.oid=to_regprocedure(fn) and p.prosecdef and exists(select 1 from unnest(p.proconfig) setting(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened';end if;
end $$;
rollback;
select 'F14.04 scoped metadata history, privacy, pagination and audit passed' as result;
