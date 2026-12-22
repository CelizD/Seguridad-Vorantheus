\set ON_ERROR_STOP on
begin read only;
set local search_path='';
do $$ declare f text;r text;t text;expected_vol text;v record;
begin
 foreach f in array array['register_commercial_service_reference(uuid,uuid,text,text,uuid)',
 'retire_commercial_service_reference(uuid,uuid,uuid)',
 'list_commercial_service_references(uuid,uuid,uuid,text)',
 'create_commercial_proposal(uuid,uuid,uuid,text,integer,bigint,text,text,date,uuid)',
 'revise_commercial_proposal(uuid,uuid,uuid,integer,integer,bigint,text,text,date,uuid)',
 'list_commercial_proposals(uuid,uuid,uuid)',
 'list_commercial_proposal_versions(uuid,uuid,uuid,integer)',
 'decide_commercial_proposal(uuid,uuid,uuid,integer,integer,text,uuid)',
 'get_commercial_proposal_review(uuid,uuid,uuid,integer)',
 'list_commercial_proposal_review_history(uuid,uuid,uuid,integer)',
 'get_commercial_report(uuid,uuid)',
 'export_commercial_report(uuid,uuid)'] loop
  expected_vol:=case when f like 'list_%' or f like 'get_%' then 's' else 'v' end;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and p.provolatile::text=expected_vol and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'Unsafe RPC %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC grant % %',f,r;end if;
  end loop;
 end loop;
 if (select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like '%commercial%')<>12 then raise exception 'Unexpected commercial RPC';end if;
 foreach f in array array['seed_commercial_module()',
 'guard_commercial_service_reference()',
 'commercial_access(uuid,uuid)',
 'lock_commercial_manager(uuid,uuid)',
 'guard_commercial_proposal()',
 'guard_commercial_proposal_version()',
 'validate_commercial_proposal_terms(integer,bigint,text,text,date,uuid)',
 'guard_commercial_proposal_decision()',
 'commercial_report(uuid,uuid,timestamptz)',
 'commercial_effective_state(boolean,boolean,date,date,text)','audit_commercial_proposal_decision()'] loop
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('sv_private.'||f) and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'Unsafe helper %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'sv_private.'||f,'EXECUTE') then raise exception 'Exposed helper % %',f,r;end if;
  end loop;
 end loop;
 foreach t in array array['commercial_service_references','commercial_proposals','commercial_proposal_versions','commercial_proposal_decisions','audit_events'] loop
  if not exists(select 1 from pg_class where oid=to_regclass('sv_private.'||t) and relrowsecurity) then raise exception 'RLS missing %',t;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_table_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') or has_any_column_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Direct access % %',r,t;end if;
  end loop;
 end loop;
 for v in select * from (values
 ('organization_commercial_module','public.organizations','seed_commercial_module()',5),
 ('commercial_service_reference_immutable','sv_private.commercial_service_references','guard_commercial_service_reference()',27),
 ('commercial_proposal_immutable','sv_private.commercial_proposals','guard_commercial_proposal()',31),
 ('commercial_proposal_version_immutable','sv_private.commercial_proposal_versions','guard_commercial_proposal_version()',31),
 ('commercial_proposal_decision_immutable','sv_private.commercial_proposal_decisions','guard_commercial_proposal_decision()',31),
 ('commercial_proposal_decision_audit','sv_private.commercial_proposal_decisions','audit_commercial_proposal_decision()',5)
 ) as trg(name,relation,fn,kind) loop
  if not exists(select 1 from pg_trigger where tgname=v.name and tgrelid=to_regclass(v.relation) and tgfoid=to_regprocedure('sv_private.'||v.fn) and tgtype=v.kind and not tgisinternal and tgenabled='O') then raise exception 'Missing or misbound trigger %',v.name;end if;
 end loop;
 if not exists(select 1 from pg_constraint where conrelid='sv_private.commercial_proposals'::regclass and conname='commercial_proposal_head_fk' and contype='f' and convalidated and condeferrable and condeferred and confrelid='sv_private.commercial_proposal_versions'::regclass and pg_get_constraintdef(oid) like 'FOREIGN KEY (organization_id, client_id, id, current_version) REFERENCES sv_private.commercial_proposal_versions(organization_id, client_id, proposal_id, version)%') then raise exception 'Missing verified head FK';end if;
 if not exists(select 1 from pg_constraint where conrelid='sv_private.commercial_service_references'::regclass and contype='f' and convalidated and confrelid='public.clients'::regclass and pg_get_constraintdef(oid) like 'FOREIGN KEY (organization_id, client_id) REFERENCES public.clients(organization_id, id)%') then raise exception 'Reference client FK';end if;
 if not exists(select 1 from pg_constraint where conrelid='sv_private.commercial_proposals'::regclass and contype='f' and convalidated and confrelid='sv_private.commercial_service_references'::regclass and pg_get_constraintdef(oid) like 'FOREIGN KEY (organization_id, client_id, reference_id) REFERENCES sv_private.commercial_service_references(organization_id, client_id, id)%') then raise exception 'Proposal reference FK';end if;
 if not exists(select 1 from pg_constraint where conrelid='sv_private.commercial_proposal_versions'::regclass and contype='f' and convalidated and confrelid='sv_private.commercial_proposals'::regclass and pg_get_constraintdef(oid) like 'FOREIGN KEY (organization_id, client_id, proposal_id) REFERENCES sv_private.commercial_proposals(organization_id, client_id, id)%') then raise exception 'Version scope FK';end if;
 if not exists(select 1 from pg_constraint where conrelid='sv_private.commercial_proposal_decisions'::regclass and contype='f' and convalidated and confrelid='sv_private.commercial_proposal_versions'::regclass and pg_get_constraintdef(oid) like 'FOREIGN KEY (organization_id, client_id, proposal_id, version) REFERENCES sv_private.commercial_proposal_versions(organization_id, client_id, proposal_id, version)%') then raise exception 'Decision scope FK';end if;
end $$;
commit;
select 'F22.05 contract: 12 RPC, 11 helpers, RLS, grants, triggers and scoped FKs passed' as result;
