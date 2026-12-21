import assert from "node:assert/strict";
import {test} from "node:test";
import {ROLES} from "../src/access.mjs";
import {canReadEmergencyPoints,canManageEmergencyPoints,validEmergencyPoint} from "../src/emergencies.mjs";
test("Emergencias: roles de referencias de coordinación",()=>{
 for(const role of ROLES){assert.equal(canReadEmergencyPoints(role),["owner","admin","supervisor"].includes(role));assert.equal(canManageEmergencyPoints(role),["owner","admin"].includes(role));}
 assert.equal(canReadEmergencyPoints(null),false);
});
test("Emergencias: proyección exacta sin identificadores de actor ni datos de contacto",()=>{
 const row={point_id:"00000000-0000-4000-8000-000000000001",post_id:"00000000-0000-4000-8000-000000000002",post_name:"Coordinación",created_at:"2026-12-21T00:00:00Z",retired_at:null};
 assert.equal(validEmergencyPoint(row),true);
 assert.equal(validEmergencyPoint({...row,retired_at:"2026-12-21T00:01:00Z"}),true);
 for(const extra of [{retired_at:"2026-12-20T00:00:00Z"},{post_id:"bad"},{post_name:""},{created_by:"hidden"},{contact_phone:"hidden"},{request_id:"hidden"}])assert.equal(validEmergencyPoint({...row,...extra}),false);
});

