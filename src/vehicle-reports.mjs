import {VEHICLE_TYPES,VEHICLE_USAGES} from "./vehicles.mjs";
export {validVisitorReportRange as validVehicleReportRange,defaultVisitorReportRange as defaultVehicleReportRange} from "./visitor-reports.mjs";
export const VEHICLE_REPORT_STATES=Object.freeze(["all","present","departed"]);
export function vehicleReportState(v){return typeof v==="string"&&VEHICLE_REPORT_STATES.includes(v)?v:null;}
export function validVehicleReportType(v){return typeof v==="string"&&(v===""||Object.hasOwn(VEHICLE_TYPES,v));}
export function validVehicleReportUsage(v){return typeof v==="string"&&(v===""||Object.hasOwn(VEHICLE_USAGES,v));}
