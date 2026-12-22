\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000003391','f22-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000003392','f22-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000003393','f22-admin@example.test',now()),
('00000000-0000-4000-8000-000000003394','f22-operations@example.test',now()),
('00000000-0000-4000-8000-000000003395','f22-auditor@example.test',now()),
('00000000-0000-4000-8000-000000003396','f22-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000003397','f22-monitor@example.test',now()),
('00000000-0000-4000-8000-000000003398','f22-guard@example.test',now()),
('00000000-0000-4000-8000-000000003399','f22-hr@example.test',now()),
('00000000-0000-4000-8000-000000003400','f22-outsider@example.test',now());
set local role service_role;
select set_config('fc.a',public.provision_organization('90000000-0000-4000-8000-000000003391','Synthetic Commercial A','00000000-0000-4000-8000-000000003391')::text,true);
select set_config('fc.b',public.provision_organization('90000000-0000-4000-8000-000000003392','Synthetic Commercial B','00000000-0000-4000-8000-000000003392')::text,true);
reset role;
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('fc.a')::uuid,'00000000-0000-4000-8000-000000003393','admin'),
(current_setting('fc.a')::uuid,'00000000-0000-4000-8000-000000003394','operations'),
(current_setting('fc.a')::uuid,'00000000-0000-4000-8000-000000003395','auditor'),
(current_setting('fc.a')::uuid,'00000000-0000-4000-8000-000000003396','supervisor'),
(current_setting('fc.a')::uuid,'00000000-0000-4000-8000-000000003397','monitor'),
(current_setting('fc.a')::uuid,'00000000-0000-4000-8000-000000003398','guard'),
(current_setting('fc.a')::uuid,'00000000-0000-4000-8000-000000003399','hr');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000003391',current_setting('fc.a')::uuid,'Synthetic client A'),
('91000000-0000-4000-8000-000000003393',current_setting('fc.a')::uuid,'Synthetic client A2'),
('91000000-0000-4000-8000-000000003392',current_setting('fc.b')::uuid,'Synthetic client B');
select set_config('fc.c','91000000-0000-4000-8000-000000003391',true);
select set_config('fc.c2','91000000-0000-4000-8000-000000003393',true);
select set_config('fc.cb','91000000-0000-4000-8000-000000003392',true);
do $$ declare f text;r text;
begin
 foreach f in array array['list_commercial_proposal_review_history(uuid,uuid,uuid,integer)','get_commercial_report(uuid,uuid)','export_commercial_report(uuid,uuid)'] loop
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'Unsafe RPC %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') or has_function_privilege(r,'sv_private.commercial_report(uuid,uuid,timestamptz)','EXECUTE') then raise exception 'Grant % %',r,f;end if;
  end loop;
 end loop;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003391',true);
do $$ declare a uuid:=current_setting('fc.a')::uuid;c uuid:=current_setting('fc.c')::uuid;r uuid;p uuid;d date:=(statement_timestamp() at time zone 'UTC')::date;
begin
 begin perform public.get_commercial_report(a,c);raise exception 'Disabled report';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='commercial';
 if public.get_commercial_report(a,c)->>'privacy_status' is distinct from 'suppressed' then raise exception 'Empty report';end if;
 r:=public.register_commercial_service_reference(a,c,'REPORT-REF','guarding',gen_random_uuid());
 perform set_config('fr.r',r::text,true);
 for i in 1..5 loop
  p:=public.create_commercial_proposal(a,c,r,'REP-'||i,2,100+i,'MXN','month',d+30,gen_random_uuid());
  perform set_config('fr.p'||i,p::text,true);
  if i=4 then
   if public.get_commercial_report(a,c)->>'privacy_status' is distinct from 'suppressed' or public.get_commercial_report(a,c)->'summary' is distinct from 'null'::jsonb then raise exception 'Small group leaked';end if;
   begin perform public.export_commercial_report(a,c);raise exception 'Small export';exception when object_not_in_prerequisite_state then null;end;
  end if;
 end loop;
 if public.get_commercial_report(a,c)#>>'{summary,effective_states,draft}' is distinct from '5' then raise exception 'Draft total';end if;
 if public.get_commercial_report(a,c)#>'{summary,authorized_simulated_totals}' is distinct from '[]'::jsonb then raise exception 'Draft amount';end if;
 begin perform public.list_commercial_proposal_review_history(a,current_setting('fc.c2')::uuid,p);raise exception 'Cross-client history';exception when insufficient_privilege then null;end;
 begin perform public.get_commercial_report(a,current_setting('fc.cb')::uuid);raise exception 'Cross-tenant client';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003393',true);
do $$ begin
 for i in 1..5 loop
  perform public.decide_commercial_proposal(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid,current_setting('fr.p'||i)::uuid,1,1,'reviewed',gen_random_uuid());
 end loop;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003391',true);
do $$ declare a uuid:=current_setting('fc.a')::uuid;c uuid:=current_setting('fc.c')::uuid;v jsonb;
begin
 for i in 1..5 loop
  perform public.decide_commercial_proposal(a,c,current_setting('fr.p'||i)::uuid,1,2,'authorized_internal',gen_random_uuid());
 end loop;
 v:=public.get_commercial_report(a,c);
 if v#>>'{summary,effective_states,authorized_internal}' is distinct from '5' or v#>>'{summary,authorized_simulated_totals,0,total_minor}' is distinct from '1030' or v#>>'{summary,authorized_simulated_totals,0,currency}' is distinct from 'MXN' or v#>>'{summary,authorized_simulated_totals,0,billing_unit}' is distinct from 'month' then raise exception 'Authorized amounts: %',v;end if;
 if v::text like '%actor_id%' or v::text like '%proposal_id%' or v::text like '%client_id%' or v::text like '%REP-%' then raise exception 'Metadata leak';end if;
end $$;
reset role;
create function sv_private.fr_reject_report_audit() returns trigger language plpgsql set search_path='' as $$
begin if new.entity_type='commercial_simulation_report' then raise exception 'Synthetic audit outage' using errcode='P2204';end if;return new;end $$;
create trigger fr_reject_report_audit before insert on sv_private.audit_events for each row execute function sv_private.fr_reject_report_audit();
set local role authenticated;
do $$ begin
 begin perform public.export_commercial_report(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid);raise exception 'Export without audit';exception when sqlstate 'P2204' then null;end;
end $$;
reset role;
drop trigger fr_reject_report_audit on sv_private.audit_events;
drop function sv_private.fr_reject_report_audit();
set local role authenticated;
do $$ declare a uuid:=current_setting('fc.a')::uuid;c uuid:=current_setting('fc.c')::uuid;d date:=(statement_timestamp() at time zone 'UTC')::date;p uuid:=current_setting('fr.p1')::uuid;v jsonb;
begin
 v:=public.export_commercial_report(a,c);
 if v->>'export_id' is null or v->'summary' is distinct from public.get_commercial_report(a,c)->'summary' then raise exception 'Export contract';end if;
 perform set_config('fr.export',v->>'export_id',true);
 perform public.revise_commercial_proposal(a,c,p,1,3,100,'USD','month',d+30,gen_random_uuid());
 if public.get_commercial_report(a,c)->>'privacy_status' is distinct from 'suppressed' then raise exception 'Complementary suppression';end if;
 if (select count(*) from public.list_commercial_proposal_review_history(a,c,p))<>2 then raise exception 'History cardinality';end if;
 if not exists(select 1 from public.list_commercial_proposal_review_history(a,c,p,2) where version=1 and decision_state='authorized_internal' and effective_state='superseded' and not is_latest) then raise exception 'Historical state';end if;
 if not exists(select 1 from public.list_commercial_proposal_review_history(a,c,p) where version=2 and effective_state='draft' and is_latest) then raise exception 'Current state';end if;
 select to_jsonb(h) into v from public.list_commercial_proposal_review_history(a,c,p,2) h;
 if v ?| array['actor_id','request_id','total_minor','unit_price_minor','proposal_id','client_id'] then raise exception 'History leak';end if;
 begin perform public.list_commercial_proposal_review_history(a,c,p,0);raise exception 'Bad cursor';exception when invalid_parameter_value then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003393',true);
select public.decide_commercial_proposal(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid,current_setting('fr.p1')::uuid,2,1,'reviewed',gen_random_uuid());
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003391',true);
do $$ declare a uuid:=current_setting('fc.a')::uuid;c uuid:=current_setting('fc.c')::uuid;p uuid:=current_setting('fr.p1')::uuid;d date:=(statement_timestamp() at time zone 'UTC')::date;v jsonb;
begin
 perform public.decide_commercial_proposal(a,c,p,2,2,'authorized_internal',gen_random_uuid());
 if public.get_commercial_report(a,c)->>'privacy_status' is distinct from 'suppressed' then raise exception 'Small currency group';end if;
 perform public.revise_commercial_proposal(a,c,p,2,3,100,'USD','month',d-1,gen_random_uuid());
 if not exists(select 1 from public.list_commercial_proposal_review_history(a,c,p) where version=3 and effective_state='expired') then raise exception 'Expired history';end if;
 perform public.retire_commercial_service_reference(a,c,current_setting('fr.r')::uuid);
 v:=public.get_commercial_report(a,c);
 if v#>>'{summary,effective_states,reference_retired}' is distinct from '5' or v#>'{summary,authorized_simulated_totals}' is distinct from '[]'::jsonb then raise exception 'Retired amounts';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003394',true);
do $$ begin
 begin perform public.get_commercial_report(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid);raise exception 'Operations report';exception when insufficient_privilege then null;end;
 begin perform public.export_commercial_report(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid);raise exception 'Operations export';exception when insufficient_privilege then null;end;
 begin perform public.list_commercial_proposal_review_history(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid,current_setting('fr.p1')::uuid);raise exception 'Operations history';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003392',true);
do $$ begin
 begin perform public.get_commercial_report(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid);raise exception 'Foreign report';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003391',true);
do $$ declare a uuid:=current_setting('fc.a')::uuid;c uuid:=current_setting('fc.c2')::uuid;r uuid;d date:=(statement_timestamp() at time zone 'UTC')::date;
begin
 r:=public.register_commercial_service_reference(a,c,'CAP-REF','guarding',gen_random_uuid());
 for i in 1..1001 loop
  perform public.create_commercial_proposal(a,c,r,'CAP-'||i,1,100,'MXN','month',d+30,gen_random_uuid());
 end loop;
 if public.get_commercial_report(a,c)->>'privacy_status' is distinct from 'limit_exceeded' or public.get_commercial_report(a,c)->'summary' is distinct from 'null'::jsonb then raise exception 'Partial report';end if;
 begin perform public.export_commercial_report(a,c);raise exception 'Over-cap export';exception when program_limit_exceeded then null;end;
 update public.organization_modules set enabled=false where organization_id=a and module_key='commercial';
 begin perform public.export_commercial_report(a,c);raise exception 'Disabled export';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ begin
 if (select count(*) from sv_private.audit_events where organization_id=current_setting('fc.a')::uuid and entity_type='commercial_simulation_report')<>1 then raise exception 'Export audit cardinality';end if;
 if not exists(select 1 from sv_private.audit_events where entity_type='commercial_simulation_report' and entity_id=current_setting('fr.export') and action='export' and details=jsonb_build_object('sandbox_only',true,'format','vorantheus-commercial-simulation-report-v1','privacy_status','ok')) then raise exception 'Audit minimization';end if;
end $$;
rollback;
select 'F22.04 commercial reports: history, scope, suppression, limits, totals and audit passed' as result;
