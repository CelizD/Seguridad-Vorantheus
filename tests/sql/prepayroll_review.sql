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
do $$ declare a uuid:=current_setting('pc.a')::uuid;p uuid:=current_setting('pc.period')::uuid;
 r uuid;k uuid:=gen_random_uuid();v jsonb;
begin
 r:=public.create_prepayroll_revision(a,p,k);
 if public.create_prepayroll_revision(a,p,k)<>r then raise exception 'Replay';end if;
 begin perform public.create_prepayroll_revision(a,current_setting('pc.next')::uuid,k);raise exception 'Conflicting replay';exception when unique_violation then null;end;
 v:=public.get_prepayroll_revision(a,p);
 if v->>'state'<>'draft' or (v->>'row_count')::integer<>1 or (v->>'blocker_count')::integer<>0 or not (v->>'projection_current')::boolean then raise exception 'Draft metadata %',v;end if;
 if (select count(*) from public.list_prepayroll_revision_rows(a,p,r))<>1 then raise exception 'Rows missing';end if;
 if exists(select 1 from public.list_prepayroll_revision_rows(a,p,r) x where x ?| array['amount','salary','email','latitude','longitude']) then raise exception 'Sensitive projection';end if;
 begin perform public.decide_prepayroll_revision(a,p,r,'reviewed',gen_random_uuid());raise exception 'Self review';exception when insufficient_privilege then null;end;
 begin perform public.decide_prepayroll_revision(a,p,r,'authorized_preliminary',gen_random_uuid());raise exception 'No review';exception when object_not_in_prerequisite_state then null;end;
 perform set_config('pr.r',r::text,true);
 perform set_config('pr.blocked',public.create_prepayroll_revision(a,current_setting('pc.next')::uuid,gen_random_uuid())::text,true);
 perform set_config('pr.empty',public.create_prepayroll_revision(a,current_setting('pc.empty')::uuid,gen_random_uuid())::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003296',true);
do $$ declare a uuid:=current_setting('pc.a')::uuid;p uuid:=current_setting('pc.period')::uuid;r uuid:=current_setting('pr.r')::uuid;
 k uuid:=gen_random_uuid();d uuid;
begin
 begin perform public.decide_prepayroll_revision(a,current_setting('pc.next')::uuid,current_setting('pr.blocked')::uuid,'reviewed',gen_random_uuid());raise exception 'Missing marks approved';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.decide_prepayroll_revision(a,current_setting('pc.empty')::uuid,current_setting('pr.empty')::uuid,'reviewed',gen_random_uuid());raise exception 'Empty approved';exception when object_not_in_prerequisite_state then null;end;
 perform public.decide_prepayroll_revision(a,current_setting('pc.next')::uuid,current_setting('pr.blocked')::uuid,'rejected',gen_random_uuid());
 d:=public.decide_prepayroll_revision(a,p,r,'reviewed',k);
 if public.decide_prepayroll_revision(a,p,r,'reviewed',k)<>d then raise exception 'Review replay';end if;
 begin perform public.decide_prepayroll_revision(a,p,r,'rejected',k);raise exception 'Review replay changed';exception when unique_violation then null;end;
 begin perform public.decide_prepayroll_revision(a,p,r,'authorized_preliminary',gen_random_uuid());raise exception 'Self authorization';exception when insufficient_privilege then null;end;
end $$;
reset role;
create function sv_private.pr_fail_audit() returns trigger language plpgsql set search_path='' as $$
begin
 if new.entity_type='prepayroll_revision' and new.action='authorized_preliminary' then raise exception 'Synthetic audit outage' using errcode='P2103';end if;
 return new;
end $$;
create trigger pr_fail_audit before insert on sv_private.audit_events for each row execute function sv_private.pr_fail_audit();
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003291',true);
do $$ declare a uuid:=current_setting('pc.a')::uuid;p uuid:=current_setting('pc.period')::uuid;
begin
 begin perform public.decide_prepayroll_revision(a,p,current_setting('pr.r')::uuid,'authorized_preliminary',gen_random_uuid());raise exception 'Authorized without audit';exception when sqlstate 'P2103' then null;end;
 if public.get_prepayroll_revision(a,p)->>'state'<>'reviewed' then raise exception 'Decision rollback failed';end if;
end $$;
reset role;
drop trigger pr_fail_audit on sv_private.audit_events;
drop function sv_private.pr_fail_audit();
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003291',true);
do $$ declare a uuid:=current_setting('pc.a')::uuid;p uuid:=current_setting('pc.period')::uuid;r uuid:=current_setting('pr.r')::uuid;
 k uuid:=gen_random_uuid();d uuid;
begin
 d:=public.decide_prepayroll_revision(a,p,r,'authorized_preliminary',k);
 if public.decide_prepayroll_revision(a,p,r,'authorized_preliminary',k)<>d then raise exception 'Authorization replay';end if;
 if public.get_prepayroll_revision(a,p)->>'state'<>'authorized_preliminary' then raise exception 'Authorization state';end if;
 perform set_config('pr.r2',public.create_prepayroll_revision(a,p,gen_random_uuid())::text,true);
 begin perform public.list_prepayroll_revision_rows(a,p,r);raise exception 'Historical rows exposed';exception when insufficient_privilege then null;end;
 begin perform public.decide_prepayroll_revision(a,p,r,'authorized_preliminary',gen_random_uuid());raise exception 'Superseded';exception when serialization_failure then null;end;
end $$;
-- Changing a source after snapshot must force a fresh revision, not alter snapshot.
reset role;
do $$ declare a uuid:=current_setting('pc.a')::uuid;d date:=current_setting('pc.d')::date;
begin
 insert into sv_private.work_shifts(id,organization_id,site_id,post_id,user_id,starts_at,ends_at,time_zone,grace_minutes,created_by)
 values('a1000000-0000-4000-8000-000000000003',a,'92000000-0000-4000-8000-000000003291','93000000-0000-4000-8000-000000003291',
 '00000000-0000-4000-8000-000000003294',(d+time '02:00') at time zone 'UTC',(d+time '03:00') at time zone 'UTC','UTC',5,'00000000-0000-4000-8000-000000003291');
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003296',true);
do $$ declare a uuid:=current_setting('pc.a')::uuid;p uuid:=current_setting('pc.period')::uuid;r uuid:=current_setting('pr.r2')::uuid;
begin
 if (public.get_prepayroll_revision(a,p)->>'projection_current')::boolean then raise exception 'Stale revision shown as current';end if;
 begin perform public.decide_prepayroll_revision(a,p,r,'reviewed',gen_random_uuid());raise exception 'Changed sources accepted';exception when serialization_failure then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003292',true);
do $$ begin
 begin perform public.get_prepayroll_revision(current_setting('pc.a')::uuid,current_setting('pc.period')::uuid);raise exception 'Foreign read';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003297',true);
do $$ begin
 begin perform public.create_prepayroll_revision(current_setting('pc.a')::uuid,current_setting('pc.period')::uuid,gen_random_uuid());raise exception 'HR not yet authorized';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare f text;r text;t text;
begin
 foreach f in array array['create_prepayroll_revision(uuid,uuid,uuid)','decide_prepayroll_revision(uuid,uuid,uuid,text,uuid)','get_prepayroll_revision(uuid,uuid)','list_prepayroll_revision_rows(uuid,uuid,uuid,uuid)'] loop
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'Unexpected RPC grant';end if;
  end loop;
 end loop;
 foreach t in array array['prepayroll_revisions','prepayroll_decisions','prepayroll_revision_fences'] loop
  if not exists(select 1 from pg_class where oid=to_regclass('sv_private.'||t) and relrowsecurity) then raise exception 'Missing RLS';end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_table_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') or has_any_column_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Exposed table';end if;
  end loop;
 end loop;
 if (select count(*) from sv_private.prepayroll_decisions where organization_id=current_setting('pc.a')::uuid)<>3 then raise exception 'Decision cardinality';end if;
 if (select count(*) from sv_private.audit_events where organization_id=current_setting('pc.a')::uuid and entity_type='prepayroll_revision')<>7 then raise exception 'Audit cardinality';end if;
 begin update sv_private.prepayroll_revisions set blocker_count=0 where id=current_setting('pr.r')::uuid;raise exception 'Editable revision';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.prepayroll_decisions where revision_id=current_setting('pr.r')::uuid;raise exception 'Editable decision';exception when object_not_in_prerequisite_state then null;end;
end $$;
rollback;
select 'F21.03 preliminary review, independent authorization, stale sources, replay, RLS and immutable audit passed' as result;
