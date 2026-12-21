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
-- The same sandbox fixture is rolled back at test end.
select set_config('fi.a',current_setting('pc.a'),true);
select set_config('fi.p',current_setting('pc.period'),true);
select set_config('fi.empty',current_setting('pc.empty'),true);
select set_config('fi.r',public.create_prepayroll_revision(current_setting('fi.a')::uuid,current_setting('fi.p')::uuid,gen_random_uuid())::text,true);
select set_config('fi.limited',public.create_prepayroll_revision(current_setting('fi.a')::uuid,current_setting('fi.empty')::uuid,gen_random_uuid())::text,true);
reset role;
-- Defense-in-depth trigger rejects erroneous internal writes, independent of RPC checks.
do $$ declare a uuid:=current_setting('fi.a')::uuid;r uuid:=current_setting('fi.r')::uuid;o uuid:='00000000-0000-4000-8000-000000003291';
begin
 begin insert into sv_private.prepayroll_decisions(organization_id,revision_id,step,decision,actor_id,request_id)
  values(a,r,1,'reviewed',o,gen_random_uuid());raise exception 'Internal self review allowed';exception when insufficient_privilege then null;end;
 begin insert into sv_private.prepayroll_decisions(organization_id,revision_id,step,decision,actor_id,request_id)
  values(a,r,2,'authorized_preliminary',o,gen_random_uuid());raise exception 'Internal authorization without review';exception when object_not_in_prerequisite_state then null;end;
 begin insert into sv_private.prepayroll_revisions(organization_id,period_id,revision,created_by,request_id,projection,blocker_count)
  values(a,current_setting('fi.p')::uuid,100,o,gen_random_uuid(),'[{"state":"missing_both","has_pending_review":false,"has_pending_substitution":false,"has_conflict":false}]'::jsonb,0);
  raise exception 'Forged blocker count';exception when check_violation then null;end;
 if sv_private.prepayroll_blockers('[{},{"state":"confirmed"},{"state":"confirmed","has_pending_review":"false","has_conflict":false,"has_pending_substitution":false},{"state":"confirmed","has_pending_review":null,"has_conflict":false,"has_pending_substitution":false}]'::jsonb)<>4 then raise exception 'Malformed blocker fields treated as clean';end if;
 begin insert into sv_private.prepayroll_revisions(organization_id,period_id,revision,created_by,request_id,projection,blocker_count)
  values(a,current_setting('fi.p')::uuid,101,o,gen_random_uuid(),'[{}]'::jsonb,0);
  raise exception 'Malformed clean snapshot allowed';exception when check_violation then null;end;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003296',true);
select public.decide_prepayroll_revision(current_setting('fi.a')::uuid,current_setting('fi.p')::uuid,current_setting('fi.r')::uuid,'reviewed',gen_random_uuid());
reset role;
do $$ declare a uuid:=current_setting('fi.a')::uuid;r uuid:=current_setting('fi.r')::uuid;u uuid:='00000000-0000-4000-8000-000000003296';
begin
 begin insert into sv_private.prepayroll_decisions(organization_id,revision_id,step,decision,actor_id,request_id)
  values(a,r,2,'authorized_preliminary',u,gen_random_uuid());raise exception 'Internal self authorization allowed';exception when insufficient_privilege then null;end;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003291',true);
select public.decide_prepayroll_revision(current_setting('fi.a')::uuid,current_setting('fi.p')::uuid,current_setting('fi.r')::uuid,'authorized_preliminary',gen_random_uuid());
do $$ declare a uuid:=current_setting('fi.a')::uuid;p uuid:=current_setting('fi.p')::uuid;r uuid:=current_setting('fi.r')::uuid;v jsonb;
begin
 v:=public.get_prepayroll_revision(a,p);
 if v->>'state'<>'authorized_preliminary' or v->>'source_status' is distinct from 'current' or (v->>'projection_current')::boolean is not true then raise exception 'Current state';end if;
 v:=public.export_prepayroll_preliminary_report(a,p,r);
 if v->>'source_status' is distinct from 'current' or v->'summary' is distinct from 'null'::jsonb then raise exception 'Export privacy';end if;
end $$;
-- An already authorized snapshot must also fail closed if its source grows past the limit.
reset role;
savepoint fi_authorized_cap;
do $$ declare a uuid:=current_setting('fi.a')::uuid;d date:=current_setting('pc.d')::date;
begin
 insert into sv_private.work_shifts(organization_id,site_id,post_id,user_id,starts_at,ends_at,time_zone,grace_minutes,created_by)
 select a,'92000000-0000-4000-8000-000000003291','93000000-0000-4000-8000-000000003291',
 '00000000-0000-4000-8000-000000003293',(d::timestamp+make_interval(mins=>i)) at time zone 'UTC',
 (d::timestamp+make_interval(mins=>i+1)) at time zone 'UTC','UTC',0,'00000000-0000-4000-8000-000000003291'
 from generate_series(120,1119) i;
end $$;
set local role authenticated;
do $$ declare a uuid:=current_setting('fi.a')::uuid;p uuid:=current_setting('fi.p')::uuid;r uuid:=current_setting('fi.r')::uuid;
begin
 if public.get_prepayroll_preliminary_report(a,p,r)->>'source_status' is distinct from 'limit_exceeded' then raise exception 'Authorized cap not indicated';end if;
 begin perform public.export_prepayroll_preliminary_report(a,p,r);raise exception 'Authorized cap export allowed';exception when program_limit_exceeded then null;end;
end $$;
rollback to savepoint fi_authorized_cap;
release savepoint fi_authorized_cap;
-- Seed one late missing-mark record and 1001 shifts in a separate period. No real worker data.
reset role;
do $$ declare a uuid:=current_setting('fi.a')::uuid;d date:=current_setting('pc.d')::date;
 g uuid:='00000000-0000-4000-8000-000000003293';o uuid:='00000000-0000-4000-8000-000000003291';
 s uuid:='92000000-0000-4000-8000-000000003291';p uuid:='93000000-0000-4000-8000-000000003291';
begin
 insert into sv_private.work_shifts(organization_id,site_id,post_id,user_id,starts_at,ends_at,time_zone,grace_minutes,created_by)
 values(a,s,p,g,(d+time '02:00') at time zone 'UTC',(d+time '03:00') at time zone 'UTC','UTC',5,o);
 insert into sv_private.work_shifts(organization_id,site_id,post_id,user_id,starts_at,ends_at,time_zone,grace_minutes,created_by)
 select a,s,p,g,((d+2)::timestamp+make_interval(mins=>i)) at time zone 'UTC',((d+2)::timestamp+make_interval(mins=>i+1)) at time zone 'UTC','UTC',0,o
 from generate_series(0,1000) i;
end $$;
set local role authenticated;
do $$ declare a uuid:=current_setting('fi.a')::uuid;p uuid:=current_setting('fi.p')::uuid;r uuid:=current_setting('fi.r')::uuid;
 e uuid:=current_setting('fi.empty')::uuid;er uuid:=current_setting('fi.limited')::uuid;v jsonb;
begin
 v:=public.get_prepayroll_revision(a,p);
 if v->>'source_status' is distinct from 'changed' or (v->>'projection_current')::boolean is not false then raise exception 'Missing stale indicator';end if;
 if public.get_prepayroll_preliminary_report(a,p,r)->>'source_status'<>'changed' then raise exception 'Stale historical report';end if;
 begin perform public.export_prepayroll_preliminary_report(a,p,r);raise exception 'Stale export accepted';exception when serialization_failure then null;end;
 v:=public.get_prepayroll_revision(a,e);
 if v->>'source_status' is distinct from 'limit_exceeded' or (v->>'projection_current')::boolean is not false then raise exception 'Source cap indicator %',v;end if;
 if public.get_prepayroll_preliminary_report(a,e,er)->>'source_status'<>'limit_exceeded' then raise exception 'Report cap indicator';end if;
 begin perform public.create_prepayroll_revision(a,e,gen_random_uuid());raise exception 'Truncated snapshot accepted';exception when program_limit_exceeded then null;end;
 if (select count(*) from public.list_prepayroll_revision_history(a,e))<>1 then raise exception 'Cap failure created revision';end if;
 perform set_config('fi.new',public.create_prepayroll_revision(a,p,gen_random_uuid())::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003296',true);
do $$ declare a uuid:=current_setting('fi.a')::uuid;p uuid:=current_setting('fi.p')::uuid;r uuid:=current_setting('fi.new')::uuid;
begin
 begin perform public.decide_prepayroll_revision(a,p,r,'reviewed',gen_random_uuid());raise exception 'Blocked review accepted';exception when object_not_in_prerequisite_state then null;end;
 perform public.decide_prepayroll_revision(a,p,r,'rejected',gen_random_uuid());
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003291',true);
select public.retire_prepayroll_period(current_setting('fi.a')::uuid,current_setting('fi.p')::uuid);
do $$ declare a uuid:=current_setting('fi.a')::uuid;p uuid:=current_setting('fi.p')::uuid;r uuid:=current_setting('fi.r')::uuid;
begin
 if public.get_prepayroll_preliminary_report(a,p,r)->>'source_status'<>'historical' then raise exception 'Retired source not historical';end if;
 if (select count(*) from public.list_prepayroll_revision_history(a,p) where period_retired)<>2 then raise exception 'Retired version history';end if;
 update public.organization_modules set enabled=false where organization_id=a and module_key='prepayroll';
 begin perform public.list_prepayroll_revision_history(a,p);raise exception 'Disabled history';exception when insufficient_privilege then null;end;
 begin perform public.get_prepayroll_preliminary_report(a,p,r);raise exception 'Disabled report';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('fi.a')::uuid;
begin
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='prepayroll_preliminary_report')<>1 then raise exception 'Failed exporter emitted audit';end if;
 if (select count(*) from sv_private.prepayroll_revisions where organization_id=a)<>3 then raise exception 'Revision count';end if;
 if (select count(*) from sv_private.prepayroll_decisions where organization_id=a)<>3 then raise exception 'Decision count';end if;
 if (select count(*) from sv_private.attendance_events where organization_id=a)<>2 then raise exception 'Attendance source modified';end if;
end $$;
rollback;
select 'F21.05 integral: guarded decisions, freshness, limit, retirement, privacy, audit and untouched attendance passed' as result;
