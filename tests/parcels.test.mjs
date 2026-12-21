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

import {validParcelCustody,validParcelDeliveryPreview,validParcelAuthorizationMinutes} from "../src/parcels.mjs";
test("Entrega: previsualización mínima y vigencia acotada",()=>{
 const preview={authorization_id:"00000000-0000-4000-8000-000000000001",receipt_id:"00000000-0000-4000-8000-000000000002",parcel_kind:"box",observed_condition:"unknown",destination_code:"AREA-01",expires_at:"2026-12-21T01:00:00Z"};
 assert.equal(validParcelDeliveryPreview(preview),true);
 for(const extra of [{actor_user_id:"hidden"},{document_ref:"hidden"},{authorization_id:"bad"},{expires_at:"bad"}])assert.equal(validParcelDeliveryPreview({...preview,...extra}),false);
 for(const n of ["15","60","480"])assert.equal(validParcelAuthorizationMinutes(n),true);
 for(const n of ["14","481","060","60.1",60])assert.equal(validParcelAuthorizationMinutes(n),false);
});
test("Custodia: estado y vínculos coherentes, sin folios ni actores",()=>{
 const row={receipt_id:"00000000-0000-4000-8000-000000000002",post_name:"Recepción",parcel_kind:"box",observed_condition:"unknown",destination_code:"AREA-01",recorded_at:"2026-12-21T00:00:00Z",state:"received",authorization_id:null,expires_at:null,delivery_id:null,delivered_at:null};
 const grant={...row,state:"authorized",authorization_id:"00000000-0000-4000-8000-000000000001",expires_at:"2026-12-21T01:00:00Z"};
 const delivered={...grant,state:"delivered",delivery_id:"00000000-0000-4000-8000-000000000003",delivered_at:"2026-12-21T00:30:00Z"};
 for(const v of [row,grant,{...grant,state:"expired"},delivered])assert.equal(validParcelCustody(v),true);
 for(const v of [{...row,state:"delivered"},{...grant,delivery_id:delivered.delivery_id},{...delivered,delivered_at:"2026-12-21T01:01:00Z"},{...delivered,actor_user_id:"hidden"},{...grant,document_ref:"hidden"}])assert.equal(validParcelCustody(v),false);
});

import {validParcelHistory,validParcelReport,validParcelReportDays,parcelReportKeys} from "../src/parcels.mjs";
test("Historial de paquetería: eventos mínimos y sin datos de destino o permiso",()=>{
 const row={receipt_id:"00000000-0000-4000-8000-000000000001",event_kind:"received",event_at:"2026-12-21T00:00:00Z",parcel_kind:"box"};
 assert.equal(validParcelHistory(row),true);
 assert.equal(validParcelHistory({...row,event_kind:"delivered"}),true);
 for(const extra of [{event_kind:"bad"},{event_at:"bad"},{document_ref:"hidden"},{destination_code:"hidden"},{authorization_id:"hidden"},{actor_user_id:"hidden"}])assert.equal(validParcelHistory({...row,...extra}),false);
});
test("Reporte de paquetería: ámbito, ventana y umbral",()=>{
 const org="00000000-0000-4000-8000-000000000001",site="00000000-0000-4000-8000-000000000002";
 const row={format:"vorantheus-parcel-report-v1",privacy_threshold:5,organization_id:org,site_id:site,days:7,from_day:"2026-12-15",to_day:"2026-12-21",as_of:"2026-12-21T00:00:00Z",rows:parcelReportKeys.map(key=>({key,status:"ok",count:0}))};
 assert.equal(validParcelReportDays("7"),true);assert.equal(validParcelReportDays("07"),false);
 assert.equal(validParcelReport(row,org,site,7),true);
 assert.equal(validParcelReport(row,org,org,7),false);
 const changed=(value)=>({...row,rows:[value,...row.rows.slice(1)]});
 assert.equal(validParcelReport(changed({...row.rows[0],count:5}),org,site,7),true);
 assert.equal(validParcelReport(changed({...row.rows[0],count:4}),org,site,7),false);
 assert.equal(validParcelReport(changed({...row.rows[0],status:"suppressed",count:null}),org,site,7),true);
 assert.equal(validParcelReport(changed({...row.rows[0],status:"suppressed",count:2}),org,site,7),false);
 assert.equal(validParcelReport({...row,receipt_id:"hidden"},org,site,7),false);
});
