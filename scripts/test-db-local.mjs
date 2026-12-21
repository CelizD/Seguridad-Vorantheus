import { PGlite } from "@electric-sql/pglite";
import { readFile } from "node:fs/promises";
const db = new PGlite();
try {
  for (const file of [
    "tests/sql/bootstrap.sql",
    "supabase/migrations/202612200001_core_multi_tenant.sql",
    "tests/sql/isolation.sql",
    "supabase/migrations/202612200002_identity_invitations.sql",
    "tests/sql/identity.sql",
    "supabase/migrations/202612200003_staff_audit.sql",
    "tests/sql/staff_audit.sql",
    "supabase/migrations/202612200004_guard_queue.sql",
    "tests/sql/guard_queue.sql",
    "supabase/migrations/202612200005_personnel_credentials.sql",
    "tests/sql/personnel.sql",
    "supabase/migrations/202612200006_shifts_attendance.sql",
    "tests/sql/attendance.sql",
    "supabase/migrations/202612200007_attendance_sync.sql",
    "tests/sql/attendance_sync.sql",
    "supabase/migrations/202612200008_patrol_configuration.sql",
    "tests/sql/patrol_configuration.sql",
    "supabase/migrations/202612200009_patrol_execution.sql",
    "tests/sql/patrol_execution.sql",
    "supabase/migrations/202612200010_patrol_evidence_reports.sql",
    "tests/sql/patrol_evidence.sql",
    "supabase/migrations/202612200011_patrol_sync.sql",
    "tests/sql/patrol_sync.sql",
    "supabase/migrations/202612200012_operational_instructions.sql",
    "tests/sql/instructions.sql",
    "supabase/migrations/202612200013_digital_logbook.sql",
    "tests/sql/logbook.sql",
    "supabase/migrations/202612200014_visitor_register.sql",
    "tests/sql/visitors.sql",
    "supabase/migrations/202612200015_incident_management.sql",
    "tests/sql/incidents.sql",
    "tests/sql/f04_integral.sql",
    "supabase/migrations/202612200016_shift_handovers.sql",
    "tests/sql/handovers.sql",
    "supabase/migrations/202612200017_handover_photos.sql",
    "tests/sql/handover_photos.sql",
    "supabase/migrations/202612200018_handover_signatures.sql",
    "tests/sql/handover_signatures.sql",
    "supabase/migrations/202612200019_handover_master_report.sql",
    "tests/sql/handover_master.sql",
    "supabase/migrations/202612200020_handover_master_scope_lock.sql",
    "tests/sql/f05_contract.sql",
    "tests/sql/f05_integral.sql",
    "supabase/migrations/202612200021_monitoring_overview.sql",
    "tests/sql/monitoring.sql",
    "supabase/migrations/202612200022_monitoring_locations.sql",
    "tests/sql/monitoring_locations.sql",
  ]) {
    const sql = (await readFile(file,"utf8")).split("\n").filter(line=>!line.startsWith("\\")).join("\n");
    await db.exec(sql);
    console.log("PASS",file);
  }
} finally { await db.close(); }
