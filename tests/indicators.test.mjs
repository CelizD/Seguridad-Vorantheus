import {test} from "node:test";
import assert from "node:assert/strict";
import {ROLES} from "../src/access.mjs";
import {canReadIndicators,INDICATOR_DEFINITIONS,validIndicatorCatalog,indicatorDays,validIndicatorSnapshot} from "../src/indicators.mjs";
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

const snapshot=()=>({as_of:"2026-12-21T04:05:00+00:00",from_day:"2026-12-15",to_day:"2026-12-21",days:7,rows:rows().map(r=>({...r,status:"ok",value:r.metric_key==="patrol_completion_pct"?66.67:r.metric_key==="coverage_gap_posts"?1:0,numerator:r.metric_key==="patrol_completion_pct"?2:r.metric_key==="coverage_gap_posts"?1:0,denominator:r.metric_key==="patrol_completion_pct"?3:r.metric_key==="coverage_gap_posts"?2:null}))});
test("Ventanas UTC y resultados agregados coherentes",()=>{
 for(const v of [undefined,"7",7,"bad",31,null,["30"]])assert.equal(indicatorDays(v),7);
 assert.equal(indicatorDays("30"),30);
 const s=snapshot();assert.equal(validIndicatorSnapshot(s),true);
 assert.equal(validIndicatorSnapshot({...s,days:30,from_day:"2026-11-22"}),true);
 assert.equal(validIndicatorSnapshot({...s,from_day:"2026-12-14"}),false);
 assert.equal(validIndicatorSnapshot({...s,to_day:"2026-12-20"}),false);
 assert.equal(validIndicatorSnapshot({...s,as_of:"invalid"}),false);
 assert.equal(validIndicatorSnapshot({...s,organization_id:"private"}),false);
 const update=(key,patch)=>({...s,rows:s.rows.map(r=>r.metric_key===key?{...r,...patch}:r)});
 assert.equal(validIndicatorSnapshot(update("patrol_completion_pct",{value:0,numerator:0,denominator:2})),true);
 assert.equal(validIndicatorSnapshot(update("patrol_completion_pct",{status:"no_data",value:null,numerator:0,denominator:0})),true);
 assert.equal(validIndicatorSnapshot(update("coverage_gap_posts",{status:"no_data",value:null,numerator:0,denominator:0})),true);
 assert.equal(validIndicatorSnapshot(update("coverage_gap_posts",{value:0,numerator:0,denominator:2})),true);
 assert.equal(validIndicatorSnapshot(update("maintenance_open_count",{source_enabled:false,status:"source_disabled",value:null,numerator:null,denominator:null})),true);
 for(const p of [{value:66.66},{numerator:4},{denominator:0},{status:"no_data"},{value:null},{person_id:"private"},{value:Infinity},{numerator:1.1}])assert.equal(validIndicatorSnapshot(update("patrol_completion_pct",p)),false);
 assert.equal(validIndicatorSnapshot(update("maintenance_open_count",{status:"no_data",value:null,numerator:0})),false);
 assert.equal(validIndicatorSnapshot(update("maintenance_open_count",{source_enabled:false,status:"source_disabled",value:0,numerator:null})),false);
 assert.equal(validIndicatorSnapshot(update("coverage_gap_posts",{value:-1,numerator:-1})),false);
});
