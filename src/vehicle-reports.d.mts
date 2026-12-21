export {validVisitorReportRange as validVehicleReportRange,defaultVisitorReportRange as defaultVehicleReportRange} from "./visitor-reports.mjs";
export const VEHICLE_REPORT_STATES:readonly string[];
export function vehicleReportState(v:unknown):string|null;
export function validVehicleReportType(v:unknown):boolean;
export function validVehicleReportUsage(v:unknown):boolean;
