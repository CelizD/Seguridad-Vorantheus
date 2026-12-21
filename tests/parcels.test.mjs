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

import {normalizeParcelReceipt,validParcelReceipt} from "../src/parcels.mjs";
test("Recepción de un paquete: campos cerrados, códigos internos y documento coherente",()=>{
 assert.deepEqual(normalizeParcelReceipt("box","damaged"," area-01 ","carrier_label"," doc-01 "),{kind:"box",condition:"damaged",destination:"AREA-01",documentKind:"carrier_label",documentRef:"DOC-01"});
 assert.deepEqual(normalizeParcelReceipt("envelope","unknown","AREA-2","none",""),{kind:"envelope",condition:"unknown",destination:"AREA-2",documentKind:"none",documentRef:null});
 for(const v of [["bad","unknown","AREA","none",""],["box","bad","AREA","none",""],["box","intact","Full name","none",""],["box","intact","A".repeat(33),"none",""],["box","intact","AREA","none","DOC"],["box","intact","AREA","carrier_label",""],["box","intact","AREA","delivery_note","<bad>"]])assert.equal(normalizeParcelReceipt(...v),null);
});
test("Recibo: proyección exacta sin actor, solicitud, puesto, turno ni destinatario",()=>{
 const row={receipt_id:"00000000-0000-4000-8000-000000000001",parcel_kind:"box",observed_condition:"damaged",destination_code:"AREA-01",document_kind:"carrier_label",document_ref:"DOC-01",recorded_at:"2026-12-21T00:00:00Z"};
 assert.equal(validParcelReceipt(row),true);
 assert.equal(validParcelReceipt({...row,document_kind:"none",document_ref:null}),true);
 for(const extra of [{actor_user_id:"hidden"},{recipient:"hidden"},{shift_id:"hidden"},{document_ref:null},{destination_code:"Full name"},{parcel_kind:"invalid"},{recorded_at:"bad"}])assert.equal(validParcelReceipt({...row,...extra}),false);
});
