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
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;p uuid:=current_setting('hp.post')::uuid;g uuid;d date:=current_date+1;day integer:=extract(isodow from current_date+1)::int;r record;
begin
 g:='00000000-0000-4000-8000-000000000093';perform public.upsert_personnel_profile(a,g,'HP-93','Guard Fictitious');perform public.set_personnel_post(a,g,p,true);
 perform public.schedule_work_shift(a,g,p,d+time '08:00',d+time '09:30','UTC',5);
 g:='00000000-0000-4000-8000-000000000094';perform public.upsert_personnel_profile(a,g,'HP-94','Second Guard');perform public.set_personnel_post(a,g,p,true);
 perform public.schedule_work_shift(a,g,p,d+time '08:30',d+time '10:00','UTC',5);
 if (select count(*) from public.coverage_forecast(a,si,p,d))<>168 then raise exception 'Expected seven UTC days';end if;
 select * into strict r from public.coverage_forecast(a,si,p,d) x where x.local_start=d+time '08:00';
 if r.required_count is not null or r.planned_gap is not null or r.scheduled_min is distinct from 1::bigint then raise exception 'Unconfigured or partial hour wrong: %',to_jsonb(r);end if;
 perform public.set_coverage_target(a,si,p,2);
 perform public.set_coverage_weekly_slot(a,si,p,day,8,'UTC',3);
 perform public.set_coverage_weekly_slot(a,si,p,day,8,'UTC',3);
 perform public.set_coverage_weekly_slot(a,si,p,day,10,'UTC',0);
 select * into strict r from public.coverage_forecast(a,si,p,d) x where x.local_start=d+time '08:00';
 if r.required_count is distinct from 3 or r.scheduled_min is distinct from 1::bigint or r.planned_gap is distinct from 2::bigint or r.rule_source<>'weekly' then raise exception 'Wrong override or minimum: %',to_jsonb(r);end if;
 select * into strict r from public.coverage_forecast(a,si,p,d) x where x.local_start=d+time '09:00';
 if r.required_count is distinct from 2 or r.scheduled_min is distinct from 1::bigint or r.planned_gap is distinct from 1::bigint or r.rule_source<>'base' then raise exception 'Mid-hour departure not counted: %',to_jsonb(r);end if;
 select * into strict r from public.coverage_forecast(a,si,p,d) x where x.local_start=d+time '10:00';
 if r.required_count is distinct from 0 or r.planned_gap is distinct from 0::bigint or r.scheduled_min is distinct from 0::bigint then raise exception 'Explicit zero wrong';end if;
 begin perform public.set_coverage_weekly_slot(a,si,p,day,11,'America/Tijuana',2);raise exception 'Mixed timezone';exception when invalid_parameter_value then null;end;
 begin perform public.set_coverage_weekly_slot(a,si,p,day,24,'UTC',2);raise exception 'Invalid hour';exception when invalid_parameter_value then null;end;
 begin perform public.coverage_forecast(a,si,p,current_date+91);raise exception 'Unbounded forecast';exception when invalid_parameter_value then null;end;
 perform public.set_coverage_weekly_slot(a,si,p,day,8,'UTC',null);
 if (select required_count from public.coverage_forecast(a,si,p,d) x where x.local_start=d+time '08:00') is distinct from 2 then raise exception 'Base fallback missing';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000096',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;p uuid:=current_setting('hp.post')::uuid;begin
 if (select count(*) from public.coverage_forecast(a,si,p,current_date+1))<>168 then raise exception 'Monitor forecast unavailable';end if;
 begin perform public.set_coverage_weekly_slot(a,si,p,1,1,'UTC',2);raise exception 'Monitor write';exception when insufficient_privilege then null;end;
 begin perform public.coverage_forecast(a,current_setting('hp.other_site')::uuid,'93000000-0000-4000-8000-000000000092',current_date);raise exception 'Unassigned site';exception when insufficient_privilege then null;end;
 begin perform public.coverage_forecast(current_setting('hp.b')::uuid,current_setting('hp.bsite')::uuid,'93000000-0000-4000-8000-000000000093',current_date);raise exception 'Foreign tenant';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$ begin
 begin perform public.coverage_forecast(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,current_setting('hp.post')::uuid,current_date);raise exception 'Guard read';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ begin if (select count(*) from sv_private.audit_events where organization_id=current_setting('hp.a')::uuid and entity_type='coverage_weekly_slot')<>3 then raise exception 'Audit count wrong';end if;end $$;
rollback;
select 'F07.02 coverage forecast checks passed' as result;
