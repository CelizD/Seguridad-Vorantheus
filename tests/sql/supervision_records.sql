\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000091','hp-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000092','hp-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000093','hp-guard@example.test',now()),
('00000000-0000-4000-8000-000000000094','hp-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000095','hp-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000000096','hp-monitor@example.test',now()),
('00000000-0000-4000-8000-000000000097','hp-client@example.test',now());
set local role service_role;
select set_config('hp.a',public.provision_organization('90000000-0000-4000-8000-000000000091','Patrol A','00000000-0000-4000-8000-000000000091')::text,true);
select set_config('hp.b',public.provision_organization('90000000-0000-4000-8000-000000000092','Patrol B','00000000-0000-4000-8000-000000000092')::text,true);
reset role;
select set_config('hp.site','92000000-0000-4000-8000-000000000091',true);
select set_config('hp.other_site','92000000-0000-4000-8000-000000000092',true);
select set_config('hp.bsite','92000000-0000-4000-8000-000000000093',true);
select set_config('hp.post','93000000-0000-4000-8000-000000000091',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000093','guard'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000094','admin'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000095','supervisor'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000096','monitor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000091',current_setting('hp.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000092',current_setting('hp.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('hp.site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A1'),
(current_setting('hp.other_site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A2'),
(current_setting('hp.bsite')::uuid,current_setting('hp.b')::uuid,'91000000-0000-4000-8000-000000000092','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('hp.post')::uuid,current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000092',current_setting('hp.a')::uuid,current_setting('hp.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000093',current_setting('hp.b')::uuid,current_setting('hp.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000095'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000093'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000094'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000096');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;req uuid:=gen_random_uuid();i uuid;
begin
 if (select enabled from public.organization_modules where organization_id=a and module_key='supervision') is distinct from false then raise exception 'Module must be opt-in';end if;
 begin perform public.list_supervisions(a,si,null);raise exception 'Disabled read allowed';exception when insufficient_privilege then null;end;
 begin perform public.submit_supervision(a,si,req,'ok','ok','ok','ok','ok');raise exception 'Disabled write allowed';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='supervision';
 perform set_config('hp.grant',public.grant_client_portal(a,'91000000-0000-4000-8000-000000000091','hp-client@example.test')::text,true);
 i:=public.submit_supervision(a,si,req,'ok','issue','not_checked','ok','ok');
 if public.submit_supervision(a,si,req,'ok','issue','not_checked','ok','ok') is distinct from i then raise exception 'Replay not stable';end if;
 begin perform public.submit_supervision(a,si,req,'issue','issue','not_checked','ok','ok');raise exception 'Modified replay';exception when invalid_parameter_value then null;end;
 begin perform public.submit_supervision(a,si,gen_random_uuid(),'not_checked','not_checked','not_checked','not_checked','not_checked');raise exception 'Empty checklist';exception when invalid_parameter_value then null;end;
 begin perform public.submit_supervision(a,si,gen_random_uuid(),null,'ok','ok','ok','ok');raise exception 'Null accepted';exception when invalid_parameter_value then null;end;
 begin perform public.submit_supervision(a,si,gen_random_uuid(),'unknown','ok','ok','ok','ok');raise exception 'Invalid state accepted';exception when invalid_parameter_value then null;end;
 perform set_config('hp.sup',i::text,true);perform set_config('hp.req',req::text,true);
 if not exists(select 1 from public.list_supervisions(a,si,null) x where x.supervision_id=i and x.actor_user_id=auth.uid() and x.actor_role='owner' and x.uniform='issue') then raise exception 'Owner report missing';end if;
end $$;
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;other uuid:=current_setting('hp.other_site')::uuid;bs uuid:=current_setting('hp.bsite')::uuid;actor text;allowed boolean;
begin
 foreach actor in array array['091','092','093','094','095','096','097'] loop
  perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000'||actor,true);
  allowed:=actor in ('091','094','095');
  begin perform public.list_supervisions(a,si,null);if not allowed then raise exception 'Unauthorized read %',actor;end if;exception when insufficient_privilege then if allowed then raise;end if;end;
  begin perform public.submit_supervision(a,si,gen_random_uuid(),'ok','ok','ok','ok','ok');if not allowed then raise exception 'Unauthorized write %',actor;end if;exception when insufficient_privilege then if allowed then raise;end if;end;
  begin perform public.list_supervisions(a,bs,null);raise exception 'Cross tenant site read';exception when insufficient_privilege then null;end;
  begin perform public.submit_supervision(a,bs,gen_random_uuid(),'ok','ok','ok','ok','ok');raise exception 'Cross tenant site write';exception when insufficient_privilege then null;end;
 end loop;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
 begin perform public.list_supervisions(a,other,null);raise exception 'Unassigned read';exception when insufficient_privilege then null;end;
 begin perform public.submit_supervision(a,other,gen_random_uuid(),'ok','ok','ok','ok','ok');raise exception 'Unassigned write';exception when insufficient_privilege then null;end;
 begin perform public.submit_supervision(a,si,current_setting('hp.req')::uuid,'ok','issue','not_checked','ok','ok');raise exception 'Actor replay';exception when invalid_parameter_value then null;end;
 if (select count(*) from public.list_supervisions(a,si,null))<>4 then raise exception 'Incorrect report count';end if;
 if not exists(select 1 from public.list_supervisions(a,si,null) r where r.actor_user_id=auth.uid() and r.actor_role='supervisor') then raise exception 'Supervisor missing';end if;
 if exists(select 1 from public.list_supervisions(a,si,current_setting('hp.sup')::uuid)) then raise exception 'Cursor duplicated oldest report';end if;
end $$;
reset role;
delete from public.site_assignments where organization_id=current_setting('hp.a')::uuid and site_id=current_setting('hp.site')::uuid and user_id='00000000-0000-4000-8000-000000000095';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;
begin
 begin perform public.list_supervisions(a,si,null);raise exception 'Revoked site read';exception when insufficient_privilege then null;end;
 begin perform public.submit_supervision(a,si,gen_random_uuid(),'ok','ok','ok','ok','ok');raise exception 'Revoked site write';exception when insufficient_privilege then null;end;
end $$;
reset role;
update public.organization_members set status='suspended' where organization_id=current_setting('hp.a')::uuid and user_id='00000000-0000-4000-8000-000000000094';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000094',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;
begin
 begin perform public.list_supervisions(a,si,null);raise exception 'Suspended admin read';exception when insufficient_privilege then null;end;
 begin perform public.submit_supervision(a,si,gen_random_uuid(),'ok','ok','ok','ok','ok');raise exception 'Suspended admin write';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
update public.organization_modules set enabled=false where organization_id=current_setting('hp.a')::uuid and module_key='supervision';
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;
begin
 begin perform public.list_supervisions(a,si,null);raise exception 'Disabled read';exception when insufficient_privilege then null;end;
 begin perform public.submit_supervision(a,si,gen_random_uuid(),'ok','ok','ok','ok','ok');raise exception 'Disabled write';exception when insufficient_privilege then null;end;
end $$;
reset role;
update public.organization_modules set enabled=true where organization_id=current_setting('hp.a')::uuid and module_key='supervision';
update public.organizations set status='suspended' where id=current_setting('hp.a')::uuid;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;
begin
 begin perform public.list_supervisions(a,si,null);raise exception 'Suspended company read';exception when insufficient_privilege then null;end;
 begin perform public.submit_supervision(a,si,gen_random_uuid(),'ok','ok','ok','ok','ok');raise exception 'Suspended company write';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('hp.a')::uuid;
begin
 if (select count(*) from sv_private.supervision_records where organization_id=a)<>4 then raise exception 'Duplicate reports';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='supervision_record')<>4 then raise exception 'Audit count';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='supervision_record' and details<>jsonb_build_object('site_id',current_setting('hp.site')::uuid)) then raise exception 'Checklist leaked to audit';end if;
 if exists(select 1 from sv_private.attendance_events where organization_id=a) then raise exception 'Supervision fabricated attendance';end if;
 if exists(select 1 from sv_private.incidents where organization_id=a) then raise exception 'Supervision fabricated incident';end if;
 if has_table_privilege('authenticated','sv_private.supervision_records','SELECT,INSERT,UPDATE,DELETE') or has_function_privilege('anon','public.submit_supervision(uuid,uuid,uuid,text,text,text,text,text)','EXECUTE') or has_function_privilege('service_role','public.list_supervisions(uuid,uuid,uuid)','EXECUTE') then raise exception 'Unexpected privilege';end if;
end $$;
rollback;
select 'F09.01 supervision checks passed' as result;
