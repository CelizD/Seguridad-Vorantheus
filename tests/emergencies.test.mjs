import assert from "node:assert/strict";
import {test} from "node:test";
import {ROLES} from "../src/access.mjs";
import {canReadEmergencyPoints,canManageEmergencyPoints,validEmergencyPoint} from "../src/emergencies.mjs";
test("Emergencias: roles de referencias de coordinación",()=>{
 for(const role of ROLES){assert.equal(canReadEmergencyPoints(role),["owner","admin","supervisor"].includes(role));assert.equal(canManageEmergencyPoints(role),["owner","admin"].includes(role));}
 assert.equal(canReadEmergencyPoints(null),false);
});
test("Emergencias: proyección exacta sin identificadores de actor ni datos de contacto",()=>{
 const row={point_id:"00000000-0000-4000-8000-000000000001",post_id:"00000000-0000-4000-8000-000000000002",post_name:"Coordinación",created_at:"2026-12-21T00:00:00Z",retired_at:null};
 assert.equal(validEmergencyPoint(row),true);
 assert.equal(validEmergencyPoint({...row,retired_at:"2026-12-21T00:01:00Z"}),true);
 for(const extra of [{retired_at:"2026-12-20T00:00:00Z"},{post_id:"bad"},{post_name:""},{created_by:"hidden"},{contact_phone:"hidden"},{request_id:"hidden"}])assert.equal(validEmergencyPoint({...row,...extra}),false);
});


import {validEmergencySimulationInput,validEmergencySimulation,emergencyScenarioKinds,emergencyExerciseModes,emergencyDocumentationKinds} from "../src/emergencies.mjs";
test("Emergencias: escenarios y documentación cerrados, sin texto libre",()=>{
 for(const scenario of emergencyScenarioKinds)for(const mode of emergencyExerciseModes)for(const doc of emergencyDocumentationKinds)assert.equal(validEmergencySimulationInput(scenario,mode,doc),true);
 for(const args of [["real","synthetic","none"],["fire","live","none"],["fire","synthetic","real_document"],[null,"synthetic","none"],["fire","synthetic",null],["fire","synthetic","CHECKLIST_DECLARED"]])assert.equal(validEmergencySimulationInput(...args),false);
});
test("Emergencias: proyección de eventos estrictamente simulados",()=>{
 const row={event_id:"00000000-0000-4000-8000-000000000001",scenario_kind:"fire",exercise_mode:"tabletop",documentation_kind:"checklist_declared",simulation_only:true,recorded_at:"2026-12-21T00:00:00Z"};
 assert.equal(validEmergencySimulation(row),true);
 for(const extra of [{simulation_only:false},{simulation_only:"true"},{scenario_kind:"real"},{recorded_at:"bad"},{event_id:"bad"},{contact_phone:"hidden"},{description:"hidden"},{actor_user_id:"hidden"},{document_ref:"hidden"}])assert.equal(validEmergencySimulation({...row,...extra}),false);
 const {simulation_only,...missing}=row;assert.equal(validEmergencySimulation(missing),false);
});

import {validEmergencyCoordination,emergencyNextState} from "../src/emergencies.mjs";
test("Emergencias: secuencia simulada sin saltos ni reapertura",()=>{
 assert.equal(emergencyNextState(0),"reviewed");assert.equal(emergencyNextState(1),"closed");
 for(const v of [2,-1,1.5,"0",null,undefined])assert.equal(emergencyNextState(v),null);
});
test("Emergencias: proyección de coordinación y versión coherentes",()=>{
 const row={event_id:"00000000-0000-4000-8000-000000000001",scenario_kind:"fire",exercise_mode:"tabletop",documentation_kind:"none",simulation_only:true,recorded_at:"2026-12-21T00:00:00Z",state:"registered",version:0,state_at:"2026-12-21T00:00:00Z"};
 assert.equal(validEmergencyCoordination(row),true);
 for(const v of [{...row,state:"reviewed",version:1},{...row,state:"closed",version:2,state_at:"2026-12-21T00:01:00Z"}])assert.equal(validEmergencyCoordination(v),true);
 for(const v of [{state:"closed"},{version:3},{version:"0"},{state_at:"2026-12-20T00:00:00Z"},{state_at:"2026-12-21T00:01:00Z"},{simulation_only:false},{actor_user_id:"hidden"},{request_id:"hidden"},{contact_phone:"hidden"}])assert.equal(validEmergencyCoordination({...row,...v}),false);
});

import {validEmergencyHistory,validEmergencyReport,validEmergencyReportDays,emergencyReportKeys} from "../src/emergencies.mjs";
test("Emergencias: historial proyectado exclusivamente simulado",()=>{
 const row={event_id:"00000000-0000-4000-8000-000000000001",event_kind:"registered",scenario_kind:"medical",event_at:"2026-12-21T00:00:00Z",simulation_only:true};
 for(const event_kind of ["registered","reviewed","closed"])assert.equal(validEmergencyHistory({...row,event_kind}),true);
 for(const extra of [{simulation_only:false},{event_kind:"real"},{scenario_kind:"bad"},{event_at:"bad"},{actor_user_id:"hidden"},{contact_phone:"hidden"},{coordination_point_id:"hidden"}])assert.equal(validEmergencyHistory({...row,...extra}),false);
});
test("Emergencias: reporte agregado exacto, ámbito, umbral y marcador",()=>{
 const org="00000000-0000-4000-8000-000000000001",site="00000000-0000-4000-8000-000000000002";
 const row={format:"vorantheus-emergency-simulation-report-v1",simulation_only:true,privacy_threshold:5,organization_id:org,site_id:site,days:7,from_day:"2026-12-15",to_day:"2026-12-21",as_of:"2026-12-21T00:00:00Z",rows:emergencyReportKeys.map(key=>({key,status:"ok",count:0}))};
 assert.equal(validEmergencyReportDays("7"),true);assert.equal(validEmergencyReportDays("30"),true);assert.equal(validEmergencyReportDays("07"),false);
 assert.equal(validEmergencyReport(row,org,site,7),true);assert.equal(validEmergencyReport(row,org,org,7),false);
 for(const v of [{simulation_only:false},{privacy_threshold:4},{from_day:"2026-12-14"},{event_id:"hidden"},{rows:[...row.rows].reverse()}])assert.equal(validEmergencyReport({...row,...v},org,site,7),false);
 const changed=v=>({...row,rows:[v,...row.rows.slice(1)]});
 assert.equal(validEmergencyReport(changed({...row.rows[0],count:5}),org,site,7),true);
 assert.equal(validEmergencyReport(changed({...row.rows[0],count:4}),org,site,7),false);
 assert.equal(validEmergencyReport(changed({...row.rows[0],status:"suppressed",count:null}),org,site,7),true);
 assert.equal(validEmergencyReport(changed({...row.rows[0],status:"suppressed",count:2}),org,site,7),false);
 assert.equal(validEmergencyReport(changed({...row.rows[0],contact:"hidden"}),org,site,7),false);
});
