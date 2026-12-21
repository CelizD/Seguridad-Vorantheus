export const canManageIntegrationDrafts=role=>role==="owner";
export const canReadIntegrationDrafts=role=>canManageIntegrationDrafts(role)||role==="admin";
export const validIntegrationCode=x=>typeof x==="string"&&/^[A-Z0-9][A-Z0-9-]{0,31}$/.test(x);
export function normalizeIntegrationDraft(code,provider,purpose,mode){
 if(typeof code!=="string"||code.length>64||provider!=="qss"||purpose!=="maintenance_reference"||mode!=="sandbox")return null;
 const raw=code.replace(/^ +| +$/g,"");
 if(!/^[A-Za-z0-9][A-Za-z0-9-]{0,31}$/.test(raw))return null;
 return {code:raw.toUpperCase(),provider,purpose,mode};
}
export function validIntegrationDraft(x){
 const keys=["draft_id","integration_code","provider","purpose","mode","connection_state","created_at","archived_at"];
 if(!x||typeof x!=="object"||Object.keys(x).length!==keys.length||!keys.every(k=>Object.hasOwn(x,k)))return false;
 const validDate=v=>typeof v==="string"&&Number.isFinite(Date.parse(v));
 return typeof x.draft_id==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(x.draft_id)&&validIntegrationCode(x.integration_code)
 &&x.provider==="qss"&&x.purpose==="maintenance_reference"&&x.mode==="sandbox"&&x.connection_state==="not_connected"&&validDate(x.created_at)
 &&(x.archived_at===null||validDate(x.archived_at)&&Date.parse(x.archived_at)>=Date.parse(x.created_at));
}
