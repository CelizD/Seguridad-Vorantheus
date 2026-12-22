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
do $$ begin
 if sv_private.commercial_effective_state(false,true,'2026-01-01','2026-02-01','authorized_internal')<>'superseded'
 or sv_private.commercial_effective_state(true,true,'2026-01-01','2026-02-01','authorized_internal')<>'reference_retired'
 or sv_private.commercial_effective_state(true,false,'2026-01-01','2026-02-01','authorized_internal')<>'expired'
 or sv_private.commercial_effective_state(true,false,'2026-01-01','2026-01-01','authorized_internal')<>'authorized_internal' then raise exception 'State precedence';end if;
 begin perform sv_private.commercial_effective_state(true,false,'2026-01-01','2026-01-01',null);raise exception 'Null decision accepted';exception when object_not_in_prerequisite_state then null;end;
 begin perform sv_private.commercial_effective_state(true,false,'2026-01-01','2026-01-01','unknown');raise exception 'Unknown decision accepted';exception when object_not_in_prerequisite_state then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003391',true);
update public.organization_modules set enabled=true where organization_id=current_setting('fc.a')::uuid and module_key='commercial';
do $$ begin
 begin perform sv_private.commercial_report(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid,null);raise exception 'Null empty observation';exception when object_not_in_prerequisite_state then null;end;
 begin perform sv_private.commercial_report(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid,'infinity');raise exception 'Infinite empty observation';exception when object_not_in_prerequisite_state then null;end;
end $$;
set local role authenticated;
do $$ declare a uuid:=current_setting('fc.a')::uuid;c uuid:=current_setting('fc.c')::uuid;c2 uuid:=current_setting('fc.c2')::uuid;r uuid;p uuid;d date:=(statement_timestamp() at time zone 'UTC')::date;
begin
 update public.organization_modules set enabled=true where organization_id=a and module_key='commercial';
 r:=public.register_commercial_service_reference(a,c,'F22-INT','guarding',gen_random_uuid());
 perform set_config('fi.r',r::text,true);
 for i in 1..15 loop
  p:=public.create_commercial_proposal(a,c,r,'INT-'||i,2,100,case when i<=10 then 'MXN' else 'USD' end,case when i between 6 and 10 then 'shift' else 'month' end,d+30,gen_random_uuid());
  perform set_config('fi.p'||i,p::text,true);
 end loop;
 r:=public.register_commercial_service_reference(a,c2,'PAGE-REF','guarding',gen_random_uuid());
 p:=public.create_commercial_proposal(a,c2,r,'PAGE-01',1,100,'MXN','month',d+30,gen_random_uuid());
 perform set_config('fi.page',p::text,true);
 for i in 1..52 loop
  perform public.revise_commercial_proposal(a,c2,p,i,1,100+i,'MXN','month',d+30,gen_random_uuid());
 end loop;
 if (select count(*) from public.list_commercial_proposal_review_history(a,c2,p))<>51 or
 (select array_agg(version order by version desc) from public.list_commercial_proposal_review_history(a,c2,p,4)) is distinct from array[3,2,1] then raise exception 'History keyset pagination';end if;
 if (select count(*) from public.list_commercial_proposal_review_history(a,c2,p) where is_latest)<>1 then raise exception 'Multiple latest versions';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003393',true);
do $$ begin
 for i in 1..15 loop
  perform public.decide_commercial_proposal(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid,current_setting('fi.p'||i)::uuid,1,1,'reviewed',gen_random_uuid());
 end loop;
end $$;
reset role;
do $$ declare a uuid:=current_setting('fc.a')::uuid;c uuid:=current_setting('fc.c2')::uuid;p uuid:=current_setting('fi.page')::uuid;actor uuid:='00000000-0000-4000-8000-000000003393';
begin
 begin insert into sv_private.commercial_proposal_decisions(organization_id,client_id,proposal_id,version,step,decision,actor_id,request_id) values(a,c,p,1,1,'reviewed',actor,gen_random_uuid());raise exception 'Direct stale insert';exception when serialization_failure then null;end;
 begin insert into sv_private.commercial_proposal_decisions(organization_id,client_id,proposal_id,version,step,decision,actor_id,request_id) values(a,c,p,53,2,'authorized_internal',actor,gen_random_uuid());raise exception 'Direct authorization without review';exception when object_not_in_prerequisite_state then null;end;
 begin insert into sv_private.commercial_proposal_decisions(organization_id,client_id,proposal_id,version,step,decision,actor_id,request_id) values(a,c,p,53,1,'reviewed','00000000-0000-4000-8000-000000003391',gen_random_uuid());raise exception 'Forged decision actor';exception when insufficient_privilege then null;end;
 insert into sv_private.commercial_proposal_decisions(organization_id,client_id,proposal_id,version,step,decision,actor_id,request_id) values(a,c,p,53,1,'reviewed',actor,gen_random_uuid());
 if not exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='commercial_proposal' and entity_id=p::text and action='reviewed' and actor_user_id=actor and details->>'version'='53') then raise exception 'Direct decision missing audit';end if;
end $$;
create function sv_private.fi_reject_decision_audit() returns trigger language plpgsql set search_path='' as $$
begin if new.entity_type='commercial_proposal' and new.action='authorized_internal' then raise exception 'Synthetic audit failure' using errcode='P2205';end if;return new;end $$;
create trigger fi_reject_decision_audit before insert on sv_private.audit_events for each row execute function sv_private.fi_reject_decision_audit();
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003391',true);
do $$ declare a uuid:=current_setting('fc.a')::uuid;c uuid:=current_setting('fc.c2')::uuid;p uuid:=current_setting('fi.page')::uuid;
begin
 begin insert into sv_private.commercial_proposal_decisions(organization_id,client_id,proposal_id,version,step,decision,actor_id,request_id) values(a,c,p,53,2,'authorized_internal',auth.uid(),gen_random_uuid());raise exception 'Direct decision without audit';exception when sqlstate 'P2205' then null;end;
 if exists(select 1 from sv_private.commercial_proposal_decisions where proposal_id=p and step=2) then raise exception 'Direct decision audit rollback';end if;
end $$;
drop trigger fi_reject_decision_audit on sv_private.audit_events;
drop function sv_private.fi_reject_decision_audit();
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003391',true);
do $$ declare a uuid:=current_setting('fc.a')::uuid;c uuid:=current_setting('fc.c')::uuid;p uuid;v jsonb;g jsonb;
begin
 for i in 1..15 loop
  p:=current_setting('fi.p'||i)::uuid;
  perform public.decide_commercial_proposal(a,c,p,1,2,'authorized_internal',gen_random_uuid());
  if not exists(select 1 from public.list_commercial_proposal_review_history(a,c,p) h where h.effective_state=public.get_commercial_proposal_review(a,c,p,1)->>'effective_state' and h.effective_state='authorized_internal') then raise exception 'State divergence';end if;
 end loop;
 v:=public.get_commercial_report(a,c);
 g:=v#>'{summary,authorized_simulated_totals}';
 if v#>>'{summary,effective_states,authorized_internal}' is distinct from '15' or jsonb_array_length(g)<>3 or exists(select 1 from jsonb_array_elements(g) x where x->>'total_minor' is distinct from '1000' or x->>'proposals' is distinct from '5') then raise exception 'Mixed group totals %',v;end if;
 if not (g @> '[{"currency":"MXN","billing_unit":"month"},{"currency":"MXN","billing_unit":"shift"},{"currency":"USD","billing_unit":"month"}]'::jsonb) then raise exception 'Mixed group dimensions';end if;
 v:=public.export_commercial_report(a,c);
 if v->'summary' is distinct from public.get_commercial_report(a,c)->'summary' then raise exception 'Export divergence';end if;
 perform public.retire_commercial_service_reference(a,c,current_setting('fi.r')::uuid);
 v:=public.get_commercial_report(a,c);
 if v#>>'{summary,effective_states,reference_retired}' is distinct from '15' or v#>'{summary,authorized_simulated_totals}' is distinct from '[]'::jsonb then raise exception 'Retired totals';end if;
 for i in 1..15 loop
  p:=current_setting('fi.p'||i)::uuid;
  if not exists(select 1 from public.list_commercial_proposal_review_history(a,c,p) h where h.effective_state=public.get_commercial_proposal_review(a,c,p,1)->>'effective_state' and h.effective_state='reference_retired' and h.decision_state='authorized_internal') then raise exception 'Retired state divergence';end if;
 end loop;
end $$;
reset role;
set constraints all immediate;
do $$ begin
 if (select count(*) from sv_private.commercial_proposal_decisions where organization_id=current_setting('fc.a')::uuid)<>31 or (select count(*) from sv_private.audit_events where organization_id=current_setting('fc.a')::uuid and entity_type='commercial_proposal' and action in ('reviewed','authorized_internal'))<>31 then raise exception 'Decision audit cardinality';end if;
 if (select count(*) from sv_private.audit_events where organization_id=current_setting('fc.a')::uuid and entity_type='commercial_simulation_report')<>1 then raise exception 'Export audit cardinality';end if;
end $$;
rollback;
select 'F22.05 integral: state parity, mixed groups, 53 versions, hostile internal inserts and audit passed' as result;
