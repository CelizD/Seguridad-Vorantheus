import assert from "node:assert/strict";
import {test} from "node:test";
import {ROLES} from "../src/access.mjs";
import {canReadGoodsCatalog,canManageGoodsCatalog,normalizeGoodsItem,validGoodsItem,validGoodsCode,normalizeGoodsMovement,validGoodsMovement} from "../src/goods.mjs";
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
