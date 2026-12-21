export const VISITOR_REPORT_STATES=Object.freeze(["all","planned","active","expired","cancelled","present","departed"]);
const day=86400000;
function dateMs(v){
 if(typeof v!=="string"||!/^\d{4}-\d{2}-\d{2}$/.test(v))return NaN;
 const ms=Date.parse(v+"T00:00:00Z");
 return Number.isFinite(ms)&&new Date(ms).toISOString().slice(0,10)===v?ms:NaN;
}
export function validVisitorReportRange(from,until){
 const start=dateMs(from),end=dateMs(until);
 return start>=Date.UTC(2000,0,1)&&end<=Date.UTC(2101,0,1)&&end>start&&end-start<=31*day;
}
export function visitorReportState(v){return typeof v==="string"&&VISITOR_REPORT_STATES.includes(v)?v:null;}
export function defaultVisitorReportRange(now=Date.now()){
 const today=Math.floor(now/day)*day;
 return {from:new Date(today-6*day).toISOString().slice(0,10),until:new Date(today+day).toISOString().slice(0,10)};
}
