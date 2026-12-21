#!/usr/bin/env bash
set -euo pipefail
: "${DATABASE_URL:?Set DATABASE_URL to an EMPTY disposable PostgreSQL database}"
# Guard against mistakenly targeting an existing or production database.
[[ "${ALLOW_DISPOSABLE_DB_TEST:-}" == "1" ]] || { echo "Set ALLOW_DISPOSABLE_DB_TEST=1 only for an empty disposable database." >&2; exit 1; }
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/bootstrap.sql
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
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/checks/verify-schema.sql
