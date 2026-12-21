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
 g uuid:='00000000-0000-4000-8000-000000000093';b uuid:='00000000-0000-4000-8000-000000000094';d date:=current_date+1;s uuid;c uuid;r uuid;
begin
 perform public.upsert_personnel_profile(a,g,'HP-93','Guard Fictitious');perform public.set_personnel_post(a,g,p,true);
 perform public.upsert_personnel_profile(a,b,'HP-94','Second Guard');perform public.set_personnel_post(a,b,p,true);
 s:=public.schedule_work_shift(a,g,p,d+time '08:00',d+time '10:00','UTC',5);
 c:=public.schedule_work_shift(a,b,p,d+time '09:00',d+time '11:00','UTC',5);
 if exists(select 1 from public.substitution_candidates(a,s)) then raise exception 'Overlapping candidate';end if;
 begin perform public.request_shift_substitution(a,s,b,'absence');raise exception 'Conflict accepted';exception when object_not_in_prerequisite_state then null;end;
 perform public.cancel_work_shift(a,c);
 if (select count(*) from public.substitution_candidates(a,s))<>1 then raise exception 'Eligible candidate missing';end if;
 r:=public.schedule_work_shift(a,g,p,d+time '12:00',d+time '14:00','UTC',5);
 perform set_config('hp.shift',s::text,true);perform set_config('hp.second',r::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;s uuid:=current_setting('hp.shift')::uuid;b uuid:='00000000-0000-4000-8000-000000000094';r uuid;r2 uuid;
begin
 r:=public.request_shift_substitution(a,s,b,'absence');
 if public.request_shift_substitution(a,s,b,'absence') is distinct from r then raise exception 'Duplicate request';end if;
 if not (select pending from public.list_substitution_shifts(a,current_setting('hp.site')::uuid) x where x.shift_id=s) then raise exception 'Pending missing';end if;
 r2:=public.request_shift_substitution(a,current_setting('hp.second')::uuid,b,'operational');
 perform set_config('hp.req',r::text,true);perform set_config('hp.req2',r2::text,true);
 begin perform public.decide_shift_substitution(a,r,true);raise exception 'Supervisor decision';exception when insufficient_privilege then null;end;
 begin perform public.list_shift_substitutions(a,current_setting('hp.other_site')::uuid);raise exception 'Unassigned site';exception when insufficient_privilege then null;end;
 begin perform public.list_substitution_shifts(current_setting('hp.b')::uuid,current_setting('hp.bsite')::uuid);raise exception 'Cross tenant';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$ begin
 begin perform public.substitution_candidates(current_setting('hp.a')::uuid,current_setting('hp.shift')::uuid);raise exception 'Guard access';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;p uuid:=current_setting('hp.post')::uuid;b uuid:='00000000-0000-4000-8000-000000000094';
 r uuid:=current_setting('hp.req')::uuid;r2 uuid:=current_setting('hp.req2')::uuid;d date:=current_date+1;c uuid;n uuid;
begin
 c:=public.schedule_work_shift(a,b,p,d+time '08:00',d+time '10:00','UTC',5);
 begin perform public.decide_shift_substitution(a,r,true);raise exception 'Overlap at decision';exception when object_not_in_prerequisite_state then null;end;
 perform public.cancel_work_shift(a,c);
 n:=public.decide_shift_substitution(a,r,true);
 if n is null or public.decide_shift_substitution(a,r,true) is distinct from n then raise exception 'Replay failed';end if;
 begin perform public.decide_shift_substitution(a,r,false);raise exception 'Changed decision';exception when object_not_in_prerequisite_state then null;end;
 perform public.decide_shift_substitution(a,r2,false);
 perform public.decide_shift_substitution(a,r2,false);
 if (select count(*) from public.list_shift_substitutions(a,current_setting('hp.site')::uuid) x where x.status in ('approved','rejected'))<>2 then raise exception 'Missing history';end if;
 perform set_config('hp.new',n::text,true);
end $$;
reset role;
do $$ declare a uuid:=current_setting('hp.a')::uuid;s sv_private.work_shifts%rowtype;n sv_private.work_shifts%rowtype;
begin
 select * into strict s from sv_private.work_shifts where id=current_setting('hp.shift')::uuid;
 select * into strict n from sv_private.work_shifts where id=current_setting('hp.new')::uuid;
 if s.cancelled_at is null or n.cancelled_at is not null or s.user_id=n.user_id or (s.site_id,s.post_id,s.starts_at,s.ends_at,s.time_zone,s.grace_minutes) is distinct from (n.site_id,n.post_id,n.starts_at,n.ends_at,n.time_zone,n.grace_minutes) then raise exception 'Broken replacement';end if;
 if exists(select 1 from sv_private.work_shifts where id=current_setting('hp.second')::uuid and cancelled_at is not null) then raise exception 'Rejected shift changed';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='shift_substitution')<>4 then raise exception 'Audit count';end if;
end $$;
rollback;
select 'F07.03 substitution checks passed' as result;
