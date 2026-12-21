import {validVisitorReportRange} from "./visitor-reports.mjs";
import {isUuid} from "./identity.mjs";
export {validVisitorReportRange as validDrillReportRange,defaultVisitorReportRange as defaultDrillReportRange} from "./visitor-reports.mjs";
export const DRILL_COUNT_KEYS=Object.freeze(["total","pending","open_acknowledged","closed","recognized","escalated","pending_review","reviewed","completed","needs_review","requires_followup"]);
export const DRILL_AVG_KEYS=Object.freeze(["avg_ack_seconds","avg_close_seconds","avg_review_seconds"]);
const keys=(v,expected)=>v!==null&&typeof v==="object"&&!Array.isArray(v)&&Object.keys(v).length===expected.length&&expected.every(k=>Object.hasOwn(v,k));
const count=v=>Number.isSafeInteger(v)&&v>=0;
export function validDrillMetricsExport(data,org,site,from,until){
 if(!keys(data,["format","mode","dispatch","organization_id","site_id","from","until","as_of","summary"])||data.format!=="vorantheus-panic-drill-metrics-v1"||data.mode!=="simulation"||data.dispatch!=="not_supported"||!isUuid(org)||!isUuid(site)||data.organization_id!==org||data.site_id!==site||data.from!==from||data.until!==until||!validVisitorReportRange(from,until)||typeof data.as_of!=="string"||!Number.isFinite(Date.parse(data.as_of)))return false;
 const s=data.summary;
 if(!keys(s,[...DRILL_COUNT_KEYS,...DRILL_AVG_KEYS])||!DRILL_COUNT_KEYS.every(k=>count(s[k])))return false;
 if(s.total!==s.pending+s.open_acknowledged+s.closed||s.recognized!==s.open_acknowledged+s.closed||s.escalated!==s.pending_review+s.reviewed||s.closed!==s.completed+s.needs_review||s.escalated>s.recognized||s.requires_followup>s.reviewed)return false;
 return [["avg_ack_seconds","recognized"],["avg_close_seconds","closed"],["avg_review_seconds","reviewed"]].every(([k,n])=>s[n]<5?s[k]===null:count(s[k]));
}
