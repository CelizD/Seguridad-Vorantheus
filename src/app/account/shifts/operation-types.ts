import type { AttendanceStatus } from "../../../attendance-queue.mjs";
export type Operation={operation_id:string;request_id:string;user_id:string;shift_id:string;kind:"in"|"out";captured_at:string;received_at:string;status:AttendanceStatus;reason:string;event_id:string|null;decided_at:string|null;display_name:string;employee_number:string;site_name:string;post_name:string;time_zone:string};
