import test from "node:test";
import assert from "node:assert/strict";
import {vehicleReportState,validVehicleReportRange,validVehicleReportType,validVehicleReportUsage} from "../src/vehicle-reports.mjs";
test("vehicle report filters are closed and bounded",()=>{
 assert.equal(vehicleReportState("present"),"present");assert.equal(vehicleReportState("expired"),null);
 assert.equal(validVehicleReportType("pickup"),true);assert.equal(validVehicleReportType(""),true);assert.equal(validVehicleReportType("__proto__"),false);
 assert.equal(validVehicleReportUsage("visitor"),true);assert.equal(validVehicleReportUsage("truck"),false);
 assert.equal(validVehicleReportRange("2026-12-01","2027-01-01"),true);assert.equal(validVehicleReportRange("2026-12-01","2027-01-02"),false);
});
