import test from "node:test";
import assert from "node:assert/strict";
import {statisticsDays,statisticsTotals,percent} from "../src/monitoring-statistics.mjs";
test("allowlisted periods and zero denominator",()=>{
 assert.equal(statisticsDays("30"),30);for(const x of ["7","90",null,30,["30"]])assert.equal(statisticsDays(x),7);
 assert.equal(percent(0,0),null);assert.equal(percent(2,1),null);assert.equal(percent(2,3),66.7);assert.equal(percent(0,2),0);
});
test("statistics rollup and invalid values",()=>{
 const r={day:"2026-12-20",scheduled:3,confirmed:2,late_confirmed:1,absent:1,patrol_completed:1,patrol_incomplete:2,patrol_in_progress:1,incidents_reported:2};
 assert.equal(statisticsTotals([r,r]).scheduled,6);assert.equal(statisticsTotals([]).confirmed,0);
 assert.throws(()=>statisticsTotals([{...r,absent:-1}]));assert.throws(()=>statisticsTotals([{...r,scheduled:"3"}]));
});
