\set ON_ERROR_STOP on
begin;
set local timezone = 'UTC';
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000003291','pc-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000003292','pc-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000003293','pc-worker-a@example.test',now()),
('00000000-0000-4000-8000-000000003294','pc-worker-a2@example.test',now()),
('00000000-0000-4000-8000-000000003295','pc-worker-b@example.test',now()),
('00000000-0000-4000-8000-000000003296','pc-admin@example.test',now()),
('00000000-0000-4000-8000-000000003297','pc-hr@example.test',now()),
('00000000-0000-4000-8000-000000003298','pc-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000003299','pc-auditor@example.test',now());
set local role service_role;
select set_config('pc.a',public.provision_organization('90000000-0000-4000-8000-000000003291','Consolidation A','00000000-0000-4000-8000-000000003291')::text,true);
select set_config('pc.b',public.provision_organization('90000000-0000-4000-8000-000000003292','Consolidation B','00000000-0000-4000-8000-000000003292')::text,true);
reset role;
select set_config('pc.d',(current_date-10)::text,true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('pc.a')::uuid,'00000000-0000-4000-8000-000000003293','guard'),
(current_setting('pc.a')::uuid,'00000000-0000-4000-8000-000000003294','guard'),
(current_setting('pc.b')::uuid,'00000000-0000-4000-8000-000000003295','guard'),
(current_setting('pc.a')::uuid,'00000000-0000-4000-8000-000000003296','admin'),
(current_setting('pc.a')::uuid,'00000000-0000-4000-8000-000000003297','hr'),
(current_setting('pc.a')::uuid,'00000000-0000-4000-8000-000000003298','supervisor'),
(current_setting('pc.a')::uuid,'00000000-0000-4000-8000-000000003299','auditor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000003291',current_setting('pc.a')::uuid,'Synthetic A'),
('91000000-0000-4000-8000-000000003292',current_setting('pc.b')::uuid,'Synthetic B');
insert into public.sites(id,organization_id,client_id,name) values
('92000000-0000-4000-8000-000000003291',current_setting('pc.a')::uuid,'91000000-0000-4000-8000-000000003291','Synthetic site A'),
('92000000-0000-4000-8000-000000003292',current_setting('pc.b')::uuid,'91000000-0000-4000-8000-000000003292','Synthetic site B');
insert into public.posts(id,organization_id,site_id,name) values
('93000000-0000-4000-8000-000000003291',current_setting('pc.a')::uuid,'92000000-0000-4000-8000-000000003291','Synthetic post A'),
('93000000-0000-4000-8000-000000003292',current_setting('pc.b')::uuid,'92000000-0000-4000-8000-000000003292','Synthetic post B');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003291',true);
do $$ declare a uuid:=current_setting('pc.a')::uuid;d date:=current_setting('pc.d')::date;
begin
 update public.organization_modules set enabled=true where organization_id=a and module_key='prepayroll';
 perform public.upsert_personnel_profile(a,'00000000-0000-4000-8000-000000003293','PC-1','Fictitious guard 1');
 perform public.upsert_personnel_profile(a,'00000000-0000-4000-8000-000000003294','PC-2','Fictitious guard 2');
 perform set_config('pc.period',public.create_prepayroll_period(a,d,d+1,gen_random_uuid())::text,true);
 perform set_config('pc.next',public.create_prepayroll_period(a,d+1,d+2,gen_random_uuid())::text,true);
 perform set_config('pc.empty',public.create_prepayroll_period(a,d+2,d+3,gen_random_uuid())::text,true);
 perform set_config('pc.page',public.create_prepayroll_period(a,d+3,d+4,gen_random_uuid())::text,true);
 perform set_config('pc.future',public.create_prepayroll_period(a,current_date+2,current_date+3,gen_random_uuid())::text,true);
 perform set_config('pc.today',public.create_prepayroll_period(a,current_date-1,current_date+1,gen_random_uuid())::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003292',true);
do $$ declare b uuid:=current_setting('pc.b')::uuid;d date:=current_setting('pc.d')::date;
begin
 update public.organization_modules set enabled=true where organization_id=b and module_key='prepayroll';
 perform public.upsert_personnel_profile(b,'00000000-0000-4000-8000-000000003295','PC-3','Fictitious guard B');
 perform set_config('pc.foreign',public.create_prepayroll_period(b,d,d+1,gen_random_uuid())::text,true);
end $$;
reset role;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003291',true);
-- Two synthetic shifts: one confirmed and one missing both marks.
do $$ declare a uuid:=current_setting('pc.a')::uuid; d date:=current_setting('pc.d')::date;
 g uuid:='00000000-0000-4000-8000-000000003293'; o uuid:='00000000-0000-4000-8000-000000003291';
 s uuid:='92000000-0000-4000-8000-000000003291'; p uuid:='93000000-0000-4000-8000-000000003291';
 i uuid:='a1000000-0000-4000-8000-000000000001'; j uuid:='a1000000-0000-4000-8000-000000000002';
begin
 insert into sv_private.work_shifts(id,organization_id,site_id,post_id,user_id,starts_at,ends_at,time_zone,grace_minutes,created_by)
 values(i,a,s,p,g,d::timestamp at time zone 'UTC',(d+time '01:00') at time zone 'UTC','UTC',5,o),
 (j,a,s,p,g,(d+1)::timestamp at time zone 'UTC',(d+1+time '01:00') at time zone 'UTC','UTC',5,o);
 insert into sv_private.attendance_events(organization_id,shift_id,user_id,kind,request_id,recorded_at,location_status,source)
 values(a,i,g,'in',gen_random_uuid(),d::timestamp at time zone 'UTC','not_configured','online'),
 (a,i,g,'out',gen_random_uuid(),(d+time '01:00') at time zone 'UTC','not_configured','online');
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003291',true);
select set_config('ph.r',public.create_prepayroll_revision(current_setting('pc.a')::uuid,current_setting('pc.period')::uuid,gen_random_uuid())::text,true);
do $$ declare a uuid:=current_setting('pc.a')::uuid;p uuid:=current_setting('pc.period')::uuid;r uuid:=current_setting('ph.r')::uuid;v jsonb;
begin
 v:=public.get_prepayroll_preliminary_report(a,p,r);
 if v->>'privacy_status'<>'suppressed' or v->'summary'<>'null'::jsonb or v->>'state'<>'draft' or v->>'source_status'<>'current' then raise exception 'Small group privacy';end if;
 begin perform public.export_prepayroll_preliminary_report(a,p,r);raise exception 'Draft export';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.list_prepayroll_revision_history(a,p,0);raise exception 'Invalid cursor';exception when invalid_parameter_value then null;end;
 if exists(select 1 from public.list_prepayroll_revision_history(a,p) x where to_jsonb(x) ?| array['projection','worker_id','created_by','actor_id','blocker_count','row_count']) then raise exception 'History leaks details';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003296',true);
select public.decide_prepayroll_revision(current_setting('pc.a')::uuid,current_setting('pc.period')::uuid,current_setting('ph.r')::uuid,'reviewed',gen_random_uuid());
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003291',true);
select public.decide_prepayroll_revision(current_setting('pc.a')::uuid,current_setting('pc.period')::uuid,current_setting('ph.r')::uuid,'authorized_preliminary',gen_random_uuid());
reset role;
create function sv_private.ph_fail_audit() returns trigger language plpgsql set search_path='' as $$
begin if new.entity_type='prepayroll_preliminary_report' then raise exception 'Synthetic audit failure' using errcode='P2104';end if;return new;end $$;
create trigger ph_fail_audit before insert on sv_private.audit_events for each row execute function sv_private.ph_fail_audit();
set local role authenticated;
do $$ begin
 begin perform public.export_prepayroll_preliminary_report(current_setting('pc.a')::uuid,current_setting('pc.period')::uuid,current_setting('ph.r')::uuid);raise exception 'Export without audit';exception when sqlstate 'P2104' then null;end;
end $$;
reset role;
drop trigger ph_fail_audit on sv_private.audit_events;
drop function sv_private.ph_fail_audit();
set local role authenticated;
do $$ declare a uuid:=current_setting('pc.a')::uuid;p uuid:=current_setting('pc.period')::uuid;r uuid:=current_setting('ph.r')::uuid;v jsonb;n uuid;
begin
 v:=public.export_prepayroll_preliminary_report(a,p,r);
 if v->>'state'<>'authorized_preliminary' or v->'summary'<>'null'::jsonb or (v->>'preliminary_only')::boolean is not true then raise exception 'Export contract';end if;
 n:=public.create_prepayroll_revision(a,p,gen_random_uuid());
 if (select count(*) from public.list_prepayroll_revision_history(a,p))<>2 or (select count(*) from public.list_prepayroll_revision_history(a,p,2))<>1 then raise exception 'History cursor';end if;
 if (public.get_prepayroll_preliminary_report(a,p,r)->>'is_latest')::boolean is not false or public.get_prepayroll_preliminary_report(a,p,r)->>'source_status'<>'historical' then raise exception 'Historical version metadata';end if;
 begin perform public.export_prepayroll_preliminary_report(a,p,r);raise exception 'Superseded export';exception when object_not_in_prerequisite_state then null;end;
 perform public.retire_prepayroll_period(a,p);
 if not exists(select 1 from public.list_prepayroll_revision_history(a,p) where period_retired) then raise exception 'Retired history not labelled';end if;
 begin perform public.export_prepayroll_preliminary_report(a,p,n);raise exception 'Retired export';exception when insufficient_privilege then null;end;
end $$;
-- Explicitly synthetic snapshots test privacy independently of source generation:
-- five distinct workers are safe in one state; five shifts by one worker are not.
reset role;
do $$ declare a uuid:=current_setting('pc.a')::uuid;p uuid:=current_setting('pc.page')::uuid;o uuid:='00000000-0000-4000-8000-000000003291';s jsonb;r uuid;
begin
 select jsonb_agg(jsonb_build_object('worker_id',gen_random_uuid(),'state','confirmed','planned_minutes',60,'observed_minutes',60,'has_pending_review',false,'has_conflict',false,'has_pending_substitution',false)) into s from generate_series(1,5);
 insert into sv_private.prepayroll_revisions(organization_id,period_id,revision,created_by,request_id,projection,blocker_count) values(a,p,1,o,gen_random_uuid(),s,0) returning id into r;
 perform set_config('ph.safe',r::text,true);
 select jsonb_agg(jsonb_build_object('worker_id',o,'state','confirmed','planned_minutes',60,'observed_minutes',60,'has_pending_review',false,'has_conflict',false,'has_pending_substitution',false)) into s from generate_series(1,5);
 insert into sv_private.prepayroll_revisions(organization_id,period_id,revision,created_by,request_id,projection,blocker_count) values(a,p,2,o,gen_random_uuid(),s,0) returning id into r;
 perform set_config('ph.repeat',r::text,true);
 select jsonb_agg(jsonb_build_object('worker_id',gen_random_uuid(),'state',case when g=1 then 'missing_both' else 'confirmed' end,'planned_minutes',60,'observed_minutes',case when g=1 then null else 60 end,'has_pending_review',false,'has_conflict',false,'has_pending_substitution',false)) into s from generate_series(1,6) g;
 insert into sv_private.prepayroll_revisions(organization_id,period_id,revision,created_by,request_id,projection,blocker_count) values(a,p,3,o,gen_random_uuid(),s,1) returning id into r;
 perform set_config('ph.smallcell',r::text,true);
end $$;
set local role authenticated;
do $$ declare a uuid:=current_setting('pc.a')::uuid;p uuid:=current_setting('pc.page')::uuid;v jsonb;
begin
 v:=public.get_prepayroll_preliminary_report(a,p,current_setting('ph.safe')::uuid);
 if v->>'privacy_status'<>'ok' or v->'summary'->>'workers'<>'5' or v->'summary'->>'observed_minutes'<>'300' then raise exception 'Safe aggregates %',v;end if;
 if v::text like '%worker_id%' or v::text like '%actor_id%' or v::text like '%shift_id%' then raise exception 'Identifier exposure';end if;
 v:=public.get_prepayroll_preliminary_report(a,p,current_setting('ph.repeat')::uuid);
 if v->'summary'<>'null'::jsonb then raise exception 'Repeated worker counted as separate persons';end if;
 v:=public.get_prepayroll_preliminary_report(a,p,current_setting('ph.smallcell')::uuid);
 if v->'summary'<>'null'::jsonb or v->>'source_status'<>'changed' then raise exception 'Small cell inferable or stale flag missing';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003292',true);
do $$ begin
 begin perform public.list_prepayroll_revision_history(current_setting('pc.a')::uuid,current_setting('pc.period')::uuid);raise exception 'Cross tenant history';exception when insufficient_privilege then null;end;
 begin perform public.get_prepayroll_preliminary_report(current_setting('pc.b')::uuid,current_setting('pc.foreign')::uuid,current_setting('ph.r')::uuid);raise exception 'Cross tenant report';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003297',true);
do $$ begin
 begin perform public.get_prepayroll_preliminary_report(current_setting('pc.a')::uuid,current_setting('pc.period')::uuid,current_setting('ph.r')::uuid);raise exception 'HR report';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare f text;r text;
begin
 if (select count(*) from sv_private.audit_events where organization_id=current_setting('pc.a')::uuid and entity_type='prepayroll_preliminary_report')<>1 then raise exception 'Audit count';end if;
 foreach f in array array['list_prepayroll_revision_history(uuid,uuid,integer)','get_prepayroll_preliminary_report(uuid,uuid,uuid)','export_prepayroll_preliminary_report(uuid,uuid,uuid)'] loop
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'Report ACL';end if;
  end loop;
 end loop;
end $$;
rollback;
select 'F21.04 history, privacy suppression, authorization and atomic export audit passed' as result;
