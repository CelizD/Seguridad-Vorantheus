\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000091','hp-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000092','hp-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000093','hp-guard@example.test',now()),
('00000000-0000-4000-8000-000000000094','hp-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000095','hp-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000000096','hp-monitor@example.test',now());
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
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000094','guard'),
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
-- One administrative declaration must not count as an attendance event.
do $$
declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;p uuid:=current_setting('hp.post')::uuid;
 g uuid:='00000000-0000-4000-8000-000000000093'; b uuid:='00000000-0000-4000-8000-000000000094';
 t timestamp:=clock_timestamp() at time zone 'UTC'; slot timestamp:=date_trunc('hour',t)+interval '1 hour';s uuid;f uuid;r uuid;
begin
 perform public.upsert_personnel_profile(a,g,'HP-93','Guard Fictitious');perform public.set_personnel_post(a,g,p,true);
 perform public.upsert_personnel_profile(a,b,'HP-94','Second Guard');perform public.set_personnel_post(a,b,p,true);
 s:=public.schedule_work_shift(a,g,p,t-interval '10 minutes',t+interval '2 hours','UTC',5);
 f:=public.schedule_work_shift(a,g,p,(current_date+2)+time '08:00',(current_date+2)+time '10:00','UTC',5);
 perform public.set_coverage_target(a,si,p,1);
 perform public.set_coverage_weekly_slot(a,si,p,extract(isodow from slot)::int,extract(hour from slot)::int,'UTC',2);
 r:=public.record_shift_absence(a,s,'leave');
 perform set_config('hp.active',s::text,true);perform set_config('hp.future',f::text,true);
 perform set_config('hp.abs',r::text,true);perform set_config('hp.slot',slot::text,true);
 perform set_config('hp.start_date',(t-interval '10 minutes')::date::text,true);
 if not exists(select 1 from public.coverage_forecast(a,si,p,slot::date) x where x.local_start=slot and x.rule_source='weekly' and x.required_count=2 and x.scheduled_min=0 and x.planned_gap=2) then raise exception 'Weekly absence gap';end if;
 if (select confirmed_now from public.coverage_overview(a,si,0)) is distinct from 0::bigint then raise exception 'Declaration fabricated presence';end if;
end $$;
-- A real mark may arrive after the administrative declaration; it takes precedence.
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
select public.submit_attendance_operation(current_setting('hp.a')::uuid,current_setting('hp.active')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$
declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;p uuid:=current_setting('hp.post')::uuid;
 s uuid:=current_setting('hp.active')::uuid;slot timestamp:=current_setting('hp.slot')::timestamp;d date:=current_setting('hp.start_date')::date;
begin
 if not exists(select 1 from public.list_shift_absences(a,si,d,d) x where x.shift_id=s and x.state='conflict' and x.total_conflicts=1 and not x.can_record and not x.can_substitute) then raise exception 'Evidence conflict not surfaced';end if;
 if not exists(select 1 from public.coverage_forecast(a,si,p,slot::date) x where x.local_start=slot and x.required_count=2 and x.scheduled_min=1 and x.planned_gap=1) then raise exception 'Attendance did not restore projection';end if;
 if (select confirmed_now from public.coverage_overview(a,si,0)) is distinct from 1::bigint then raise exception 'Attendance not reflected';end if;
 perform public.record_shift_absence(a,current_setting('hp.future')::uuid,'other');
 perform set_config('hp.request',public.request_shift_substitution(a,current_setting('hp.future')::uuid,'00000000-0000-4000-8000-000000000094','absence')::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$
declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;p uuid:=current_setting('hp.post')::uuid;d date:=current_date+2;
 n uuid;f uuid:=current_setting('hp.future')::uuid;
begin
 n:=public.decide_shift_substitution(a,current_setting('hp.request')::uuid,true);
 if not exists(select 1 from public.list_shift_absences(a,si,d,d) x where x.shift_id=f and x.state='replaced') then raise exception 'Replacement not visible';end if;
 if not exists(select 1 from public.coverage_forecast(a,si,p,d) x where x.local_start=d+time '08:00' and x.scheduled_min=1 and x.planned_gap=0) then raise exception 'Replacement did not fill gap';end if;
 perform public.record_shift_absence(a,n,'leave');
 if not exists(select 1 from public.coverage_forecast(a,si,p,d) x where x.local_start=d+time '08:00' and x.scheduled_min=0 and x.planned_gap=1) then raise exception 'Absent replacement counted';end if;
 perform public.withdraw_shift_absence(a,current_setting('hp.abs')::uuid);
end $$;
-- Verify scope on every read surface; monitor reads aggregates, not personnel absence history.
do $$
declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;p uuid:=current_setting('hp.post')::uuid;actor text;can_read boolean;can_detail boolean;
begin
 foreach actor in array array['091','092','093','094','095','096'] loop
  perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000'||actor,true);
  can_read:=actor in ('091','095','096');can_detail:=actor in ('091','095');
  begin perform public.coverage_overview(a,si,0);if not can_read then raise exception 'Unauthorized coverage %',actor;end if;exception when insufficient_privilege then if can_read then raise;end if;end;
  begin perform public.coverage_forecast(a,si,p,current_date);if not can_read then raise exception 'Unauthorized forecast %',actor;end if;exception when insufficient_privilege then if can_read then raise;end if;end;
  begin perform public.list_shift_absences(a,si,current_date,current_date+2);if not can_detail then raise exception 'Unauthorized absence detail %',actor;end if;exception when insufficient_privilege then if can_detail then raise;end if;end;
  begin perform public.list_shift_substitutions(a,si);if not can_detail then raise exception 'Unauthorized substitution detail %',actor;end if;exception when insufficient_privilege then if can_detail then raise;end if;end;
 end loop;
end $$;
reset role;
delete from public.site_assignments where organization_id=current_setting('hp.a')::uuid and site_id=current_setting('hp.site')::uuid and user_id='00000000-0000-4000-8000-000000000095';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;p uuid:=current_setting('hp.post')::uuid;
begin
 begin perform public.coverage_forecast(a,si,p,current_date);raise exception 'Revoked forecast';exception when insufficient_privilege then null;end;
 begin perform public.list_shift_absences(a,si,current_date,current_date+2);raise exception 'Revoked absences';exception when insufficient_privilege then null;end;
 begin perform public.list_shift_substitutions(a,si);raise exception 'Revoked substitutions';exception when insufficient_privilege then null;end;
end $$;
reset role;
update public.organization_modules set enabled=false where organization_id=current_setting('hp.a')::uuid and module_key='monitoring';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;p uuid:=current_setting('hp.post')::uuid;
begin
 begin perform public.coverage_overview(a,si,0);raise exception 'Disabled coverage';exception when insufficient_privilege then null;end;
 begin perform public.coverage_forecast(a,si,p,current_date);raise exception 'Disabled forecast';exception when insufficient_privilege then null;end;
 begin perform public.list_shift_absences(a,si,current_date,current_date+2);raise exception 'Disabled absence read';exception when insufficient_privilege then null;end;
 begin perform public.record_shift_absence(a,current_setting('hp.future')::uuid,'leave');raise exception 'Disabled absence write';exception when insufficient_privilege then null;end;
 begin perform public.withdraw_shift_absence(a,current_setting('hp.abs')::uuid);raise exception 'Disabled withdrawal';exception when insufficient_privilege then null;end;
 begin perform public.list_shift_substitutions(a,si);raise exception 'Disabled substitution read';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('hp.a')::uuid;
begin
 if (select count(*) from sv_private.attendance_events where organization_id=a)<>1 then raise exception 'Unexpected official marks';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='shift_absence' and (details ? 'category' or details ? 'diagnosis')) then raise exception 'Sensitive absence category leaked to audit';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='shift_absence')<>4 then raise exception 'Absence history incorrect';end if;
end $$;
rollback;
select 'F07.05 integrated coverage checks passed' as result;
