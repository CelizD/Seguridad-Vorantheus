import {test} from "node:test";
import assert from "node:assert/strict";
import {canManageRules,canReadRules,normalizeRule,validRuleCode} from "../src/automation.mjs";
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
