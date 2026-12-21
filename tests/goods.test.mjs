import assert from "node:assert/strict";
import {test} from "node:test";
import {ROLES} from "../src/access.mjs";
import {canReadGoodsCatalog,canManageGoodsCatalog,normalizeGoodsItem,validGoodsItem,validGoodsCode} from "../src/goods.mjs";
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
