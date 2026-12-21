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
