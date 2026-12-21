import {test} from "node:test";
import assert from "node:assert/strict";
import {ROLES} from "../src/access.mjs";
import {canReadIndicators,INDICATOR_DEFINITIONS,validIndicatorCatalog} from "../src/indicators.mjs";
const rows=()=>Object.entries(INDICATOR_DEFINITIONS).map(([metric_key,d])=>({metric_key,definition_version:1,source_module:d.source_module,unit:d.unit,temporal_kind:d.temporal_kind,source_enabled:true}));
test("Indicadores: lectura limitada a propietario/admin",()=>{
 for(const r of [...ROLES,"staff","client",null])assert.equal(canReadIndicators(r),r==="owner"||r==="admin");
});
test("Catálogo v1: contrato exacto sin cifras ni identificadores privados",()=>{
 const r=rows();assert.equal(validIndicatorCatalog(r),true);
 assert.equal(validIndicatorCatalog(r.map(x=>({...x,source_enabled:false}))),true);
 for(const patch of [{value:0},{person_id:"private"},{definition_version:2},{unit:"arbitrary"},{source_module:"forms"},{metric_key:"__proto__"},{metric_key:["coverage_gap_posts"]},{source_enabled:"true"},{temporal_kind:"unknown"}])assert.equal(validIndicatorCatalog([{...r[0],...patch},...r.slice(1)]),false);
 assert.equal(validIndicatorCatalog([r[0],r[0],r[2]]),false);
 assert.equal(validIndicatorCatalog(r.slice(1)),false);
 assert.equal(validIndicatorCatalog([r[0],r[1],{...r[2],source_enabled:false}]),false);
});
