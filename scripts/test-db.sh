#!/usr/bin/env bash
set -euo pipefail
: "${DATABASE_URL:?Set DATABASE_URL to an EMPTY disposable PostgreSQL database}"
# Guard against mistakenly targeting an existing or production database.
[[ "${ALLOW_DISPOSABLE_DB_TEST:-}" == "1" ]] || { echo "Set ALLOW_DISPOSABLE_DB_TEST=1 only for an empty disposable database." >&2; exit 1; }
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f tests/sql/bootstrap.sql
# Negative control: a second bootstrap must reject the initialized disposable database.
if repeat_bootstrap=$(psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f tests/sql/bootstrap.sql 2>&1); then
  echo "FAIL: bootstrap accepted nonempty database" >&2; exit 1
fi
[[ "$repeat_bootstrap" == *SV_TEST_DB_NOT_EMPTY* ]] || { echo "FAIL: expected disposable database guard" >&2; exit 1; }
echo "PASS disposable database guard"
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200001_core_multi_tenant.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/isolation.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200002_identity_invitations.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/identity.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200003_staff_audit.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/staff_audit.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200004_guard_queue.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/guard_queue.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200005_personnel_credentials.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/personnel.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200006_shifts_attendance.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/attendance.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200007_attendance_sync.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/attendance_sync.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200008_patrol_configuration.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/patrol_configuration.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200009_patrol_execution.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/patrol_execution.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200010_patrol_evidence_reports.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/patrol_evidence.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200011_patrol_sync.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/patrol_sync.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200012_operational_instructions.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/instructions.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200013_digital_logbook.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/logbook.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200014_visitor_register.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/visitors.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200015_incident_management.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/incidents.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f04_integral.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200016_shift_handovers.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/handovers.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200017_handover_photos.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/handover_photos.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200018_handover_signatures.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/handover_signatures.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200019_handover_master_report.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/handover_master.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200020_handover_master_scope_lock.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f05_contract.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f05_integral.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200021_monitoring_overview.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/monitoring.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200022_monitoring_locations.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/monitoring_locations.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200023_client_portal.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/client_portal.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200024_monitoring_statistics.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/monitoring_statistics.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f06_integral.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200025_coverage_targets.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/coverage.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200026_coverage_weekly.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200027_shift_substitutions.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200028_shift_absences.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/coverage_forecast.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/shift_substitutions.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/shift_absences.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f07_contract.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f07_integral.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200029_equipment_catalog.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/equipment_catalog.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200030_equipment_custody.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/equipment_custody.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200031_equipment_maintenance.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/equipment_maintenance.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200032_equipment_losses.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/equipment_losses.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f08_contract.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f08_integral.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200033_supervision_records.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/supervision_records.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200034_supervision_visits.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/supervision_visits.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200035_supervision_findings.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/supervision_findings.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200036_supervision_evidence.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/supervision_evidence.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200037_form_templates.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200038_form_responses.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200039_form_distribution.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200040_form_response_evidence.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200041_form_integrity.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200042_visitor_preregistration.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200043_visitor_invitations.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200044_visitor_arrival.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200045_visitor_reporting.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200046_visitor_integrity.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200047_vehicle_catalog.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200048_vehicle_movements.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200049_vehicle_access.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200050_vehicle_reporting.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200051_vehicle_export_integrity.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200052_panic_drills.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200053_panic_drill_management.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200054_panic_drill_followups.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200055_panic_drill_reporting.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200056_panic_drill_integrity.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/form_templates.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/form_responses.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/form_distribution.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/form_response_evidence.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f10_contract.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f10_integral.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/visitor_preregistration.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/visitor_invitations.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/visitor_arrival.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/visitor_reporting.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f11_contract.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f11_integral.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/vehicle_catalog.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/vehicle_movements.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/vehicle_access.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/vehicle_reporting.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f12_contract.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f12_integral.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/panic_drills.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/panic_drill_management.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/panic_drill_followups.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/panic_drill_reporting.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f13_contract.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f13_integral.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200057_communication_channels.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/communication_channels.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200058_communication_messages.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/communication_messages.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200059_communication_receipts.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/communication_receipts.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200060_communication_history.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/communication_history.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200061_communication_integrity.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/communication_channels.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/communication_messages.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/communication_receipts.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/communication_history.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f14_contract.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f14_integral.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200062_automation_rules.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200063_automation_simulations.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200064_automation_reviews.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200065_automation_history.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200066_automation_integrity.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200067_integration_drafts.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200068_integration_mappings.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200069_integration_reconciliation.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200070_integration_history.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200071_integration_integrity.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/automation_rules.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/automation_simulations.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/automation_reviews.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/automation_history.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f15_contract.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f15_integral.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/integration_drafts.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/integration_mappings.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/integration_reconciliation.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f16_contract.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f16_integral.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200072_indicator_definitions.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200073_indicator_values.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200074_indicator_dashboard.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200075_indicator_reporting.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/indicator_definitions.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/indicator_values.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f17_contract.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f17_integral.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200076_goods_catalog.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/goods_catalog.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200077_goods_movements.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200078_goods_authorizations.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200079_goods_history.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/goods_movements.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/goods_authorizations.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f18_contract.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f18_integral.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200080_parcel_receiving_points.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/parcel_receiving_points.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200081_parcel_receipts.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/parcel_receipts.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200082_parcel_custody.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/parcel_custody.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200083_parcel_history.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/parcel_history.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f19_contract.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f19_integral.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200084_emergency_coordination_points.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/emergency_coordination_points.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200085_emergency_simulated_events.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/emergency_simulated_events.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200086_emergency_simulation_coordination.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/emergency_simulation_coordination.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200087_emergency_simulation_history.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/emergency_simulation_history.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f20_contract.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f20_integral.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200088_prepayroll_periods.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/prepayroll_periods.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200089_prepayroll_consolidation.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/prepayroll_consolidation.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200090_prepayroll_review.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/prepayroll_review.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200091_prepayroll_history.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/prepayroll_history.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200092_prepayroll_integrity.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f21_contract.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f21_integral.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200093_commercial_service_catalog.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/commercial_service_references.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200094_commercial_proposal_drafts.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/commercial_proposal_drafts.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200095_commercial_proposal_review.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/commercial_proposal_review.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200096_commercial_reports.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/commercial_reports.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/202612200097_commercial_integrity.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f22_contract.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f22_integral.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f23_security_isolation.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/checks/verify-schema.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f09_contract.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/f09_integral.sql
bash scripts/test-db-concurrency.sh
bash scripts/test-db-supervision-concurrency.sh
bash scripts/test-db-forms-concurrency.sh

bash scripts/test-db-visitors-concurrency.sh

bash scripts/test-db-vehicle-movements-concurrency.sh

bash scripts/test-db-vehicle-access-concurrency.sh

bash scripts/test-db-panic-drill-concurrency.sh

bash scripts/test-db-panic-followup-concurrency.sh

bash scripts/test-db-communication-concurrency.sh

bash scripts/test-db-communication-receipt-concurrency.sh

bash scripts/test-db-f14-concurrency.sh

bash scripts/test-db-f15-concurrency.sh

bash scripts/test-db-f16-concurrency.sh

bash scripts/test-db-f17-concurrency.sh

bash scripts/test-db-f18-concurrency.sh

bash scripts/test-db-f19-concurrency.sh

bash scripts/test-db-f20-concurrency.sh

bash scripts/test-db-f21-review-concurrency.sh

bash scripts/test-db-f22-concurrency.sh

bash scripts/test-db-f22-proposals-concurrency.sh

bash scripts/test-db-f22-review-concurrency.sh

bash scripts/test-db-f22-report-concurrency.sh

bash scripts/test-db-f22-integrity-concurrency.sh
