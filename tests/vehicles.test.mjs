import {test} from "node:test";
import assert from "node:assert/strict";
import {normalizeVehicleInput,vehicleState,normalizeVehiclePlate} from "../src/vehicles.mjs";
const good={code:" v-01 ",plate:"ab-123 c",country:"mx",region:"bc",type:"car",usage:"visitor"};
test("vehicle catalog normalization and strict classification",()=>{
 assert.deepEqual(normalizeVehicleInput(good),{code:"V-01",plate:"AB123C",country:"MX",region:"BC",type:"car",usage:"visitor"});
 for(const changed of [{plate:"--"},{plate:"ÁBC"},{plate:"AB\tC"},{plate:"A".repeat(13)},{country:"MEX"},{region:""},{region:"---"},{code:"--"},{usage:"__proto__"},{type:"truck<script>"}])assert.equal(normalizeVehicleInput({...good,...changed}),null);
 assert.equal(vehicleState("retired"),"retired");assert.equal(vehicleState("invalid"),null);
});

test("operational entry normalizes only the jurisdictional plate",()=>{
 assert.deepEqual(normalizeVehiclePlate("ab-123 c","mx","bc"),{plate:"AB123C",country:"MX",region:"BC"});
 assert.equal(normalizeVehiclePlate("ABC","MX",""),null);
 assert.equal(normalizeVehiclePlate("ABC\n123","MX","BC"),null);
});
