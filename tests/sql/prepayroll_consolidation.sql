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
-- Synthetic source fixtures deliberately include impossible/contradictory states to test fail-closed projection.
do $$ declare a uuid:=current_setting('pc.a')::uuid;b uuid:=current_setting('pc.b')::uuid;
 d date:=current_setting('pc.d')::date;g uuid:='00000000-0000-4000-8000-000000003293';g2 uuid:='00000000-0000-4000-8000-000000003294';
 gb uuid:='00000000-0000-4000-8000-000000003295';own_id uuid:='00000000-0000-4000-8000-000000003291';
 s uuid:='92000000-0000-4000-8000-000000003291';p uuid:='93000000-0000-4000-8000-000000003291';
 z text;st timestamptz;en timestamptz;n integer;i uuid;u uuid;v_canceled boolean;
begin
 for n in 1..21 loop
  i:=('a1000000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid;
  z:='UTC';st:=(d::timestamp+make_interval(hours=>n-1)) at time zone z;en:=st+interval '45 minutes';
  u:=case when n in (10,17,18,21) then g2 else g end;
  v_canceled:=n in (8,9,14);
  if n=10 then st:=(d::timestamp+interval '8 hours') at time zone z;en:=st+interval '45 minutes';end if;
  if n=16 then z:='America/Tijuana';st:=(d+time '20:00') at time zone z;en:=((d+1)::timestamp) at time zone z;end if;
  if n=17 then z:='America/Tijuana';st:=(d+time '22:00') at time zone z;en:=((d+1)+time '06:00') at time zone z;end if;
  if n=18 then z:='America/Tijuana';st:=((d+1)+time '06:00') at time zone z;en:=st+interval '1 hour';end if;
  if n=19 then continue;end if; -- foreign fixture below
  insert into sv_private.work_shifts(id,organization_id,site_id,post_id,user_id,starts_at,ends_at,time_zone,grace_minutes,created_by,cancelled_at,cancelled_by)
  values(i,a,s,p,u,st,en,z,5,own_id,case when v_canceled then now() end,case when v_canceled then own_id end);
  if n in (1,2,5,10,12,13,14,15,16,17) then
   insert into sv_private.attendance_events(organization_id,shift_id,user_id,kind,request_id,recorded_at,location_status,source)
   values(a,i,u,'in',gen_random_uuid(),st,'not_configured',case when n=10 then 'offline_reviewed' else 'online' end);
  end if;
  if n in (1,5,10,11,12,13,14,15,16,17) then
   insert into sv_private.attendance_events(organization_id,shift_id,user_id,kind,request_id,recorded_at,location_status,source)
   values(a,i,u,'out',gen_random_uuid(),case when n=12 then st-interval '1 minute' when n=15 then st+interval '25 hours' else en end,'not_configured',case when n=10 then 'offline_reviewed' else 'online' end);
  end if;
  if n in (4,5,21) then
   insert into sv_private.attendance_operations(organization_id,user_id,shift_id,request_id,kind,captured_at,received_at,status,reason)
   values(a,u,i,gen_random_uuid(),'in',st,st+interval '1 minute',
    case n when 4 then 'pending_review' when 5 then 'conflict' else 'rejected' end,
    case n when 4 then 'offline' when 5 then 'already_marked' else 'window' end);
  end if;
  if n in (6,7,13) then
   insert into sv_private.shift_absences(organization_id,site_id,post_id,shift_id,user_id,category,recorded_by,withdrawn_at,withdrawn_by)
   values(a,s,p,i,u,'incapacity',own_id,case when n=7 then now() end,case when n=7 then own_id end);
  end if;
 end loop;
 insert into sv_private.shift_substitutions(organization_id,site_id,post_id,original_shift_id,original_user_id,replacement_user_id,reason,status,requested_by,decided_by,decided_at,replacement_shift_id)
 values(a,s,p,'a1000000-0000-4000-8000-000000000009',g,g2,'operational','approved',own_id,own_id,now(),'a1000000-0000-4000-8000-000000000010');
 insert into sv_private.shift_substitutions(organization_id,site_id,post_id,original_shift_id,original_user_id,replacement_user_id,reason,requested_by)
 values(a,s,p,'a1000000-0000-4000-8000-000000000020',g,g2,'operational',own_id);
 insert into sv_private.work_shifts(id,organization_id,site_id,post_id,user_id,starts_at,ends_at,time_zone,grace_minutes,created_by)
 values('a1000000-0000-4000-8000-000000000019',b,'92000000-0000-4000-8000-000000003292','93000000-0000-4000-8000-000000003292',gb,
 d::timestamp at time zone 'UTC',(d+time '01:00') at time zone 'UTC','UTC',5,'00000000-0000-4000-8000-000000003292');
 for n in 100..154 loop
  st:=((d+3)::timestamp+make_interval(mins=>(n-100)*15)) at time zone 'UTC';
  insert into sv_private.work_shifts(id,organization_id,site_id,post_id,user_id,starts_at,ends_at,time_zone,grace_minutes,created_by)
  values(('a1000000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid,a,s,p,g,st,st+interval '10 minutes','UTC',5,own_id);
 end loop;
 insert into sv_private.work_shifts(id,organization_id,site_id,post_id,user_id,starts_at,ends_at,time_zone,grace_minutes,created_by) values
 ('a1000000-0000-4000-8000-000000000201',a,s,p,g,(current_date+2)::timestamp at time zone 'UTC',(current_date+2+time '02:00') at time zone 'UTC','UTC',5,own_id),
 ('a1000000-0000-4000-8000-000000000202',a,s,p,g,statement_timestamp()-interval '10 minutes',statement_timestamp()+interval '10 minutes','UTC',5,own_id),
 ('a1000000-0000-4000-8000-000000000203',a,s,p,g2,statement_timestamp()-interval '10 minutes',statement_timestamp()+interval '10 minutes','UTC',5,own_id);
 insert into sv_private.attendance_events(organization_id,shift_id,user_id,kind,request_id,recorded_at,location_status)
 values(a,'a1000000-0000-4000-8000-000000000203',g2,'in',gen_random_uuid(),statement_timestamp()-interval '5 minutes','not_configured');
end $$;
select set_config('pc.audit_count',(select count(*)::text from sv_private.audit_events),true);
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003296',true);
do $$ declare a uuid:=current_setting('pc.a')::uuid;b uuid:=current_setting('pc.b')::uuid;p uuid:=current_setting('pc.period')::uuid;
 e uuid:=current_setting('pc.empty')::uuid;j uuid:=current_setting('pc.next')::uuid;q uuid:=current_setting('pc.page')::uuid;
 r record;n integer;k uuid;expected text;cnt integer;
begin
 if (select count(*) from public.list_prepayroll_consolidation(a,p))<>19 then raise exception 'Period cardinality';end if;
 for n,expected in select * from (values (1,'confirmed'),(2,'missing_exit'),(3,'missing_both'),(4,'review_required'),(5,'review_required'),
 (6,'absence_declared'),(7,'missing_both'),(8,'cancelled'),(9,'replaced'),(10,'confirmed'),(11,'missing_entry'),(12,'inconsistent'),(13,'inconsistent'),(14,'inconsistent'),(15,'inconsistent'),(16,'confirmed'),(17,'confirmed'),(20,'review_required'),(21,'missing_both')) x loop
  k:=('a1000000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid;
  select * into r from public.list_prepayroll_consolidation(a,p) x where x.shift_id=k;
  if not found or r.state is distinct from expected then raise exception 'Projection % expected % got %',n,expected,r.state;end if;
  if (r.observed_minutes is not null) is distinct from (expected='confirmed') then raise exception 'Unknown converted to duration %',n;end if;
  if n in (8,9,14) and r.planned_minutes is not null then raise exception 'Cancelled planned minutes %',n;end if;
  if n in (1,10) and r.observed_minutes is distinct from 45 then raise exception 'Confirmed elapsed %',n;end if;
  if n=4 and not r.has_pending_review or n=5 and not r.has_conflict or n=20 and not r.has_pending_substitution then raise exception 'Missing review flag %',n;end if;
  if n=6 and not r.has_declared_absence or n=7 and r.has_declared_absence then raise exception 'Absence flag %',n;end if;
  if n=16 and r.spans_period_end or n=17 and not r.spans_period_end then raise exception 'Local midnight boundary %',n;end if;
 end loop;
 if (select count(*) from public.list_prepayroll_consolidation(a,j))<>1 or not exists(select 1 from public.list_prepayroll_consolidation(a,j) x where x.shift_id='a1000000-0000-4000-8000-000000000018') then raise exception 'No duplicated overnight';end if;
 if exists(select 1 from public.list_prepayroll_consolidation(a,e)) then raise exception 'Empty period fabricated rows';end if;
 if exists(select 1 from public.list_prepayroll_consolidation(a,p) x where (select count(*) from jsonb_object_keys(to_jsonb(x)))<>12 or to_jsonb(x) ?| array['email','display_name','employee_number','category','reason','request_id','latitude','longitude','entry_at','exit_at','amount','time_zone']) then raise exception 'Privacy projection';end if;
 if (select count(*) from public.list_prepayroll_consolidation(a,q))<>51 then raise exception 'Page size';end if;
 select max(x.shift_id::text)::uuid into k from public.list_prepayroll_consolidation(a,q) x;
 if (select count(*) from public.list_prepayroll_consolidation(a,q,k))<>4 then raise exception 'Cursor';end if;
 if not exists(select 1 from public.list_prepayroll_consolidation(a,current_setting('pc.future')::uuid) x where x.state='scheduled' and x.observed_minutes is null) then raise exception 'Future status';end if;
 if (select count(*) from public.list_prepayroll_consolidation(a,current_setting('pc.today')::uuid) x where x.state in ('awaiting_entry','in_progress') and x.observed_minutes is null)<>2 then raise exception 'Current status';end if;
 begin perform public.list_prepayroll_consolidation(a,current_setting('pc.foreign')::uuid);raise exception 'Foreign period';exception when insufficient_privilege then null;end;
 begin perform public.list_prepayroll_consolidation(b,current_setting('pc.foreign')::uuid);raise exception 'Foreign organization';exception when insufficient_privilege then null;end;
 begin perform public.list_prepayroll_consolidation(a,null);raise exception 'Null period';exception when insufficient_privilege then null;end;
end $$;
-- Reads neither mutate source rows nor issue an export/audit event.
reset role;
do $$ begin
 if (select count(*) from sv_private.audit_events)<>current_setting('pc.audit_count')::bigint then raise exception 'Read caused side effects';end if;
end $$;
set local role authenticated;
do $$ declare a uuid:=current_setting('pc.a')::uuid;p uuid:=current_setting('pc.period')::uuid;u uuid;
begin
 foreach u in array array['00000000-0000-4000-8000-000000003293'::uuid,'00000000-0000-4000-8000-000000003297'::uuid,'00000000-0000-4000-8000-000000003298'::uuid,'00000000-0000-4000-8000-000000003299'::uuid] loop
  perform set_config('request.jwt.claim.sub',u::text,true);
  begin perform public.list_prepayroll_consolidation(a,p);raise exception 'Unauthorized role';exception when insufficient_privilege then null;end;
 end loop;
end $$;
reset role;
update public.organization_members set status='suspended' where organization_id=current_setting('pc.a')::uuid and user_id='00000000-0000-4000-8000-000000003296';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003296',true);
do $$ begin
 begin perform public.list_prepayroll_consolidation(current_setting('pc.a')::uuid,current_setting('pc.period')::uuid);raise exception 'Suspended';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003291',true);
do $$ declare a uuid:=current_setting('pc.a')::uuid;p uuid:=current_setting('pc.period')::uuid;
begin
 perform public.retire_prepayroll_period(a,p);
 begin perform public.list_prepayroll_consolidation(a,p);raise exception 'Retired period';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=false where organization_id=a and module_key='prepayroll';
 begin perform public.list_prepayroll_consolidation(a,current_setting('pc.next')::uuid);raise exception 'Disabled module';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare r text;f regprocedure:=to_regprocedure('public.list_prepayroll_consolidation(uuid,uuid,uuid)');t text;
begin
 if not exists(select 1 from pg_proc p where p.oid=f and p.prosecdef and p.provolatile='s' and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'Insecure RPC';end if;
 foreach r in array array['anon','authenticated','service_role'] loop
  if has_function_privilege(r,f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'Grant %',r;end if;
  foreach t in array array['work_shifts','attendance_events','attendance_operations','shift_absences','shift_substitutions','shift_handovers','prepayroll_periods'] loop
   if has_table_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') or has_any_column_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Exposed source % %',r,t;end if;
  end loop;
 end loop;
end $$;
rollback;
select 'F21.02 provisional consolidation, required review/missing data, local date boundaries, pagination, privacy, role isolation and read-only contract passed' as result;
