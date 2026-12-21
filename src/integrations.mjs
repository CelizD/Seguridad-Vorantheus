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

export const validPlantRef=x=>typeof x==="string"&&!/[\r\n]/.test(x)&&/^SIM-PLANT-[A-Z0-9][A-Z0-9-]{0,21}$/.test(x);
export const validAssetRef=x=>typeof x==="string"&&!/[\r\n]/.test(x)&&/^SIM-ASSET-[A-Z0-9][A-Z0-9-]{0,21}$/.test(x);
export function normalizeLocalAssetCode(x){
 if(typeof x!=="string"||x.length>64)return null;
 const code=x.replace(/^ +| +$/g,"");
 return /^[A-Za-z0-9-]{1,32}$/.test(code)&&!/[\r\n]/.test(code)?code.toUpperCase():null;
}
const exact=(x,keys)=>x!==null&&typeof x==="object"&&!Array.isArray(x)&&Object.keys(x).length===keys.length&&keys.every(k=>Object.hasOwn(x,k));
const uuid=x=>typeof x==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(x);
const date=x=>typeof x==="string"&&Number.isFinite(Date.parse(x));
export function buildMaintenanceReference(plantRef,assetRef){
 if(!validPlantRef(plantRef)||!validAssetRef(assetRef))return null;
 return {schema_version:1,mode:"sandbox",operation:"maintenance_reference",plant_ref:plantRef,asset_ref:assetRef};
}
export function validMaintenanceReference(x){
 return exact(x,["schema_version","mode","operation","plant_ref","asset_ref"])&&x.schema_version===1&&x.mode==="sandbox"&&x.operation==="maintenance_reference"&&validPlantRef(x.plant_ref)&&validAssetRef(x.asset_ref);
}
export function validIntegrationMappings(x){
 if(!exact(x,["draft_id","draft_code","archived","connection_state","equipment_enabled","site_mapping","assets"])||!uuid(x.draft_id)||!validIntegrationCode(x.draft_code)||typeof x.archived!=="boolean"||x.connection_state!=="not_connected"||typeof x.equipment_enabled!=="boolean"||!Array.isArray(x.assets)||x.assets.length>51)return false;
 const p=x.site_mapping;
 if(p!==null&&(!exact(p,["mapping_id","plant_ref","contract_version","created_at"])||!uuid(p.mapping_id)||!validPlantRef(p.plant_ref)||p.contract_version!==1||!date(p.created_at)))return false;
 if((p===null||!x.equipment_enabled)&&x.assets.length)return false;
 return x.assets.every(a=>exact(a,["mapping_id","asset_code","asset_ref","contract_version","created_at","retired"])&&uuid(a.mapping_id)&&typeof a.asset_code==="string"&&/^[A-Z0-9-]{1,32}$/.test(a.asset_code)&&validAssetRef(a.asset_ref)&&a.contract_version===1&&date(a.created_at)&&typeof a.retired==="boolean");
}
