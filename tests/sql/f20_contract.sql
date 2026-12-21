\set ON_ERROR_STOP on
begin read only;
do $$ declare f text;r text;t text;priv text;expected_vol text;
begin
 foreach f in array array[
 'register_emergency_coordination_point(uuid,uuid,uuid,uuid)','retire_emergency_coordination_point(uuid,uuid,uuid)','list_emergency_coordination_points(uuid,uuid,uuid,text)',
 'can_record_emergency_simulation(uuid,uuid)','record_emergency_simulated_event(uuid,uuid,uuid,text,text,text,boolean)','list_shift_emergency_simulated_events(uuid,uuid)',
 'advance_emergency_simulation(uuid,uuid,uuid,uuid,integer,text,boolean)','list_emergency_simulation_coordination(uuid,uuid,uuid,text)',
 'list_emergency_simulation_history(uuid,uuid,integer,timestamptz,uuid,text)','get_emergency_simulation_report(uuid,uuid,integer)','export_emergency_simulation_report(uuid,uuid,integer)'] loop
  expected_vol:=case when f like 'list_%' or f like 'get_%' or f like 'validate_%' or f like 'can_%' then 's' else 'v' end;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and p.provolatile::text=expected_vol and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC grant % %',f,r;end if;
  end loop;
 end loop;
 if (select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like '%emergency%')<>11 then raise exception 'Unexpected emergency RPC or overload';end if;
 foreach f in array array['seed_emergencies_module()','guard_emergency_coordination_point()','emergency_coordination_point_access(uuid,uuid)','lock_emergency_manager(uuid,uuid)','guard_emergency_simulated_event()','lock_emergency_operator_shift(uuid,uuid)','read_emergency_operator_shift(uuid,uuid)','guard_emergency_simulation_transition()','require_emergency_simulation_history(uuid,uuid,integer)','emergency_simulation_report(uuid,uuid,integer)'] loop
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('sv_private.'||f) and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'Missing or unsafe helper %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'sv_private.'||f,'EXECUTE') then raise exception 'Private helper exposed % %',f,r;end if;
  end loop;
 end loop;
 foreach t in array array['emergency_coordination_points','emergency_simulated_events','emergency_simulation_transitions','work_shifts','audit_events'] loop
  if not exists(select 1 from pg_class c where c.oid=to_regclass('sv_private.'||t) and c.relrowsecurity) then raise exception 'Source RLS %',t;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
    if has_table_privilege(r,'sv_private.'||t,priv) then raise exception 'Direct source privilege % % %',t,r,priv;end if;
   end loop;
   if has_any_column_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Direct source column privilege % %',t,r;end if;
  end loop;
 end loop;
 if not exists(select 1 from pg_trigger where tgname='organization_emergencies_module' and tgrelid='public.organizations'::regclass and not tgisinternal and tgenabled='O') then raise exception 'Missing opt-in trigger';end if;
 foreach t in array array['emergency_coordination_point_immutable','emergency_simulated_event_immutable','emergency_simulation_transition_immutable'] loop
  if not exists(select 1 from pg_trigger where tgname=t and not tgisinternal and tgenabled='O') then raise exception 'Missing immutable trigger %',t;end if;
 end loop;
 foreach t in array array['emergency_coordination_point_active_post','emergency_coordination_point_site_cursor','emergency_simulated_event_shift_recent','emergency_simulated_event_site_recent','emergency_simulation_event_site_cursor','emergency_simulation_transition_site_recent'] loop
  if not exists(select 1 from pg_index i where i.indexrelid=to_regclass('sv_private.'||t) and i.indisvalid and i.indisready) then raise exception 'Missing valid index %',t;end if;
 end loop;
 if not exists(select 1 from pg_index where indexrelid='sv_private.emergency_coordination_point_active_post'::regclass and indisunique and indpred is not null) then raise exception 'Missing active point uniqueness';end if;
 if not exists(select 1 from pg_constraint where conrelid='sv_private.emergency_simulation_transitions'::regclass and contype='u' and convalidated and pg_get_constraintdef(oid)='UNIQUE (event_id, version)') then raise exception 'Missing version uniqueness';end if;
 if not exists(select 1 from pg_constraint where conrelid='sv_private.emergency_simulation_transitions'::regclass and contype='f' and convalidated and confrelid='sv_private.emergency_simulated_events'::regclass) then raise exception 'Missing scoped transition FK';end if;
 if (select count(*) from pg_constraint where conrelid='sv_private.emergency_simulated_events'::regclass and contype='f' and convalidated and confrelid in ('sv_private.emergency_coordination_points'::regclass,'sv_private.work_shifts'::regclass))<>2 then raise exception 'Missing scoped event FKs';end if;
 foreach t in array array['emergency_simulated_events','emergency_simulation_transitions'] loop
  if not exists(select 1 from pg_constraint where conrelid=to_regclass('sv_private.'||t) and contype='c' and convalidated and pg_get_constraintdef(oid)='CHECK (simulation_only)') then raise exception 'Missing simulation invariant %',t;end if;
  if not exists(select 1 from pg_attribute where attrelid=to_regclass('sv_private.'||t) and attname='simulation_only' and attnotnull and not attisdropped) then raise exception 'Nullable simulation marker %',t;end if;
 end loop;
end $$;
rollback;
select 'F20.05 11 RPCs, ten private helpers, RLS, triggers, indexes, simulation invariants and scoped FK contract passed' as result;
