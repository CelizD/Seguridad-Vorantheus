import {test} from "node:test";
import assert from "node:assert/strict";
import {ROLES} from "../src/access.mjs";
import {canReadIndicators,INDICATOR_DEFINITIONS,validIndicatorCatalog,indicatorDays,validIndicatorSnapshot,validIndicatorDashboard,validIndicatorReport,validIndicatorReportDays} from "../src/indicators.mjs";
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

const dashboard=()=>{
 const s=snapshot();
 return {snapshot:s,patrol_daily:Array.from({length:7},(_,i)=>({day:"2026-12-"+(15+i),numerator:i===0?2:0,denominator:i===0?2:i===6?1:0,status:i===0||i===6?"ok":"no_data",value:i===0?100:i===6?0:null}))};
};
test("Serie diaria completa y consistente con el total ponderado",()=>{
 const d=dashboard();assert.equal(validIndicatorDashboard(d),true);
 const update=(i,patch)=>({...d,patrol_daily:d.patrol_daily.map((r,j)=>j===i?{...r,...patch}:r)});
 for(const p of [{day:"2026-12-16"},{value:99},{numerator:1,value:50},{denominator:1},{user_id:"private"},{status:"no_data",value:null}])assert.equal(validIndicatorDashboard(update(0,p)),false);
 assert.equal(validIndicatorDashboard(update(2,{value:0})),false);
 assert.equal(validIndicatorDashboard(update(6,{status:"no_data",value:null})),false);
 assert.equal(validIndicatorDashboard({...d,patrol_daily:d.patrol_daily.slice(1)}),false);
 assert.equal(validIndicatorDashboard({...d,patrol_daily:[...d.patrol_daily].reverse()}),false);
 assert.equal(validIndicatorDashboard({...d,site_id:"private"}),false);
 assert.equal(validIndicatorDashboard({...d,snapshot:{...d.snapshot,rows:d.snapshot.rows.map(r=>r.metric_key==="patrol_completion_pct"?{...r,numerator:1,denominator:2,value:50}:r)}}),false);
 const disabled={...d,snapshot:{...d.snapshot,rows:d.snapshot.rows.map(r=>r.source_module==="monitoring"?{...r,source_enabled:false,status:"source_disabled",value:null,numerator:null,denominator:null}:r)}};
 assert.equal(validIndicatorDashboard(disabled),false);
 assert.equal(validIndicatorDashboard({...disabled,patrol_daily:[]}),true);
 const empty={...d,snapshot:{...d.snapshot,rows:d.snapshot.rows.map(r=>r.metric_key==="patrol_completion_pct"?{...r,status:"no_data",value:null,numerator:0,denominator:0}:r)},patrol_daily:d.patrol_daily.map(r=>({...r,status:"no_data",value:null,numerator:0,denominator:0}))};
 assert.equal(validIndicatorDashboard(empty),true);
 const s={...d.snapshot,days:30,from_day:"2026-11-22"};
 const thirty=Array.from({length:30},(_,i)=>{const t=new Date("2026-11-22T00:00:00Z");t.setUTCDate(t.getUTCDate()+i);return {day:t.toISOString().slice(0,10),numerator:i===0?2:0,denominator:i===0?2:i===29?1:0,status:i===0||i===29?"ok":"no_data",value:i===0?100:i===29?0:null};});
 assert.equal(validIndicatorDashboard({snapshot:s,patrol_daily:thirty}),true);
});

test("Reportes minimizados, umbral y proyección exacta",()=>{
 const org="00000000-0000-4000-8000-000000000001",site="00000000-0000-4000-8000-000000000002";
 const s=snapshot(),withheld={status:"suppressed",value:null,numerator:null,denominator:null};
 const r={format:"vorantheus-indicator-report-v1",privacy_threshold:5,organization_id:org,site_id:site,as_of:s.as_of,from_day:s.from_day,to_day:s.to_day,days:7,rows:s.rows.map(v=>v.metric_key==="maintenance_open_count"?v:{...v,...withheld})};
 assert.equal(validIndicatorReport(r,org,site,7),true);
 const check=(key,p)=>validIndicatorReport({...r,rows:r.rows.map(x=>x.metric_key===key?{...x,...p}:x)},org,site,7);
 const ok=(n,d,v)=>({status:"ok",value:v,numerator:n,denominator:d});
 assert.equal(check("patrol_completion_pct",ok(5,10,50)),true);
 assert.equal(check("patrol_completion_pct",ok(0,5,0)),true);
 assert.equal(check("patrol_completion_pct",ok(5,5,100)),true);
 assert.equal(check("patrol_completion_pct",ok(4,10,40)),false);
 assert.equal(check("patrol_completion_pct",ok(5,9,55.56)),false);
 assert.equal(check("coverage_gap_posts",ok(0,4,0)),false);
 assert.equal(check("coverage_gap_posts",ok(5,10,5)),true);
 assert.equal(check("maintenance_open_count",ok(4,null,4)),false);
 assert.equal(check("maintenance_open_count",ok(5,null,5)),true);
 assert.equal(check("patrol_completion_pct",{status:"no_data",value:null,numerator:null,denominator:null}),true);
 for(const leak of [{value:0},{numerator:0},{denominator:0},{user_id:"private"}])assert.equal(check("patrol_completion_pct",leak),false);
 assert.equal(check("maintenance_open_count",{source_enabled:false,status:"source_disabled",value:null,numerator:null,denominator:null}),true);
 assert.equal(validIndicatorReport({...r,patrol_daily:[]},org,site,7),false);
 assert.equal(validIndicatorReport({...r,privacy_threshold:1},org,site,7),false);
 assert.equal(validIndicatorReport(r,org,"other",7),false);
 assert.equal(validIndicatorReport(r,org,site,30),false);
 for(const v of ["7","30"])assert.equal(validIndicatorReportDays(v),true);
 for(const v of [7,30,"07","31",null,["7"]])assert.equal(validIndicatorReportDays(v),false);
});
