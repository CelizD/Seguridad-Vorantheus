\set ON_ERROR_STOP on
begin;
do $$
declare t text;f text;r text;priv text;
begin
 foreach t in array array['panic_drills','panic_drill_events','panic_drill_followups','panic_drill_workflow_locks'] loop
  if not exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='sv_private' and c.relname=t and c.relrowsecurity) then raise exception 'Missing RLS %',t;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
    if has_table_privilege(r,'sv_private.'||t,priv) then raise exception 'Direct table grant % % %',t,r,priv;end if;
   end loop;
   if has_any_column_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Direct column grant % %',t,r;end if;
  end loop;
 end loop;
 foreach f in array array[
 'record_panic_drill(uuid,uuid,uuid,text,boolean)','list_panic_drills(uuid,uuid,integer)',
 'list_panic_drill_queue(uuid,uuid,text,integer)','transition_panic_drill(uuid,uuid,uuid,uuid,text,text,text,text,boolean)',
 'record_panic_drill_followup(uuid,uuid,uuid,uuid,text,text,text,text,boolean)','list_panic_drill_followups(uuid,uuid,text,integer)',
 'report_panic_drills(uuid,uuid,date,date,uuid,text,integer)','export_panic_drill_metrics(uuid,uuid,date,date)'] loop
  if not has_function_privilege('authenticated','public.'||f,'EXECUTE') or has_function_privilege('anon','public.'||f,'EXECUTE') or has_function_privilege('service_role','public.'||f,'EXECUTE') then raise exception 'RPC grant %',f;end if;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) as setting(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
 end loop;
 foreach f in array array['seed_panic_drills_module()','guard_panic_drill()','panic_drill_queue_access(uuid,uuid)','bump_panic_drill_workflow(uuid,uuid)','panic_drill_report(uuid,uuid,date,date,uuid,text,integer,integer)','guard_panic_drill_event_insert()','guard_panic_drill_followup_insert()'] loop
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'sv_private.'||f,'EXECUTE') then raise exception 'Helper grant % %',f,r;end if;
  end loop;
 end loop;
 if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like '%panic%' and p.proname not in ('record_panic_drill','list_panic_drills','list_panic_drill_queue','transition_panic_drill','record_panic_drill_followup','list_panic_drill_followups','report_panic_drills','export_panic_drill_metrics')) then raise exception 'Unexpected panic RPC';end if;
 foreach t in array array['panic_drill_immutable','panic_drill_event_immutable','panic_drill_followup_immutable','panic_drill_event_insert_integrity','panic_drill_followup_insert_integrity'] loop
  if not exists(select 1 from pg_trigger where tgname=t and not tgisinternal and tgenabled='O') then raise exception 'Missing immutable/integrity trigger %',t;end if;
 end loop;
 if not exists(select 1 from pg_constraint where conrelid='sv_private.panic_drills'::regclass and contype='c' and convalidated and pg_get_constraintdef(oid) like '%mode%simulation%') then raise exception 'Missing simulation-only CHECK';end if;
 if not exists(select 1 from pg_constraint where conrelid='sv_private.panic_drill_events'::regclass and confrelid='sv_private.panic_drill_events'::regclass and contype='f' and convalidated)
 or not exists(select 1 from pg_constraint where conrelid='sv_private.panic_drill_followups'::regclass and confrelid='sv_private.panic_drill_followups'::regclass and contype='f' and convalidated)
 or not exists(select 1 from pg_constraint where conrelid='sv_private.panic_drill_followups'::regclass and confrelid='sv_private.panic_drill_events'::regclass and contype='f' and convalidated)
 then raise exception 'Missing receipt constraints';end if;
end $$;
rollback;
select 'F13.05 simulation-only security contract passed' as result;
