import test from "node:test";
import assert from "node:assert/strict";
import {canViewMonitoring,monitoringPage} from "../src/monitoring.mjs";
test("monitoring role allowlist",()=>{
 for(const role of ["owner","admin","supervisor","monitor"])assert.equal(canViewMonitoring(role),true);
 for(const role of ["guard","auditor","operations","hr","support",null])assert.equal(canViewMonitoring(role),false);
});
test("bounded monitoring pagination",()=>{
 for(const value of [undefined,"0","-1","2002","2.1","1e2",["2"]])assert.equal(monitoringPage(value),1);
 assert.equal(monitoringPage("2"),2);assert.equal(monitoringPage("2001"),2001);
});
