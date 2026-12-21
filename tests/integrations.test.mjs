import {test} from "node:test";
import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import {ROLES} from "../src/access.mjs";
import {canReadIntegrationDrafts,canManageIntegrationDrafts,normalizeIntegrationDraft,validIntegrationDraft,validIntegrationCode,validPlantRef,validAssetRef,normalizeLocalAssetCode,buildMaintenanceReference,validMaintenanceReference,validIntegrationMappings,buildReconciliationBatch,validReconciliationReceipt,validReconciliationHistory,validReconciliationStatus} from "../src/integrations.mjs";
test("Integraciones: propietario administra y administrador consulta",()=>{
 for(const x of [...ROLES,"support",null]){
  assert.equal(canManageIntegrationDrafts(x),x==="owner");
  assert.equal(canReadIntegrationDrafts(x),["owner","admin"].includes(x));
 }
});
test("Borrador QSS local y acotado",()=>{
 assert.deepEqual(normalizeIntegrationDraft(" qss-01 ","qss","maintenance_reference","sandbox"),{code:"QSS-01",provider:"qss",purpose:"maintenance_reference",mode:"sandbox"});
 for(const v of [["https://example.test","qss","maintenance_reference","sandbox"],["A","arbitrary","maintenance_reference","sandbox"],["A","qss","write_order","sandbox"],["A","qss","maintenance_reference","live"],["A","__proto__","maintenance_reference","sandbox"]])assert.equal(normalizeIntegrationDraft(...v),null);
 assert.equal(validIntegrationCode("QSS-01"),true);assert.equal(validIntegrationCode("qss-01"),false);
 const row={draft_id:"00000000-0000-4000-8000-000000000001",integration_code:"QSS-01",provider:"qss",purpose:"maintenance_reference",mode:"sandbox",connection_state:"not_connected",created_at:"2026-12-21T00:00:00Z",archived_at:null};
 assert.equal(validIntegrationDraft(row),true);
 for(const p of [{connection_state:"connected"},{mode:"live"},{credential:"secret"},{endpoint:"https://example.test"},{created_by:"actor"},{archived_at:"2026-12-20T00:00:00Z"}])assert.equal(validIntegrationDraft({...row,...p}),false);
});

test("Contrato v1 sintético de proyección mínima",()=>{
 const v=buildMaintenanceReference("SIM-PLANT-A","SIM-ASSET-A");
 assert.deepEqual(v,{schema_version:1,mode:"sandbox",operation:"maintenance_reference",plant_ref:"SIM-PLANT-A",asset_ref:"SIM-ASSET-A"});
 assert.equal(validMaintenanceReference(v),true);
 for(const p of [{schema_version:2},{mode:"live"},{operation:"create_order"},{plant_ref:"REAL-PLANT"},{asset_ref:"https://example.test"},{token:"secret"},{actor:"private"}])assert.equal(validMaintenanceReference({...v,...p}),false);
 assert.equal(buildMaintenanceReference("PLANT","SIM-ASSET-A"),null);
 assert.equal(validPlantRef("SIM-PLANT-A"),true);assert.equal(validAssetRef("SIM-ASSET-A"),true);
 assert.equal(validPlantRef("SIM-PLANT-"),false);assert.equal(validAssetRef("SIM-ASSET-a"),false);
 assert.equal(normalizeLocalAssetCode(" radio-1 "),"RADIO-1");assert.equal(normalizeLocalAssetCode("http://example.test"),null);
 const m={draft_id:"00000000-0000-4000-8000-000000000001",draft_code:"QSS",archived:false,connection_state:"not_connected",equipment_enabled:true,site_mapping:{mapping_id:"00000000-0000-4000-8000-000000000002",plant_ref:"SIM-PLANT-A",contract_version:1,created_at:"2026-12-21T00:00:00Z"},assets:[{mapping_id:"00000000-0000-4000-8000-000000000003",asset_code:"RADIO-1",asset_ref:"SIM-ASSET-A",contract_version:1,created_at:"2026-12-21T00:00:00Z",retired:false}]};
 assert.equal(validIntegrationMappings(m),true);
 assert.equal(validIntegrationMappings({...m,equipment_enabled:false}),false);
 assert.equal(validIntegrationMappings({...m,site_mapping:null}),false);
 assert.equal(validIntegrationMappings({...m,assets:[{...m.assets[0],actor_user_id:"private"}]}),false);
});

test("JSON Schema coincide con el contrato local",()=>{
 const schema=JSON.parse(readFileSync(new URL("../docs/F16/maintenance-reference-v1.schema.json",import.meta.url),"utf8"));
 const v=buildMaintenanceReference("SIM-PLANT-A","SIM-ASSET-A");
 assert.equal(schema.additionalProperties,false);
 assert.deepEqual(schema.required,Object.keys(v));
 for(const [key,rule] of Object.entries(schema.properties)){
  if("const" in rule)assert.equal(v[key],rule.const);
  if(rule.pattern)assert.match(v[key],new RegExp(rule.pattern));
 }
 assert.equal(validAssetRef("SIM-ASSET-A\n"),false);
 assert.equal(normalizeLocalAssetCode("ß"),null);
});

test("Lote de prueba acotado y recibo agregado coherente",()=>{
 assert.deepEqual(buildReconciliationBatch("SIM-PLANT-A"," SIM-ASSET-A \nSIM-ASSET-B"),[buildMaintenanceReference("SIM-PLANT-A","SIM-ASSET-A"),buildMaintenanceReference("SIM-PLANT-A","SIM-ASSET-B")]);
 assert.deepEqual(buildReconciliationBatch("SIM-PLANT-A",""),[]);
 for(const v of ["SIM-ASSET-A\nSIM-ASSET-A","REAL-ASSET","SIM-ASSET-A\nhttps://example.test",Array.from({length:101},(_,i)=>"SIM-ASSET-"+i).join("\n"),"X".repeat(4001)])assert.equal(buildReconciliationBatch("SIM-PLANT-A",v),null);
 const r={run_id:"00000000-0000-4000-8000-000000000001",evaluated_at:"2026-12-21T00:00:00Z",contract_version:1,local_count:2,input_count:2,matched_count:1,retired_count:1,missing_count:1,unknown_count:1,status:"differences",mode:"sandbox",effect:"none"};
 assert.equal(validReconciliationReceipt(r),true);
 assert.equal(validReconciliationReceipt({...r,matched_count:2,missing_count:0,unknown_count:0,status:"matched"}),true);
 assert.equal(validReconciliationReceipt({...r,local_count:0,input_count:0,matched_count:0,missing_count:0,unknown_count:0,status:"no_data"}),true);
 for(const p of [{input_digest:"secret"},{actor_user_id:"private"},{missing_count:0},{matched_count:3},{status:"matched"},{effect:"sent"},{contract_version:2}])assert.equal(validReconciliationReceipt({...r,...p}),false);
});

test("Historial de reconciliación: proyección y límites",()=>{
 const r={run_id:"00000000-0000-4000-8000-000000000001",evaluated_at:"2026-12-21T00:00:00Z",contract_version:1,local_count:1,input_count:1,matched_count:1,retired_count:0,missing_count:0,unknown_count:0,status:"matched",mode:"sandbox",effect:"none"};
 assert.equal(validReconciliationHistory([]),true);assert.equal(validReconciliationHistory([r]),true);
 for(const x of [null,{},[r,r],[{...r,input_digest:"private"}],[{...r,actor_user_id:"private"}],[{...r,items:[]}],Array.from({length:52},(_,i)=>({...r,run_id:`00000000-0000-4000-8000-${String(i).padStart(12,"0")}`}))])assert.equal(validReconciliationHistory(x),false);
 for(const x of ["matched","differences","no_data"])assert.equal(validReconciliationStatus(x),true);
 for(const x of ["__proto__","connected",null,[]])assert.equal(validReconciliationStatus(x),false);
});
