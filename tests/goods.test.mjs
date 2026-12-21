import assert from "node:assert/strict";
import {test} from "node:test";
import {ROLES} from "../src/access.mjs";
import {canReadGoodsCatalog,canManageGoodsCatalog,normalizeGoodsItem,validGoodsItem,validGoodsCode,normalizeGoodsMovement,validGoodsMovement,normalizeGoodsAuthorization,validGoodsAuthorizationPreview,validGoodsAuthorization,validGoodsMovementAccess} from "../src/goods.mjs";
test("Activos y mercancías: roles de catálogo",()=>{
 for(const r of ROLES){assert.equal(canReadGoodsCatalog(r),["owner","admin","supervisor"].includes(r));assert.equal(canManageGoodsCatalog(r),["owner","admin"].includes(r));}
 assert.equal(canReadGoodsCatalog(null),false);
});
test("Referencia de catálogo: normalización y límites",()=>{
 assert.deepEqual(normalizeGoodsItem(" ref-01 "," Máquina / caja ","asset","piece"),{code:"REF-01",label:"Máquina / caja",kind:"asset",unit:"piece"});
 assert.deepEqual(normalizeGoodsItem("M-01","Caja","merchandise","pallet"),{code:"M-01",label:"Caja",kind:"merchandise",unit:"pallet"});
 for(const [code,label,kind,unit] of [["--","Tool","asset","piece"],["A".repeat(33),"Tool","asset","piece"],["ABC","<script>","asset","piece"],["ABC","a".repeat(81),"asset","piece"],["ABC","\nCaja","asset","piece"],["ABC","----","asset","piece"],["ABC","Caja","asset","box"],["ABC","Caja","other","piece"],["ABC","Caja","merchandise",null]]){
  assert.equal(normalizeGoodsItem(code,label,kind,unit),null);
 }
 assert.equal(validGoodsCode("REF-01"),true);assert.equal(validGoodsCode("ref-01"),false);
});
test("La respuesta no expone actores, solicitudes, cantidades ni precios",()=>{
 const row={item_id:"00000000-0000-4000-8000-000000000001",item_code:"A-1",item_label:"Herramienta",item_kind:"asset",unit:"piece",created_at:"2026-12-21T00:00:00Z",retired_at:null};
 assert.equal(validGoodsItem(row),true);
 assert.equal(validGoodsItem({...row,retired_at:"2026-12-21T01:00:00Z"}),true);
 assert.equal(validGoodsItem({...row,retired_at:"2026-12-20T01:00:00Z"}),false);
 assert.equal(validGoodsItem({...row,unit:"box"}),false);
 for(const extra of [{created_by:"private"},{request_id:"private"},{quantity:1},{price:1},{site_id:"private"}])assert.equal(validGoodsItem({...row,...extra}),false);
});

test("Movimientos: cantidades discretas y referencia documental coherente",()=>{
 assert.deepEqual(normalizeGoodsMovement(" ref-01 ","exit","100000","internal_pass"," ab-12 "),{code:"REF-01",direction:"exit",quantity:100000,documentKind:"internal_pass",documentRef:"AB-12"});
 assert.deepEqual(normalizeGoodsMovement("REF-02","entry","1","none",""),{code:"REF-02",direction:"entry",quantity:1,documentKind:"none",documentRef:null});
 for(const q of ["0","-1","1.5","1e3","01","100001"," 1",1,null])assert.equal(normalizeGoodsMovement("REF-01","entry",q,"none",""),null);
 for(const [k,r] of [["none","DOC-1"],["none"," "],["delivery_note",""],["internal_pass","<tag>"],["other","X"],["dispatch_note","A".repeat(33)]])assert.equal(normalizeGoodsMovement("REF-01","entry","1",k,r),null);
 assert.equal(normalizeGoodsMovement("REF-01","transfer","1","none",""),null);
});
test("Recibo de movimiento: ámbito mínimo sin identidad, autorización o saldo",()=>{
 const row={movement_id:"00000000-0000-4000-8000-000000000001",item_code:"REF-01",item_label:"Herramienta",item_kind:"asset",unit:"piece",direction:"exit",quantity:1,document_kind:"none",document_ref:null,recorded_at:"2026-12-21T00:00:00Z"};
 assert.equal(validGoodsMovement(row),true);
 assert.equal(validGoodsMovement({...row,document_kind:"delivery_note",document_ref:"DOC-1"}),true);
 for(const v of [{document_ref:"DOC-1"},{document_kind:"internal_pass"},{quantity:-1},{quantity:100001},{quantity:1.5},{unit:"box"},{direction:"transfer"},{actor_user_id:"private"},{request_id:"private"},{authorized:true},{stock:10}])assert.equal(validGoodsMovement({...row,...v}),false);
});

test("Pases: documento obligatorio y vigencia acotada",()=>{
 assert.deepEqual(normalizeGoodsAuthorization("ref-01","exit","2","internal_pass","doc-1","60"),{code:"REF-01",direction:"exit",quantity:2,documentKind:"internal_pass",documentRef:"DOC-1",minutes:60});
 for(const minutes of ["0","14","481","15.5","1e2",60,null])assert.equal(normalizeGoodsAuthorization("REF-01","exit","2","internal_pass","DOC-1",minutes),null);
 assert.equal(normalizeGoodsAuthorization("REF-01","exit","2","none","","60"),null);
});
test("Proyecciones de pases y movimientos distinguen consumo de observación",()=>{
 const id="00000000-0000-4000-8000-000000000001",mid="00000000-0000-4000-8000-000000000002";
 const pre={authorization_id:id,item_code:"REF-01",item_label:"Herramienta",item_kind:"asset",unit:"piece",direction:"exit",quantity:2,document_kind:"internal_pass",document_ref:"DOC-1",expires_at:"2026-12-21T01:00:00Z"};
 assert.equal(validGoodsAuthorizationPreview(pre),true);
 for(const delta of [{created_by:"private"},{request_id:"private"},{document_kind:"none",document_ref:null},{quantity:0},{expires_at:"bad"}])assert.equal(validGoodsAuthorizationPreview({...pre,...delta}),false);
 const a={...pre,post_name:"Puesto A",created_at:"2026-12-21T00:00:00Z",state:"available",movement_id:null};
 assert.equal(validGoodsAuthorization(a),true);
 assert.equal(validGoodsAuthorization({...a,state:"consumed",movement_id:mid}),true);
 assert.equal(validGoodsAuthorization({...a,state:"consumed"}),false);
 assert.equal(validGoodsAuthorization({...a,movement_id:mid}),false);
 assert.equal(validGoodsAuthorization({...a,organization_id:"private"}),false);
 const {authorization_id,expires_at,...rest}=pre;
 const m={...rest,movement_id:mid,recorded_at:"2026-12-21T00:30:00Z",authorization_id:id};
 assert.equal(validGoodsMovementAccess(m),true);
 assert.equal(validGoodsMovementAccess({...m,authorization_id:null}),true);
 assert.equal(validGoodsMovementAccess({...m,document_kind:"none",document_ref:null}),false);
 assert.equal(validGoodsMovementAccess({...m,authorized:true}),false);
});

import {goodsReportKeys,validGoodsReport,validGoodsHistory,validGoodsReportDays} from "../src/goods.mjs";
test("Historial de bienes omite folios, actores y pases",()=>{
 const row={movement_id:"00000000-0000-4000-8000-000000000001",item_code:"A-1",item_label:"Herramienta",item_kind:"asset",unit:"piece",direction:"exit",quantity:2,recorded_at:"2026-12-21T00:00:00Z",linked:true};
 assert.equal(validGoodsHistory(row),true);
 for(const extra of [{document_ref:"DOC-1"},{actor_user_id:"hidden"},{authorization_id:"hidden"},{linked:"true"}])assert.equal(validGoodsHistory({...row,...extra}),false);
});
test("Reporte de bienes: proyección exacta y supresión",()=>{
 const org="00000000-0000-4000-8000-000000000001",site="00000000-0000-4000-8000-000000000002";
 const row={format:"vorantheus-goods-report-v1",privacy_threshold:5,organization_id:org,site_id:site,days:7,from_day:"2026-12-15",to_day:"2026-12-21",as_of:"2026-12-21T00:00:00Z",rows:goodsReportKeys.map(key=>({key,status:"ok",count:0}))};
 assert.equal(validGoodsReportDays("7"),true);assert.equal(validGoodsReportDays("8"),false);
 assert.equal(validGoodsReport(row,org,site,7),true);
 const altered=(value)=>({...row,rows:[value,...row.rows.slice(1)]});
 assert.equal(validGoodsReport(altered({...row.rows[0],count:3}),org,site,7),false);
 assert.equal(validGoodsReport(altered({...row.rows[0],status:"suppressed",count:null}),org,site,7),true);
 assert.equal(validGoodsReport(altered({...row.rows[0],status:"suppressed",count:2}),org,site,7),false);
 assert.equal(validGoodsReport({...row,actor:"hidden"},org,site,7),false);
});
