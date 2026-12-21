\set ON_ERROR_STOP on
begin read only;
do $$ declare f text;r text;t text;expected_vol text;
begin
 foreach f in array array[
 'create_prepayroll_period(uuid,date,date,uuid)','retire_prepayroll_period(uuid,uuid)','list_prepayroll_periods(uuid,uuid,text)',
 'list_prepayroll_consolidation(uuid,uuid,uuid)','create_prepayroll_revision(uuid,uuid,uuid)','decide_prepayroll_revision(uuid,uuid,uuid,text,uuid)',
 'get_prepayroll_revision(uuid,uuid)','list_prepayroll_revision_rows(uuid,uuid,uuid,uuid)',
 'list_prepayroll_revision_history(uuid,uuid,integer)','get_prepayroll_preliminary_report(uuid,uuid,uuid)','export_prepayroll_preliminary_report(uuid,uuid,uuid)'] loop
  expected_vol:=case when f like 'list_%' or f like 'get_%' then 's' else 'v' end;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and p.provolatile::text=expected_vol
   and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'Unsafe RPC %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC grant % %',f,r;end if;
  end loop;
 end loop;
 if (select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like '%prepayroll%')<>11 then raise exception 'Unexpected prepayroll RPC';end if;
 foreach f in array array['seed_prepayroll_module()','guard_prepayroll_period()','prepayroll_access(uuid)','lock_prepayroll_manager(uuid)',
 'bump_prepayroll_revision_fence(uuid,uuid)','prevent_prepayroll_history_edit()','prepayroll_projection(uuid,uuid)','prepayroll_blockers(jsonb)',
 'require_prepayroll_history(uuid,uuid)','prepayroll_preliminary_report(uuid,uuid,uuid)','guard_prepayroll_decision_insert()'] loop
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('sv_private.'||f) and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'Unsafe helper %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'sv_private.'||f,'EXECUTE') then raise exception 'Exposed helper % %',f,r;end if;
  end loop;
 end loop;
 foreach t in array array['prepayroll_periods','prepayroll_period_days','prepayroll_revisions','prepayroll_decisions','prepayroll_revision_fences','work_shifts','attendance_events','attendance_operations','shift_absences','shift_substitutions','shift_handovers','audit_events'] loop
  if not exists(select 1 from pg_class where oid=to_regclass('sv_private.'||t) and relrowsecurity) then raise exception 'RLS missing %',t;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_table_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') or has_any_column_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Direct access % %',r,t;end if;
  end loop;
 end loop;
 foreach t in array array['organization_prepayroll_module','prepayroll_period_immutable','prepayroll_revision_immutable','prepayroll_decision_immutable','prepayroll_decision_insert_guard'] loop
  if not exists(select 1 from pg_trigger where tgname=t and not tgisinternal and tgenabled='O') then raise exception 'Missing trigger %',t;end if;
 end loop;
 foreach t in array array['prepayroll_revision_finite_created','prepayroll_decision_finite_created','prepayroll_revision_blocker_integrity'] loop
  if not exists(select 1 from pg_constraint where conname=t and convalidated) then raise exception 'Missing validated constraint %',t;end if;
 end loop;
 foreach t in array array['prepayroll_period_days','prepayroll_revision_fences','prepayroll_revisions','prepayroll_decisions'] loop
  if not exists(select 1 from pg_constraint where conrelid=to_regclass('sv_private.'||t) and contype='f' and convalidated and pg_get_constraintdef(oid) like 'FOREIGN KEY (organization_id, %' and confrelid=case when t='prepayroll_decisions' then 'sv_private.prepayroll_revisions'::regclass else 'sv_private.prepayroll_periods'::regclass end) then raise exception 'Missing scoped FK %',t;end if;
 end loop;
end $$;
commit;
select 'F21.05 contract: 11 public RPC, 11 private helpers, RLS, grants, triggers and validated constraints passed' as result;
