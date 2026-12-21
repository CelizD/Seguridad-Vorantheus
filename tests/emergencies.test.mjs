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
