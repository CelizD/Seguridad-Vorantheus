import assert from "node:assert/strict";
import {test} from "node:test";
import {ROLES} from "../src/access.mjs";
import {canReadParcelPoints,canManageParcelPoints,validParcelPoint} from "../src/parcels.mjs";
test("Paquetería: roles de puntos de recepción",()=>{
 for(const role of ROLES){assert.equal(canReadParcelPoints(role),["owner","admin","supervisor"].includes(role));assert.equal(canManageParcelPoints(role),["owner","admin"].includes(role));}
 assert.equal(canReadParcelPoints(null),false);
});
test("Paquetería: proyección exacta sin identificadores de actor ni datos de destinatario",()=>{
 const row={point_id:"00000000-0000-4000-8000-000000000001",post_id:"00000000-0000-4000-8000-000000000002",post_name:"Recepción",created_at:"2026-12-21T00:00:00Z",retired_at:null};
 assert.equal(validParcelPoint(row),true);
 assert.equal(validParcelPoint({...row,retired_at:"2026-12-21T00:01:00Z"}),true);
 for(const extra of [{retired_at:"2026-12-20T00:00:00Z"},{post_id:"bad"},{post_name:""},{created_by:"hidden"},{recipient:"hidden"},{request_id:"hidden"}])assert.equal(validParcelPoint({...row,...extra}),false);
});
