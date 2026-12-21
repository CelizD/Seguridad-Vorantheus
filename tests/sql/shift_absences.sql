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
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;p uuid:=current_setting('hp.post')::uuid;
 g uuid:='00000000-0000-4000-8000-000000000093';b uuid:='00000000-0000-4000-8000-000000000094';d date:=current_date+1;s uuid;
begin
 perform public.upsert_personnel_profile(a,g,'HP-93','Guard Fictitious');perform public.set_personnel_post(a,g,p,true);
 perform public.upsert_personnel_profile(a,b,'HP-94','Second Guard');perform public.set_personnel_post(a,b,p,true);
 s:=public.schedule_work_shift(a,g,p,d+time '08:00',d+time '10:00','UTC',5);
 perform public.set_coverage_target(a,si,p,1);
 if (select planned_gap from public.coverage_forecast(a,si,p,d) x where x.local_start=d+time '08:00') is distinct from 0::bigint then raise exception 'Initial coverage';end if;
 perform set_config('hp.shift',s::text,true);
 begin perform public.record_shift_absence(a,s,'unexcused');raise exception 'Premature fault';exception when object_not_in_prerequisite_state then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;s uuid:=current_setting('hp.shift')::uuid;si uuid:=current_setting('hp.site')::uuid;p uuid:=current_setting('hp.post')::uuid;d date:=current_date+1;r uuid;
begin
 r:=public.record_shift_absence(a,s,'leave');
 if public.record_shift_absence(a,s,'leave') is distinct from r then raise exception 'Replay not idempotent';end if;
 begin perform public.record_shift_absence(a,s,'other');raise exception 'Overwrote active declaration';exception when object_not_in_prerequisite_state then null;end;
 if (select planned_gap from public.coverage_forecast(a,si,p,d) x where x.local_start=d+time '08:00') is distinct from 1::bigint then raise exception 'Absence not projected';end if;
 if not exists(select 1 from public.list_shift_absences(a,si,d,d) x where x.shift_id=s and x.state='open' and x.total_absences=1 and x.total_open=1 and x.can_substitute) then raise exception 'Missing alert';end if;
 perform set_config('hp.abs',r::text,true);
 begin perform public.withdraw_shift_absence(a,r);raise exception 'Supervisor withdrawal';exception when insufficient_privilege then null;end;
 begin perform public.list_shift_absences(a,current_setting('hp.other_site')::uuid,d,d);raise exception 'Foreign site';exception when insufficient_privilege then null;end;
 begin perform public.list_shift_absences(current_setting('hp.b')::uuid,current_setting('hp.bsite')::uuid,d,d);raise exception 'Foreign tenant';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$ begin
 begin perform public.record_shift_absence(current_setting('hp.a')::uuid,current_setting('hp.shift')::uuid,'leave');raise exception 'Guard mutation';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;s uuid:=current_setting('hp.shift')::uuid;si uuid:=current_setting('hp.site')::uuid;p uuid:=current_setting('hp.post')::uuid;d date:=current_date+1;r uuid:=current_setting('hp.abs')::uuid;n uuid;
begin
 perform public.withdraw_shift_absence(a,r);perform public.withdraw_shift_absence(a,r);
 if (select planned_gap from public.coverage_forecast(a,si,p,d) x where x.local_start=d+time '08:00') is distinct from 0::bigint then raise exception 'Coverage not restored';end if;
 if not exists(select 1 from public.list_shift_absences(a,si,d,d) x where x.shift_id=s and x.state='withdrawn' and x.total_absences=0) then raise exception 'Withdrawal missing';end if;
 perform public.record_shift_absence(a,s,'incapacity');
 n:=public.decide_shift_substitution(a,public.request_shift_substitution(a,s,'00000000-0000-4000-8000-000000000094','absence'),true);
 if n is null or not exists(select 1 from public.list_shift_absences(a,si,d,d) x where x.shift_id=s and x.state='replaced' and x.total_replaced=1) then raise exception 'Replacement not linked';end if;
 if (select planned_gap from public.coverage_forecast(a,si,p,d) x where x.local_start=d+time '08:00') is distinct from 0::bigint then raise exception 'Replacement not covered';end if;
end $$;
reset role;
do $$ declare a uuid:=current_setting('hp.a')::uuid;begin
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='shift_absence')<>3 then raise exception 'Audit count';end if;
 if exists(select 1 from sv_private.attendance_events where organization_id=a) then raise exception 'Fabricated attendance';end if;
end $$;
rollback;
select 'F07.04 absence checks passed' as result;
