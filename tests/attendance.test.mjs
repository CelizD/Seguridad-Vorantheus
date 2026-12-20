import {test} from "node:test";
import assert from "node:assert/strict";
import {SHIFT_ZONES,canMarkAttendance,canSuperviseShifts,canManageShifts,validDate,validDateRange,validLocalMinute,validGpsSample,validSiteLocation,shiftRange,requiresReview,captureAttendanceLocation} from "../src/attendance.mjs";
test("roles: management, scoped supervisor and own attendance",()=>{
 for(const role of ["guard","monitor","supervisor"])assert.equal(canMarkAttendance(role),true);
 for(const role of ["owner","admin"])assert.equal(canManageShifts(role)&&canSuperviseShifts(role)&&!canMarkAttendance(role),true);
 assert.equal(canSuperviseShifts("supervisor"),true);assert.equal(canManageShifts("supervisor"),false);
 for(const role of ["guard","monitor","staff","hr","auditor","operations",null])assert.equal(canSuperviseShifts(role),false);
});
test("validate civil dates, overnight inputs and max range",()=>{
 assert.equal(validDate("2028-02-29"),true);
 for(const value of ["2027-02-29","2026-13-01","2026-1-01","0000-01-01","2026-12-20T00:00Z"])assert.equal(validDate(value),false);
 assert.equal(validLocalMinute("2026-12-20T22:00"),true);assert.equal(validLocalMinute("2026-12-21T06:00"),true);
 for(const v of ["2026-12-20T24:00","2026-12-20T07:60","2026-12-20T07:00Z","2026-12-20T07:00:00"])assert.equal(validLocalMinute(v),false);
 assert.equal(validDateRange("2026-01-01","2026-03-04"),true);assert.equal(validDateRange("2026-01-01","2026-03-05"),false);
 assert.equal(validDateRange("2026-12-21","2026-12-20"),false);
 for(const zone of SHIFT_ZONES)assert.doesNotThrow(()=>new Intl.DateTimeFormat("es-MX",{timeZone:zone}));
 assert.deepEqual(shiftRange(new Date("2026-12-21T03:00:00Z")),{from:"2026-12-13",to:"2027-01-03"});
});
test("GPS validates numbers and never converts missing input into (0,0)",()=>{
 const sample={latitude:0,longitude:0,accuracy:10};
 assert.equal(validGpsSample(sample),true);
 for(const bad of [null,{}, {...sample,latitude:"0"}, {...sample,longitude:181}, {...sample,accuracy:-1},{...sample,accuracy:Infinity},{...sample,latitude:NaN}])assert.equal(validGpsSample(bad),false);
 assert.equal(validSiteLocation(0,0,25),true);assert.equal(validSiteLocation(0,0,24),false);assert.equal(validSiteLocation(0,0,2001),false);
 for(const result of ["missing","outside","uncertain"])assert.equal(requiresReview(result),true);
 assert.equal(requiresReview("not_configured"),false);assert.equal(requiresReview("inside"),false);
});
test("location capture is one shot, uncached, handles denial and malformed values",async()=>{
 let called=0;
 const mock={getCurrentPosition(success,_failure,options){called++;assert.deepEqual(options,{enableHighAccuracy:true,maximumAge:0,timeout:9000});success({coords:{latitude:1,longitude:2,accuracy:3}});}};
 assert.deepEqual(await captureAttendanceLocation(mock),{latitude:1,longitude:2,accuracy:3});assert.equal(called,1);
 assert.equal(await captureAttendanceLocation({getCurrentPosition(_success,failed){failed({code:1});}}),null);
 assert.equal(await captureAttendanceLocation({getCurrentPosition(success){success({coords:{latitude:91,longitude:0,accuracy:1}});}}),null);
 assert.equal(await captureAttendanceLocation(null),null);
});
