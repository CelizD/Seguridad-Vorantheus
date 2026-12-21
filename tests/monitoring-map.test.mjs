import test from "node:test";
import assert from "node:assert/strict";
import {plotSamples} from "../src/monitoring-map.mjs";
const sample=(lat,lon,state="recent")=>({latitude:lat,longitude:lon,sample_state:state});
test("plot ignores hidden, invalid and stale samples",()=>{
 assert.equal(plotSamples([sample(32,-117,"stale"),sample(null,null),sample(91,0),sample(0,181),sample(NaN,0)]),null);
});
test("plot groups matching locations and keeps labels and north upwards",()=>{
 const r=plotSamples([sample(32,-117),sample(32,-117),sample(33,-116),sample(0,0,"deferred_or_legacy")]);
 assert.equal(r.points.length,2);assert.deepEqual(r.points[0].indices,[1,2]);assert.deepEqual(r.points[1].indices,[3]);
 assert.ok(r.points[1].y<r.points[0].y);assert.ok(r.points[1].x>r.points[0].x);
 assert.ok(r.points.every(p=>p.x>=10&&p.x<=90&&p.y>=10&&p.y<=90));
 assert.deepEqual(plotSamples([sample(0,0)]).points.map(p=>[p.x,p.y]),[[50,50]]);
});
