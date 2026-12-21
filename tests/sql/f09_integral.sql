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
insert into auth.users(id,email,email_confirmed_at) values('00000000-0000-4000-8000-000000000098','hp-supervisor2@example.test',now());
insert into public.organization_members(organization_id,user_id,role) values(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000098','supervisor');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000098'),
(current_setting('hp.a')::uuid,current_setting('hp.other_site')::uuid,'00000000-0000-4000-8000-000000000095');
set local role service_role;
select public.configure_patrol_evidence_key(repeat('11',32));
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;sup uuid:='00000000-0000-4000-8000-000000000095';t timestamp:=clock_timestamp() at time zone 'UTC';
begin
 update public.organization_modules set enabled=true where organization_id=a and module_key='supervision';
 perform public.grant_client_portal(a,'91000000-0000-4000-8000-000000000091','hp-client@example.test');
 perform set_config('hp.visit',public.plan_supervision_visit(a,si,sup,gen_random_uuid(),t-interval '1 minute',t+interval '1 hour','UTC')::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;v uuid:=current_setting('hp.visit')::uuid;r uuid;f uuid;
begin
 r:=public.complete_supervision_visit(a,si,v,gen_random_uuid(),'ok','ok','ok','issue','not_checked');
 if not exists(select 1 from public.list_supervision_visits(a,si,null) x where x.visit_id=v and x.report_id=r and x.state='completed') then raise exception 'Visit-report linkage';end if;
 f:=public.create_supervision_finding(a,si,r,'equipment','high','Equipo ficticio observado');
 perform set_config('hp.report',r::text,true);perform set_config('hp.finding',f::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000094',true);
select public.transition_supervision_finding(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,current_setting('hp.finding')::uuid,gen_random_uuid(),'assign','Revisar equipo ficticio','00000000-0000-4000-8000-000000000095',(clock_timestamp() at time zone 'UTC')+interval '1 day','UTC',0);
reset role;
select set_config('hp.jpeg','/9j/2wBDAAYEBQYFBAYGBQYHBwYIChAKCgkJChQODwwQFxQYGBcUFhYaHSUfGhsjHBYWICwgIyYnKSopGR8tMC0oMCUoKSj/2wBDAQcHBwoIChMKChMoGhYaKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCj/wAARCABQAFADASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAAAAf/xAAUEAEAAAAAAAAAAAAAAAAAAAAA/8QAFQEBAQAAAAAAAAAAAAAAAAAAAAb/xAAUEQEAAAAAAAAAAAAAAAAAAAAA/9oADAMBAAIRAxEAPwCXAKJMgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAP//Z',true);
select set_config('hp.req',gen_random_uuid()::text,true);
select set_config('hp.sig',sv_private.patrol_evidence_mac('supervision-photo|00000000-0000-4000-8000-000000000095|'||current_setting('hp.a')||'|'||current_setting('hp.site')||'|'||current_setting('hp.finding')||'|1|'||current_setting('hp.req')||'|1|'||encode(sha256(decode(current_setting('hp.jpeg'),'base64')),'hex')),true);
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;f uuid:=current_setting('hp.finding')::uuid;j jsonb;
begin
 j:=public.save_supervision_finding_photo(a,si,f,1,current_setting('hp.req')::uuid,current_setting('hp.jpeg'),1,current_setting('hp.sig'));
 perform set_config('hp.photo',j->>'photo_id',true);
 perform public.transition_supervision_finding(a,si,f,gen_random_uuid(),'submit','Equipo corregido',null,null,null,1);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
select public.transition_supervision_finding(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,current_setting('hp.finding')::uuid,gen_random_uuid(),'verify','Verificación ficticia',null,null,null,2);
reset role;
select set_config('hp.read',sv_private.patrol_evidence_mac('supervision-read|00000000-0000-4000-8000-000000000091|'||current_setting('hp.a')||'|'||current_setting('hp.site')||'|'||current_setting('hp.finding')||'|'||current_setting('hp.photo')),true);
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;f uuid:=current_setting('hp.finding')::uuid;r uuid:=current_setting('hp.report')::uuid;p uuid:=current_setting('hp.photo')::uuid;
 actor text;scope boolean;detail boolean;manage boolean;
begin
 if public.get_supervision_finding_detail(a,si,f)->>'state' is distinct from 'closed' then raise exception 'Closed finding missing';end if;
 if (select array_agg(action order by revision) from public.list_supervision_finding_history(a,si,f,0)) is distinct from array['assign','submit','verify'] then raise exception 'History mismatch';end if;
 if decode(public.get_supervision_finding_photo(a,si,f,p,current_setting('hp.read'))->>'jpeg_b64','base64') is distinct from decode(current_setting('hp.jpeg'),'base64') then raise exception 'Final evidence mismatch';end if;
 foreach actor in array array['091','092','093','094','095','096','097','098'] loop
  perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000'||actor,true);
  scope:=actor in ('091','094','095','098');detail:=actor in ('091','094','095');manage:=actor in ('091','094');
  begin perform public.list_supervisions(a,si,null);if not scope then raise exception 'Unauthorized reports %',actor;end if;exception when insufficient_privilege then if scope then raise;end if;end;
  begin perform public.list_supervision_visits(a,si,null);if not scope then raise exception 'Unauthorized visits %',actor;end if;exception when insufficient_privilege then if scope then raise;end if;end;
  begin perform public.list_supervision_findings(a,si,null);if not scope then raise exception 'Unauthorized list %',actor;end if;exception when insufficient_privilege then if scope then raise;end if;end;
  begin perform public.get_supervision_finding_source(a,si,r);if not detail then raise exception 'Unauthorized source %',actor;end if;exception when insufficient_privilege then if detail then raise;end if;end;
  begin perform public.get_supervision_finding_detail(a,si,f);if not detail then raise exception 'Unauthorized detail %',actor;end if;exception when insufficient_privilege then if detail then raise;end if;end;
  begin perform public.list_supervision_finding_history(a,si,f,0);if not detail then raise exception 'Unauthorized history %',actor;end if;exception when insufficient_privilege then if detail then raise;end if;end;
  begin perform public.list_supervision_finding_photos(a,si,f);if not detail then raise exception 'Unauthorized metadata %',actor;end if;exception when insufficient_privilege then if detail then raise;end if;end;
  begin perform public.list_supervision_candidates(a,si,null);if not manage then raise exception 'Unauthorized candidates %',actor;end if;exception when insufficient_privilege then if manage then raise;end if;end;
  if actor='098' then
   if exists(select 1 from public.list_supervision_visits(a,si,null)) or exists(select 1 from public.list_supervision_findings(a,si,null)) then raise exception 'Other supervisor list leak';end if;
  end if;
 end loop;
end $$;
reset role;
do $$ declare a uuid:=current_setting('hp.a')::uuid;r uuid:=current_setting('hp.report')::uuid;f uuid:=current_setting('hp.finding')::uuid;p uuid:=current_setting('hp.photo')::uuid;
begin
 if not exists(select 1 from sv_private.supervision_visits v join sv_private.supervision_records s on s.id=v.report_id and s.organization_id=v.organization_id and s.site_id=v.site_id
 join sv_private.supervision_findings x on x.report_id=s.id and x.organization_id=s.organization_id and x.site_id=s.site_id
 join sv_private.supervision_finding_photos e on e.finding_id=x.id and e.organization_id=x.organization_id and e.site_id=x.site_id
 where v.organization_id=a and s.id=r and x.id=f and x.state='closed' and e.id=p and e.revision=1 and e.actor_id=v.supervisor_id) then raise exception 'Broken lineage';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type in ('supervision_visit','supervision_record','supervision_finding','supervision_finding_photo'))<>8 then raise exception 'Audit trail mismatch';end if;
 if exists(select 1 from sv_private.attendance_events where organization_id=a) or exists(select 1 from sv_private.incidents where organization_id=a) then raise exception 'Fabricated operational records';end if;
end $$;
rollback;
select 'F09.05 integrated supervision checks passed' as result;
