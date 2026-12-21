import test from "node:test";
import assert from "node:assert/strict";
import {validVisitorReportRange,visitorReportState,defaultVisitorReportRange} from "../src/visitor-reports.mjs";
test("UTC half-open range, bounded to 31 days",()=>{
 assert.equal(validVisitorReportRange("2024-02-29","2024-03-31"),true);
 for(const [a,b] of [["2023-02-29","2023-03-01"],["2025-01-01","2025-02-02"],["2025-01-01","2025-01-01"],["2025-01-01T00:00","2025-01-02"],["1999-12-31","2000-01-01"]])assert.equal(validVisitorReportRange(a,b),false);
 assert.deepEqual(defaultVisitorReportRange(Date.parse("2025-01-02T23:59:00Z")),{from:"2024-12-27",until:"2025-01-03"});
 assert.equal(visitorReportState("departed"),"departed");assert.equal(visitorReportState("__proto__"),null);
});
