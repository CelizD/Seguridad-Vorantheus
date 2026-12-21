import {test} from "node:test";
import assert from "node:assert/strict";
import {ROLES} from "../src/access.mjs";
import {canReadIntegrationDrafts,canManageIntegrationDrafts,normalizeIntegrationDraft,validIntegrationDraft,validIntegrationCode} from "../src/integrations.mjs";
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
