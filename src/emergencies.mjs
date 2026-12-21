import {isUuid} from "./identity.mjs";
export const canReadEmergencyPoints=role=>["owner","admin","supervisor"].includes(role);
export const canManageEmergencyPoints=role=>role==="owner"||role==="admin";
export const emergencyPointStates=Object.freeze(["all","active","retired"]);
export function validEmergencyPoint(x){
 const keys=["point_id","post_id","post_name","created_at","retired_at"];
 if(!x||typeof x!=="object"||Array.isArray(x)||Object.keys(x).length!==keys.length||!keys.every(k=>Object.hasOwn(x,k)))return false;
 return isUuid(x.point_id)&&isUuid(x.post_id)&&typeof x.post_name==="string"&&x.post_name.length>0&&typeof x.created_at==="string"&&Number.isFinite(Date.parse(x.created_at))&&(x.retired_at===null||(typeof x.retired_at==="string"&&Number.isFinite(Date.parse(x.retired_at))&&Date.parse(x.retired_at)>=Date.parse(x.created_at)));
}


export const emergencyScenarioKinds=Object.freeze(["fire","medical","evacuation","service_disruption","other"]);
export const emergencyExerciseModes=Object.freeze(["tabletop","synthetic"]);
export const emergencyDocumentationKinds=Object.freeze(["none","checklist_declared"]);
export const emergencyScenarioLabels=Object.freeze({fire:"Incendio simulado",medical:"Evento médico simulado",evacuation:"Evacuación simulada",service_disruption:"Interrupción simulada",other:"Otro escenario simulado"});
export const emergencyModeLabels=Object.freeze({tabletop:"Ejercicio de escritorio",synthetic:"Escenario sintético"});
export const emergencyDocumentationLabels=Object.freeze({none:"Sin documentación declarada",checklist_declared:"Lista de comprobación ficticia declarada"});
export function validEmergencySimulationInput(scenario,mode,documentation){
 return emergencyScenarioKinds.includes(scenario)&&emergencyExerciseModes.includes(mode)&&emergencyDocumentationKinds.includes(documentation);
}
export function validEmergencySimulation(x){
 const keys=["event_id","scenario_kind","exercise_mode","documentation_kind","simulation_only","recorded_at"];
 return !!x&&typeof x==="object"&&!Array.isArray(x)&&Object.keys(x).length===keys.length&&keys.every(k=>Object.hasOwn(x,k))&&isUuid(x.event_id)&&validEmergencySimulationInput(x.scenario_kind,x.exercise_mode,x.documentation_kind)&&x.simulation_only===true&&typeof x.recorded_at==="string"&&Number.isFinite(Date.parse(x.recorded_at));
}

export const emergencyCoordinationStates=Object.freeze(["registered","reviewed","closed"]);
export const emergencyCoordinationLabels=Object.freeze({registered:"Registrado",reviewed:"Revisado (simulación)",closed:"Cerrado (simulación)"});
export function emergencyNextState(version){return version===0?"reviewed":version===1?"closed":null;}
export function validEmergencyCoordination(x){
 const keys=["event_id","scenario_kind","exercise_mode","documentation_kind","simulation_only","recorded_at","state","version","state_at"];
 if(!x||typeof x!=="object"||Array.isArray(x)||Object.keys(x).length!==keys.length||!keys.every(k=>Object.hasOwn(x,k)))return false;
 const {state,version,state_at,...event}=x;
 return validEmergencySimulation(event)&&Number.isInteger(version)&&version>=0&&version<=2&&state===emergencyCoordinationStates[version]&&typeof state_at==="string"&&Number.isFinite(Date.parse(state_at))&&Date.parse(state_at)>=Date.parse(event.recorded_at)&&(version!==0||state_at===event.recorded_at);
}

const emergencyDateOk=x=>typeof x==="string"&&Number.isFinite(Date.parse(x));
export function validEmergencyHistory(x){
 const keys=["event_id","event_kind","event_at","scenario_kind","simulation_only"];
 return !!x&&typeof x==="object"&&!Array.isArray(x)&&Object.keys(x).length===keys.length&&keys.every(k=>Object.hasOwn(x,k))&&isUuid(x.event_id)&&emergencyCoordinationStates.includes(x.event_kind)&&emergencyDateOk(x.event_at)&&emergencyScenarioKinds.includes(x.scenario_kind)&&x.simulation_only===true;
}
export const emergencyReportKeys=Object.freeze(["closed","registered","reviewed"]);
export const validEmergencyReportDays=x=>x==="7"||x==="30";
export function validEmergencyReport(x,org,site,days){
 const keys=["format","simulation_only","privacy_threshold","organization_id","site_id","days","from_day","to_day","as_of","rows"];
 if(!x||typeof x!=="object"||Array.isArray(x)||Object.keys(x).length!==keys.length||!keys.every(k=>Object.hasOwn(x,k))||!isUuid(org)||!isUuid(site)||x.organization_id!==org||x.site_id!==site||x.format!=="vorantheus-emergency-simulation-report-v1"||x.simulation_only!==true||x.privacy_threshold!==5||![7,30].includes(days)||x.days!==days||!emergencyDateOk(x.as_of)||!Array.isArray(x.rows)||x.rows.length!==emergencyReportKeys.length)return false;
 const date=new Date(x.as_of);
 if(x.to_day!==date.toISOString().slice(0,10))return false;
 date.setUTCDate(date.getUTCDate()-days+1);
 if(x.from_day!==date.toISOString().slice(0,10))return false;
 return x.rows.every((r,i)=>r&&typeof r==="object"&&!Array.isArray(r)&&Object.keys(r).length===3&&["key","status","count"].every(k=>Object.hasOwn(r,k))&&r.key===emergencyReportKeys[i]&&((r.status==="suppressed"&&r.count===null)||(r.status==="ok"&&Number.isSafeInteger(r.count)&&(r.count===0||r.count>=5))));
}
