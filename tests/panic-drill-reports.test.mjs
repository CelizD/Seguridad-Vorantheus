import assert from "node:assert/strict";
import {test} from "node:test";
import {validDrillReportRange,defaultDrillReportRange,validDrillMetricsExport} from "../src/panic-drill-reports.mjs";
const org="00000000-0000-4000-8000-000000000001",site="00000000-0000-4000-8000-000000000002",from="2026-12-01",until="2026-12-21";
const receipt=()=>({format:"vorantheus-panic-drill-metrics-v1",mode:"simulation",dispatch:"not_supported",organization_id:org,site_id:site,from,until,as_of:"2026-12-21T10:00:00Z",summary:{total:3,pending:1,open_acknowledged:1,closed:1,recognized:2,escalated:1,pending_review:0,reviewed:1,completed:0,needs_review:1,requires_followup:1,avg_ack_seconds:null,avg_close_seconds:null,avg_review_seconds:null}});
const valid=r=>validDrillMetricsExport(r,org,site,from,until);
test("UTC range validates 31 days and dates",()=>{
 assert.equal(validDrillReportRange("2026-12-01","2027-01-01"),true);
 for(const pair of [["2026-12-01","2027-01-02"],["2026-02-30","2026-03-01"],["2026-12-01","2026-12-01"],["infinity","2026-12-21"]])assert.equal(validDrillReportRange(...pair),false);
 assert.deepEqual(defaultDrillReportRange(Date.UTC(2026,11,21,12)),{from:"2026-12-15",until:"2026-12-22"});
});
test("aggregate-only receipt rejects fields, fake totals and small-sample averages",()=>{
 assert.equal(valid(receipt()),true);
 for(const [k,v] of [["rows",[]],["actor_user_id",org],["mode","live"],["site_id",org],["dispatch","sent"]])assert.equal(valid({...receipt(),[k]:v}),false);
 for(const [k,v] of [["total",4],["recognized",-1],["avg_ack_seconds",1],["actor_user_id",org],["pending","1"]]){const r=receipt();r.summary[k]=v;assert.equal(valid(r),false);}
 const r=receipt();Object.assign(r.summary,{total:5,pending:0,open_acknowledged:0,closed:5,recognized:5,escalated:5,pending_review:0,reviewed:5,completed:5,needs_review:0,requires_followup:0,avg_ack_seconds:10,avg_close_seconds:20,avg_review_seconds:5});
 assert.equal(valid(r),true);r.summary.avg_ack_seconds=null;assert.equal(valid(r),false);
});
