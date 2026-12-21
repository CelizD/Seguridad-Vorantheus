export const AUTOMATION_EVENTS=Object.freeze({coverage_gap:"Déficit de cobertura por puesto",form_pending_minutes:"Formulario pendiente (minutos)",maintenance_open_minutes:"Mantenimiento abierto (minutos)"});
export const AUTOMATION_ACTIONS=Object.freeze({review_preview:"Vista previa de revisión",notice_preview:"Vista previa de comunicado"});
export const canManageRules=role=>["owner","admin"].includes(role);
export const canReadRules=role=>canManageRules(role)||role==="supervisor";
export const validRuleCode=x=>typeof x==="string"&&/^[A-Z0-9][A-Z0-9-]{0,31}$/.test(x);
export function normalizeRule(code,event,threshold,action,mode){
 if(typeof code!=="string"||code.length>64||typeof event!=="string"||!Object.hasOwn(AUTOMATION_EVENTS,event)||typeof action!=="string"||!Object.hasOwn(AUTOMATION_ACTIONS,action)||mode!=="simulation"||typeof threshold!=="string"||!/^\d{1,5}$/.test(threshold))return null;
 const raw=code.replace(/^ +| +$/g,""),n=Number(threshold);
 if(!/^[A-Za-z0-9][A-Za-z0-9-]{0,31}$/.test(raw)||n<1||n>(event==="coverage_gap"?1000:43200))return null;
 return {code:raw.toUpperCase(),event,threshold:n,action,mode};
}

export function validSimulationReceipt(x){
 if(!x||typeof x!=="object"||typeof x.run_id!=="string"||!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(x.run_id)||typeof x.evaluated_at!=="string"||!Number.isFinite(Date.parse(x.evaluated_at))||x.mode!=="simulation"||x.effect!=="none")return false;
 const n=x.examined_count,m=x.matched_count;
 return Number.isSafeInteger(n)&&Number.isSafeInteger(m)&&n>=0&&m>=0&&m<=n&&x.status===(n===0?"no_data":m===0?"not_matched":"matched");
}

export const REVIEW_DECISIONS=Object.freeze({acknowledged:"Revisión confirmada",dismissed:"Descartado"});
export const validReviewDecision=x=>typeof x==="string"&&Object.hasOwn(REVIEW_DECISIONS,x);
export function validSimulationResult(x){
 if(!validSimulationReceipt(x))return false;
 if(x.review_id===null)return x.decision===null&&x.reviewed_at===null;
 return typeof x.review_id==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(x.review_id)
 &&validReviewDecision(x.decision)&&typeof x.reviewed_at==="string"&&Number.isFinite(Date.parse(x.reviewed_at))&&Date.parse(x.reviewed_at)>=Date.parse(x.evaluated_at);
}

export function validHistoryRange(from,through){
 if(typeof from!=="string"||typeof through!=="string")return false;
 const date=x=>/^20\d{2}-\d{2}-\d{2}$/.test(x)&&Number.isFinite(Date.parse(x+"T00:00:00Z"))&&new Date(x+"T00:00:00Z").toISOString().slice(0,10)===x;
 return date(from)&&date(through)&&through>=from&&(Date.parse(through)-Date.parse(from))/86400000<=30;
}
export const validHistoryEvent=x=>x===""||(typeof x==="string"&&Object.hasOwn(AUTOMATION_EVENTS,x));
const uuid=x=>typeof x==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(x);
const exactKeys=(x,keys)=>x!==null&&typeof x==="object"&&!Array.isArray(x)&&Object.keys(x).length===keys.length&&keys.every(k=>Object.hasOwn(x,k));
export function validAutomationHistory(x){
 if(!exactKeys(x,["summary","rows"]))return false;
 const s=x.summary,keys=["total","matched","not_matched","no_data","pending","acknowledged","dismissed"];
 if(!exactKeys(s,keys)||!keys.every(k=>Number.isSafeInteger(s[k])&&s[k]>=0)||s.total!==s.matched+s.not_matched+s.no_data||s.total!==s.pending+s.acknowledged+s.dismissed)return false;
 if(!Array.isArray(x.rows)||x.rows.length>51||x.rows.length>s.total||new Set(x.rows.map(r=>r?.run_id)).size!==x.rows.length)return false;
 return x.rows.every(r=>exactKeys(r,["run_id","rule_id","rule_code","event_kind","evaluated_at","examined_count","matched_count","status","mode","effect","decision","reviewed_at"])&&validSimulationReceipt(r)
 &&uuid(r.rule_id)&&validRuleCode(r.rule_code)&&typeof r.event_kind==="string"&&Object.hasOwn(AUTOMATION_EVENTS,r.event_kind)
 &&(r.decision===null?r.reviewed_at===null:validReviewDecision(r.decision)&&typeof r.reviewed_at==="string"&&Number.isFinite(Date.parse(r.reviewed_at))&&Date.parse(r.reviewed_at)>=Date.parse(r.evaluated_at)));
}
