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
 foreach f in array array['decide_commercial_proposal(uuid,uuid,uuid,integer,integer,text,uuid)','get_commercial_proposal_review(uuid,uuid,uuid,integer)'] loop
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'Unsafe RPC %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'Grant % %',r,f;end if;
  end loop;
 end loop;
 if not exists(select 1 from pg_class where oid='sv_private.commercial_proposal_decisions'::regclass and relrowsecurity) then raise exception 'Missing RLS';end if;
 foreach r in array array['anon','authenticated','service_role'] loop
  if has_table_privilege(r,'sv_private.commercial_proposal_decisions','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') or has_any_column_privilege(r,'sv_private.commercial_proposal_decisions','SELECT,INSERT,UPDATE,REFERENCES') or has_function_privilege(r,'sv_private.guard_commercial_proposal_decision()','EXECUTE') then raise exception 'Direct privilege %',r;end if;
 end loop;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003391',true);
do $$ declare a uuid:=current_setting('fc.a')::uuid;c uuid:=current_setting('fc.c')::uuid;r uuid;p uuid;e uuid;d date:=(clock_timestamp() at time zone 'UTC')::date;
begin
 update public.organization_modules set enabled=true where organization_id=a and module_key='commercial';
 r:=public.register_commercial_service_reference(a,c,'REVIEW-REF','guarding',gen_random_uuid());
 p:=public.create_commercial_proposal(a,c,r,'REVIEW-01',2,100,'MXN','month',d+30,gen_random_uuid());
 e:=public.create_commercial_proposal(a,c,r,'REVIEW-EXP',1,100,'MXN','month',d-1,gen_random_uuid());
 perform set_config('fr.r',r::text,true);perform set_config('fr.p',p::text,true);perform set_config('fr.e',e::text,true);perform set_config('fr.d',d::text,true);
 if public.get_commercial_proposal_review(a,c,p,1)->>'effective_state' is distinct from 'draft' then raise exception 'Draft';end if;
 if public.get_commercial_proposal_review(a,c,e,1)->>'effective_state' is distinct from 'expired' then raise exception 'Expired';end if;
 begin perform public.decide_commercial_proposal(a,c,p,1,1,'reviewed',gen_random_uuid());raise exception 'Self review';exception when insufficient_privilege then null;end;
 begin perform public.decide_commercial_proposal(a,c,p,1,2,'authorized_internal',gen_random_uuid());raise exception 'Authorization without review';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.decide_commercial_proposal(a,c,p,1,1,'authorized_internal',gen_random_uuid());raise exception 'Invalid step';exception when invalid_parameter_value then null;end;
 begin perform public.get_commercial_proposal_review(a,current_setting('fc.c2')::uuid,p,1);raise exception 'Cross-client read';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003393',true);
do $$ declare a uuid:=current_setting('fc.a')::uuid;c uuid:=current_setting('fc.c')::uuid;p uuid:=current_setting('fr.p')::uuid;e uuid:=current_setting('fr.e')::uuid;k uuid:=gen_random_uuid();r uuid;
begin
 begin perform public.decide_commercial_proposal(a,c,e,1,1,'reviewed',gen_random_uuid());raise exception 'Expired review accepted';exception when object_not_in_prerequisite_state then null;end;
 r:=public.decide_commercial_proposal(a,c,p,1,1,'reviewed',k);
 if public.decide_commercial_proposal(a,c,p,1,1,'reviewed',k) is distinct from r then raise exception 'Decision replay';end if;
 begin perform public.decide_commercial_proposal(a,c,p,1,1,'changes_requested',k);raise exception 'Modified replay';exception when unique_violation then null;end;
 begin perform public.decide_commercial_proposal(a,c,p,1,2,'authorized_internal',gen_random_uuid());raise exception 'Self authorization';exception when insufficient_privilege then null;end;
 if public.get_commercial_proposal_review(a,c,p,1)->>'effective_state' is distinct from 'reviewed' then raise exception 'Review state';end if;
 perform set_config('fr.k',k::text,true);perform set_config('fr.review',r::text,true);
end $$;
reset role;
update public.organization_members set status='suspended' where organization_id=current_setting('fc.a')::uuid and user_id='00000000-0000-4000-8000-000000003393';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003391',true);
do $$ begin
 begin perform public.decide_commercial_proposal(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid,current_setting('fr.p')::uuid,1,2,'authorized_internal',gen_random_uuid());raise exception 'Suspended reviewer authorization';exception when insufficient_privilege then null;end;
end $$;
reset role;
update public.organization_members set status='active' where organization_id=current_setting('fc.a')::uuid and user_id='00000000-0000-4000-8000-000000003393';
create function sv_private.fr_reject_audit() returns trigger language plpgsql set search_path='' as $$
begin if new.entity_type='commercial_proposal' and new.action='authorized_internal' then raise exception 'Synthetic audit outage' using errcode='P2203';end if;return new;end $$;
create trigger fr_reject_audit before insert on sv_private.audit_events for each row execute function sv_private.fr_reject_audit();
set local role authenticated;
do $$ declare a uuid:=current_setting('fc.a')::uuid;c uuid:=current_setting('fc.c')::uuid;p uuid:=current_setting('fr.p')::uuid;
begin
 begin perform public.decide_commercial_proposal(a,c,p,1,2,'authorized_internal',gen_random_uuid());raise exception 'Decision without audit';exception when sqlstate 'P2203' then null;end;
 if public.get_commercial_proposal_review(a,c,p,1)->>'effective_state' is distinct from 'reviewed' then raise exception 'Failed audit did not roll back';end if;
end $$;
reset role;
drop trigger fr_reject_audit on sv_private.audit_events;
drop function sv_private.fr_reject_audit();
set local role authenticated;
do $$ declare a uuid:=current_setting('fc.a')::uuid;c uuid:=current_setting('fc.c')::uuid;p uuid:=current_setting('fr.p')::uuid;v jsonb;
begin
 perform public.decide_commercial_proposal(a,c,p,1,2,'authorized_internal',gen_random_uuid());
 v:=public.get_commercial_proposal_review(a,c,p,1);
 if v->>'decision_state' is distinct from 'authorized_internal' or v->>'effective_state' is distinct from 'authorized_internal' or (v->>'nonbinding')::boolean is not true or (v->>'simulation_only')::boolean is not true then raise exception 'Internal authorization';end if;
 if v ?| array['actor_id','created_by','request_id','total_minor','unit_price_minor'] then raise exception 'Review data leak';end if;
 perform public.revise_commercial_proposal(a,c,p,1,3,100,'MXN','month',current_setting('fr.d')::date+30,gen_random_uuid());
 v:=public.get_commercial_proposal_review(a,c,p,1);
 if v->>'decision_state' is distinct from 'authorized_internal' or v->>'effective_state' is distinct from 'superseded' or public.get_commercial_proposal_review(a,c,p,2)->>'effective_state' is distinct from 'draft' then raise exception 'Superseded decision carried forward';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003393',true);
do $$ declare a uuid:=current_setting('fc.a')::uuid;c uuid:=current_setting('fc.c')::uuid;p uuid:=current_setting('fr.p')::uuid;
begin
 if public.decide_commercial_proposal(a,c,p,1,1,'reviewed',current_setting('fr.k')::uuid) is distinct from current_setting('fr.review')::uuid then raise exception 'Historical replay';end if;
 perform public.decide_commercial_proposal(a,c,p,2,1,'changes_requested',gen_random_uuid());
 if public.get_commercial_proposal_review(a,c,p,2)->>'effective_state' is distinct from 'changes_requested' then raise exception 'Changes state';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003391',true);
do $$ declare a uuid:=current_setting('fc.a')::uuid;c uuid:=current_setting('fc.c')::uuid;p uuid:=current_setting('fr.p')::uuid;
begin
 begin perform public.decide_commercial_proposal(a,c,p,2,2,'authorized_internal',gen_random_uuid());raise exception 'Rejected review authorized';exception when object_not_in_prerequisite_state then null;end;
 perform public.revise_commercial_proposal(a,c,p,2,4,100,'MXN','month',current_setting('fr.d')::date,gen_random_uuid());
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003393',true);
select public.decide_commercial_proposal(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid,current_setting('fr.p')::uuid,3,1,'reviewed',gen_random_uuid());
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003391',true);
select public.decide_commercial_proposal(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid,current_setting('fr.p')::uuid,3,2,'changes_requested',gen_random_uuid());
do $$ declare a uuid:=current_setting('fc.a')::uuid;c uuid:=current_setting('fc.c')::uuid;p uuid:=current_setting('fr.p')::uuid;
begin
 if public.get_commercial_proposal_review(a,c,p,3)->>'effective_state' is distinct from 'changes_requested' then raise exception 'Second step changes';end if;
 perform public.retire_commercial_service_reference(a,c,current_setting('fr.r')::uuid);
 if public.get_commercial_proposal_review(a,c,p,3)->>'effective_state' is distinct from 'reference_retired' then raise exception 'Retired state';end if;
 begin perform public.decide_commercial_proposal(a,c,p,3,2,'authorized_internal',gen_random_uuid());raise exception 'Retired decision';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003394',true);
do $$ begin
 begin perform public.get_commercial_proposal_review(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid,current_setting('fr.p')::uuid,1);raise exception 'Operations read';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003392',true);
do $$ begin
 begin perform public.get_commercial_proposal_review(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid,current_setting('fr.p')::uuid,1);raise exception 'Foreign read';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003391',true);
update public.organization_modules set enabled=false where organization_id=current_setting('fc.a')::uuid and module_key='commercial';
do $$ begin
 begin perform public.get_commercial_proposal_review(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid,current_setting('fr.p')::uuid,1);raise exception 'Disabled history';exception when insufficient_privilege then null;end;
end $$;
reset role;
set constraints all immediate;
do $$ declare a uuid:=current_setting('fc.a')::uuid;p uuid:=current_setting('fr.p')::uuid;
begin
 if (select count(*) from sv_private.commercial_proposal_decisions where proposal_id=p)<>5 then raise exception 'Decision cardinality';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='commercial_proposal' and action in ('reviewed','authorized_internal','changes_requested'))<>5 then raise exception 'Audit cardinality';end if;
 begin update sv_private.commercial_proposal_decisions set decision='changes_requested' where proposal_id=p;raise exception 'Changed decision';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.commercial_proposal_decisions where proposal_id=p;raise exception 'Deleted decision';exception when object_not_in_prerequisite_state then null;end;
 if (select count(*) from sv_private.commercial_proposal_versions where proposal_id=p)<>3 then raise exception 'Review modified versions';end if;
end $$;
rollback;
select 'F22.03 nonbinding review: permissions, independence, expiration, supersession, changes, retirement and audit passed' as result;
