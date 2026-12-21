import {test} from "node:test";
import assert from "node:assert/strict";
import {canManageRules,canReadRules,normalizeRule,validRuleCode,validSimulationReceipt,validSimulationResult,validReviewDecision} from "../src/automation.mjs";
import {ROLES} from "../src/access.mjs";
test("Automatización: gestores y supervisor de consulta",()=>{
 for(const r of [...ROLES,"support",null]){
  assert.equal(canManageRules(r),["owner","admin"].includes(r));
  assert.equal(canReadRules(r),["owner","admin","supervisor"].includes(r));
 }
});
test("Borradores de simulación con umbrales acotados y enums",()=>{
 assert.deepEqual(normalizeRule(" cov-1 ","coverage_gap","3","review_preview","simulation"),{code:"COV-1",event:"coverage_gap",threshold:3,action:"review_preview",mode:"simulation"});
 assert.equal(normalizeRule("A","maintenance_open_minutes","43200","notice_preview","simulation").threshold,43200);
 for(const n of ["0","-1","1001","1.5","1e2"," ","\n1","100000",null])assert.equal(normalizeRule("A","coverage_gap",n,"review_preview","simulation"),null);
 assert.equal(normalizeRule("A","form_pending_minutes","43201","review_preview","simulation"),null);
 for(const mode of ["live","active","",null])assert.equal(normalizeRule("A","coverage_gap","1","review_preview",mode),null);
 for(const action of ["webhook","execute_sql","__proto__"])assert.equal(normalizeRule("A","coverage_gap","1",action,"simulation"),null);
 for(const event of ["panic","__proto__","arbitrary"])assert.equal(normalizeRule("A",event,"1","review_preview","simulation"),null);
 assert.equal(validRuleCode("COV-1"),true);assert.equal(validRuleCode("cov-1"),false);
});

test("Recibo agregado y sin efectos",()=>{
 const v={run_id:"00000000-0000-4000-8000-000000000001",evaluated_at:"2026-12-20T00:00:00Z",examined_count:2,matched_count:1,status:"matched",mode:"simulation",effect:"none"};
 assert.equal(validSimulationReceipt(v),true);
 assert.equal(validSimulationReceipt({...v,matched_count:0,status:"not_matched"}),true);
 assert.equal(validSimulationReceipt({...v,examined_count:0,matched_count:0,status:"no_data"}),true);
 for(const p of [{effect:"sent"},{mode:"live"},{matched_count:3},{matched_count:-1},{status:"no_data"},{examined_count:1.5},{run_id:"bad"},{evaluated_at:"bad"}])assert.equal(validSimulationReceipt({...v,...p}),false);
});

test("Revisión explícita: decisión cerrada y recibo consistente",()=>{
 const v={run_id:"00000000-0000-4000-8000-000000000001",evaluated_at:"2026-12-20T00:00:00Z",examined_count:2,matched_count:1,status:"matched",mode:"simulation",effect:"none"};
 const pending={...v,review_id:null,decision:null,reviewed_at:null};
 const reviewed={...v,review_id:"00000000-0000-4000-8000-000000000002",decision:"acknowledged",reviewed_at:"2026-12-20T00:01:00Z"};
 assert.equal(validSimulationResult(pending),true);
 assert.equal(validSimulationResult(reviewed),true);
 assert.equal(validSimulationResult({...reviewed,decision:"dismissed"}),true);
 for(const x of ["execute","approve_live","__proto__",null,""])assert.equal(validReviewDecision(x),false);
 for(const p of [{review_id:null},{decision:null},{reviewed_at:null},{reviewed_at:"2026-12-19T00:00:00Z"},{effect:"sent"},{decision:"execute"}])assert.equal(validSimulationResult({...reviewed,...p}),false);
 assert.equal(validSimulationResult({...pending,decision:"dismissed"}),false);
});
