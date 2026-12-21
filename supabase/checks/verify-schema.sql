-- STG.02: catalog-only verification. Run as project database administrator AFTER migrations.
-- No application records or secret values are read. No changes are made.
begin read only;
do $$
declare
  expected text[] := array[
    'public.clients',
    'public.organization_members',
    'public.organization_modules',
    'public.organizations',
    'public.posts',
    'public.site_assignments',
    'public.sites',
    'sv_private.attendance_events',
    'sv_private.attendance_operations',
    'sv_private.attendance_site_locations',
    'sv_private.audit_events',
    'sv_private.client_portal_grants',
    'sv_private.coverage_targets',
    'sv_private.coverage_weekly_slots',
    'sv_private.equipment_assets',
    'sv_private.equipment_custodies',
    'sv_private.equipment_maintenance',
    'sv_private.equipment_losses',
    'sv_private.guard_connectivity_checks',
    'sv_private.handover_master_reports',
    'sv_private.handover_photos',
    'sv_private.handover_signatures',
    'sv_private.incident_transitions',
    'sv_private.incidents',
    'sv_private.instruction_receipts',
    'sv_private.instruction_revisions',
    'sv_private.logbook_entries',
    'sv_private.operational_instructions',
    'sv_private.organization_invitations',
    'sv_private.patrol_evidence',
    'sv_private.patrol_evidence_key',
    'sv_private.patrol_evidence_receipts',
    'sv_private.patrol_point_codes',
    'sv_private.patrol_points',
    'sv_private.patrol_reports',
    'sv_private.patrol_route_revisions',
    'sv_private.patrol_route_steps',
    'sv_private.patrol_routes',
    'sv_private.patrol_run_steps',
    'sv_private.patrol_runs',
    'sv_private.patrol_visits',
    'sv_private.personnel_credentials',
    'sv_private.personnel_posts',
    'sv_private.personnel_profiles',
    'sv_private.platform_staff',
    'sv_private.provision_approvals',
    'sv_private.shift_handovers',
    'sv_private.shift_substitutions',
    'sv_private.shift_absences',
    'sv_private.supervision_records',
    'sv_private.supervision_visits',
    'sv_private.supervision_findings',
    'sv_private.supervision_finding_events',
    'sv_private.supervision_finding_photos',
    'sv_private.form_templates',
    'sv_private.form_template_versions',
    'sv_private.form_responses',
    'sv_private.form_assignments',
    'sv_private.form_response_photos',
    'sv_private.visitor_preregistrations',
    'sv_private.visitor_invitations',
    'sv_private.visitor_visits',
    'sv_private.vehicles',
    'sv_private.vehicle_movements',
    'sv_private.panic_drills',
    'sv_private.panic_drill_events',
    'sv_private.panic_drill_followups',
    'sv_private.panic_drill_workflow_locks',
    'sv_private.work_shifts'
  ];
  item text;
  relation oid;
  rpc record;
  fn oid;
  rls boolean;
begin
  foreach item in array expected loop
    relation := to_regclass(item);
    if relation is null then raise exception 'Missing table: %', item; end if;
    select relrowsecurity into rls from pg_class where oid=relation;
    if rls is distinct from true then raise exception 'RLS disabled: %', item; end if;
    if has_any_column_privilege('anon', relation, 'SELECT,INSERT,UPDATE,REFERENCES')
       or has_table_privilege('anon', relation, 'DELETE,TRUNCATE,TRIGGER')
    then raise exception 'Unexpected anonymous privilege: %', item; end if;
    if item like 'sv_private.%' and (
       has_any_column_privilege('authenticated', relation, 'SELECT,INSERT,UPDATE,REFERENCES')
       or has_table_privilege('authenticated', relation, 'DELETE,TRUNCATE,TRIGGER'))
    then raise exception 'Unexpected direct authenticated privilege: %', item; end if;
  end loop;

  for rpc in select * from (values
    ('public.bootstrap_organization(text,uuid)',null),
    ('public.provision_organization(uuid,text,uuid)','service_role'),
    ('public.bootstrap_platform_staff(uuid)','service_role'),
    ('public.configure_patrol_evidence_key(text)','service_role'),
    ('public.monitoring_overview(uuid,uuid,integer)','authenticated'),
    ('public.monitoring_locations(uuid,uuid,integer)','authenticated'),
    ('public.monitoring_statistics(uuid,uuid,integer)','authenticated'),
    ('public.client_portal_overview(uuid,integer)','authenticated'),
    ('public.grant_client_portal(uuid,uuid,text)','authenticated'),
    ('public.revoke_client_portal(uuid,uuid,uuid)','authenticated'),
    ('public.coverage_overview(uuid,uuid,integer)','authenticated'),
    ('public.set_coverage_target(uuid,uuid,uuid,integer)','authenticated'),
    ('public.coverage_forecast(uuid,uuid,uuid,date)','authenticated'),
    ('public.set_coverage_weekly_slot(uuid,uuid,uuid,integer,integer,text,integer)','authenticated'),
    ('public.list_substitution_shifts(uuid,uuid)','authenticated'),
    ('public.substitution_candidates(uuid,uuid)','authenticated'),
    ('public.request_shift_substitution(uuid,uuid,uuid,text)','authenticated'),
    ('public.decide_shift_substitution(uuid,uuid,boolean)','authenticated'),
    ('public.list_shift_substitutions(uuid,uuid)','authenticated'),
    ('public.record_shift_absence(uuid,uuid,text)','authenticated'),
    ('public.withdraw_shift_absence(uuid,uuid)','authenticated'),
    ('public.list_shift_absences(uuid,uuid,date,date)','authenticated'),
    ('public.register_equipment(uuid,uuid,text,text,text)','authenticated'),
    ('public.retire_equipment(uuid,uuid)','authenticated'),
    ('public.list_equipment(uuid,uuid,text,boolean)','authenticated'),
    ('public.issue_equipment(uuid,uuid,uuid,uuid,uuid,text)','authenticated'),
    ('public.return_equipment(uuid,uuid,uuid,text)','authenticated'),
    ('public.get_equipment_asset(uuid,uuid)','authenticated'),
    ('public.list_equipment_custodies(uuid,uuid,uuid)','authenticated'),
    ('public.list_equipment_guards(uuid,uuid,text)','authenticated'),
    ('public.open_equipment_maintenance(uuid,uuid,uuid,text)','authenticated'),
    ('public.complete_equipment_maintenance(uuid,uuid,uuid,text)','authenticated'),
    ('public.get_equipment_maintenance(uuid,uuid)','authenticated'),
    ('public.list_equipment_maintenance(uuid,uuid,uuid)','authenticated'),
    ('public.report_equipment_loss(uuid,uuid,uuid,text)','authenticated'),
    ('public.recover_equipment(uuid,uuid,uuid,text)','authenticated'),
    ('public.get_equipment_loss(uuid,uuid)','authenticated'),
    ('public.list_equipment_losses(uuid,uuid,uuid)','authenticated'),
    ('public.submit_supervision(uuid,uuid,uuid,text,text,text,text,text)','authenticated'),
    ('public.list_supervisions(uuid,uuid,uuid)','authenticated'),
    ('public.list_supervision_candidates(uuid,uuid,uuid)','authenticated'),
    ('public.plan_supervision_visit(uuid,uuid,uuid,uuid,timestamp,timestamp,text)','authenticated'),
    ('public.cancel_supervision_visit(uuid,uuid,uuid)','authenticated'),
    ('public.complete_supervision_visit(uuid,uuid,uuid,uuid,text,text,text,text,text)','authenticated'),
    ('public.list_supervision_visits(uuid,uuid,uuid)','authenticated'),
    ('public.get_supervision_finding_source(uuid,uuid,uuid)','authenticated'),
    ('public.create_supervision_finding(uuid,uuid,uuid,text,text,text)','authenticated'),
    ('public.transition_supervision_finding(uuid,uuid,uuid,uuid,text,text,uuid,timestamp,text,integer)','authenticated'),
    ('public.list_supervision_findings(uuid,uuid,uuid)','authenticated'),
    ('public.get_supervision_finding_detail(uuid,uuid,uuid)','authenticated'),
    ('public.list_supervision_finding_history(uuid,uuid,uuid,integer)','authenticated'),
    ('public.list_supervision_finding_photos(uuid,uuid,uuid)','authenticated'),
    ('public.save_supervision_finding_photo(uuid,uuid,uuid,integer,uuid,text,integer,text)','authenticated'),
    ('public.get_supervision_finding_photo(uuid,uuid,uuid,uuid,text)','authenticated'),
    ('public.create_form_template(uuid,uuid,text,text,jsonb)','authenticated'),
    ('public.save_form_draft(uuid,uuid,uuid,integer,text,jsonb)','authenticated'),
    ('public.publish_form_template(uuid,uuid,uuid,integer)','authenticated'),
    ('public.list_form_templates(uuid,uuid,text)','authenticated'),
    ('public.get_form_template(uuid,uuid,uuid,integer)','authenticated'),
    ('public.validate_form_preview(uuid,uuid,uuid,integer,jsonb)','authenticated'),
    ('public.submit_form_response(uuid,uuid,uuid,uuid,uuid,jsonb)','authenticated'),
    ('public.list_form_recipients(uuid,uuid,uuid)','authenticated'),
    ('public.assign_form(uuid,uuid,uuid,uuid,uuid,uuid)','authenticated'),
    ('public.cancel_form_assignment(uuid,uuid,uuid)','authenticated'),
    ('public.list_form_assignments(uuid,uuid,uuid,uuid,uuid)','authenticated'),
    ('public.list_my_form_assignments(uuid,uuid)','authenticated'),
    ('public.get_my_form_assignment(uuid,uuid)','authenticated'),
    ('public.submit_assigned_form(uuid,uuid,jsonb)','authenticated'),
    ('public.list_form_responses(uuid,uuid,uuid,uuid)','authenticated'),
    ('public.get_form_response(uuid,uuid,uuid)','authenticated'),
    ('public.list_form_response_photos(uuid,uuid,uuid)','authenticated'),
    ('public.save_form_response_photo(uuid,uuid,uuid,uuid,text,integer,text)','authenticated'),
    ('public.get_form_response_photo(uuid,uuid,uuid,uuid,text)','authenticated'),
    ('public.export_form_response(uuid,uuid,uuid)','authenticated'),
    ('public.create_visitor_preregistration(uuid,uuid,uuid,uuid,text,text,timestamp,timestamp,text)','authenticated'),
    ('public.cancel_visitor_preregistration(uuid,uuid,uuid)','authenticated'),
    ('public.list_visitor_preregistrations(uuid,uuid,text,uuid)','authenticated'),
    ('public.issue_visitor_invitation(uuid,uuid,uuid,uuid)','authenticated'),
    ('public.revoke_visitor_invitation(uuid,uuid,uuid,uuid)','authenticated'),
    ('public.get_visitor_invitation_history(uuid,uuid,uuid)','authenticated'),
    ('public.list_shift_visitor_invitations(uuid,uuid,integer)','authenticated'),
    ('public.resolve_visitor_invitation(uuid,uuid,uuid)','authenticated'),
    ('public.confirm_visitor_arrival(uuid,uuid,uuid,uuid,boolean)','authenticated'),
    ('public.report_visitor_preregistrations(uuid,uuid,date,date,uuid,text,integer)','authenticated'),
    ('public.export_visitor_preregistrations(uuid,uuid,date,date,uuid,text)','authenticated'),
    ('public.register_vehicle(uuid,uuid,uuid,text,text,text,text,text,text)','authenticated'),
    ('public.retire_vehicle(uuid,uuid,uuid)','authenticated'),
    ('public.list_vehicles(uuid,uuid,text,text,text,text)','authenticated'),
    ('public.register_vehicle_entry(uuid,uuid,uuid,text,text,text,boolean)','authenticated'),
    ('public.register_vehicle_exit(uuid,uuid,uuid,uuid,boolean)','authenticated'),
    ('public.list_shift_vehicle_presence(uuid,uuid,integer)','authenticated'),
    ('public.register_vehicle_entry_linked(uuid,uuid,uuid,text,text,text,boolean,uuid)','authenticated'),
    ('public.validate_vehicle_access(uuid,uuid,text,text,text,uuid)','authenticated'),
    ('public.list_shift_vehicle_links(uuid,uuid,integer)','authenticated'),
    ('public.report_vehicle_movements(uuid,uuid,date,date,uuid,text,text,text,integer)','authenticated'),
    ('public.export_vehicle_movements(uuid,uuid,date,date,uuid,text,text,text)','authenticated'),
    ('public.record_panic_drill(uuid,uuid,uuid,text,boolean)','authenticated'),
    ('public.list_panic_drills(uuid,uuid,integer)','authenticated'),
    ('public.list_panic_drill_queue(uuid,uuid,text,integer)','authenticated'),
    ('public.transition_panic_drill(uuid,uuid,uuid,uuid,text,text,text,text,boolean)','authenticated'),
    ('public.record_panic_drill_followup(uuid,uuid,uuid,uuid,text,text,text,text,boolean)','authenticated'),
    ('public.list_panic_drill_followups(uuid,uuid,text,integer)','authenticated'),
    ('public.report_panic_drills(uuid,uuid,date,date,uuid,text,integer)','authenticated'),
    ('public.export_panic_drill_metrics(uuid,uuid,date,date)','authenticated')
  ) as checks(signature, permitted_role) loop
    fn := to_regprocedure(rpc.signature);
    if fn is null then raise exception 'Missing RPC: %', rpc.signature; end if;
    if has_function_privilege('anon',fn,'EXECUTE') then raise exception 'Anonymous RPC execution: %',rpc.signature; end if;
    if rpc.permitted_role is not null and not has_function_privilege(rpc.permitted_role,fn,'EXECUTE') then raise exception 'Missing required RPC permission: %',rpc.signature; end if;
    if (rpc.permitted_role='service_role' or rpc.permitted_role is null) and has_function_privilege('authenticated',fn,'EXECUTE')
    then raise exception 'Privileged RPC executable by authenticated users: %',rpc.signature; end if;
    if rpc.permitted_role is null and has_function_privilege('service_role',fn,'EXECUTE') then raise exception 'Deprecated bootstrap RPC executable: %',rpc.signature; end if;
  end loop;
end $$;
select 'PASS' as result, 69 as expected_rls_tables, 104 as checked_rpc_permissions;
commit;
