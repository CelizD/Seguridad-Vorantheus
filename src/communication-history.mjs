import {isUuid} from "./identity.mjs";
import {CHANNEL_KINDS,validChannelCode,canManageChannels,canReadChannels} from "./communication.mjs";
import {validVisitorReportRange} from "./visitor-reports.mjs";
export {defaultVisitorReportRange as defaultCommunicationHistoryRange} from "./visitor-reports.mjs";
export const HISTORY_STATES=Object.freeze({active:"Activos",archived:"Archivados",all:"Todos"});
export const HISTORY_SCOPES=Object.freeze({personal:"Mi actividad",site:"Toda la instalación"});
const owns=(obj,v)=>typeof v==="string"&&Object.hasOwn(obj,v);
export function validCommunicationHistoryFilters(role,from,until,kind,state,scope,before){
 return canReadChannels(role)&&validVisitorReportRange(from,until)&&
 (kind===null||owns(CHANNEL_KINDS,kind))&&owns(HISTORY_STATES,state)&&owns(HISTORY_SCOPES,scope)&&
 (canManageChannels(role)||(state==="active"&&scope==="personal"))&&(before===null||isUuid(before));
}
const exact=(obj,keys)=>obj!==null&&typeof obj==="object"&&!Array.isArray(obj)&&Object.keys(obj).length===keys.length&&keys.every(k=>Object.hasOwn(obj,k));
const time=x=>typeof x==="string"&&Number.isFinite(Date.parse(x));
export function validCommunicationHistory(data,org,site,from,until,kind,state,scope){
 if(!exact(data,["format","organization_id","site_id","scope","state","kind","from","until","as_of","rows"])||
 data.format!=="vorantheus-communication-history-v1"||!isUuid(org)||!isUuid(site)||data.organization_id!==org||data.site_id!==site||data.from!==from||data.until!==until||data.kind!==kind||data.state!==state||data.scope!==scope||
 !validVisitorReportRange(from,until)||!owns(HISTORY_STATES,state)||!owns(HISTORY_SCOPES,scope)||(kind!==null&&!owns(CHANNEL_KINDS,kind))||!time(data.as_of)||!Array.isArray(data.rows)||data.rows.length>51)return false;
 const seen=new Set(),start=Date.parse(from+"T00:00:00Z"),end=Date.parse(until+"T00:00:00Z");
 return data.rows.every(r=>{
  if(!exact(r,["message_id","channel_id","channel_code","channel_kind","archived","sent_at","mine","acknowledged_at"])||
   !isUuid(r.message_id)||seen.has(r.message_id)||!isUuid(r.channel_id)||!validChannelCode(r.channel_code)||!owns(CHANNEL_KINDS,r.channel_kind)||
   (kind!==null&&r.channel_kind!==kind)||typeof r.archived!=="boolean"||(state==="active"&&r.archived)||(state==="archived"&&!r.archived)||
   !time(r.sent_at)||Date.parse(r.sent_at)<start||Date.parse(r.sent_at)>=end||typeof r.mine!=="boolean"||
   (r.acknowledged_at!==null&&(!time(r.acknowledged_at)||Date.parse(r.acknowledged_at)<Date.parse(r.sent_at)||r.mine))||
   (scope==="personal"&&!r.mine&&r.acknowledged_at===null))return false;
  seen.add(r.message_id);return true;
 });
}
