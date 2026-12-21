import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {AdminShell} from "../../components/admin-shell";
import {canManageGoodsCatalog,canReadGoodsCatalog,validGoodsCode,validGoodsItem} from "../../../goods.mjs";
import type {GoodsItem} from "../../../goods.mjs";
import {registerGoods,retireGoods} from "./actions";
export const dynamic="force-dynamic";
const messages:Record<string,string>={invalid:"Revisa el código, descripción, tipo y unidad.",duplicate:"El código o solicitud ya existe en el catálogo.",saved:"Referencia registrada.",retired:"Referencia retirada definitivamente del catálogo.",failed:"No se confirmó la operación. Consulta el catálogo antes de reintentar."};
const kinds={asset:"Activo",merchandise:"Mercancía"},units={piece:"Pieza",box:"Caja",pallet:"Tarima"};
type Site={id:string;name:string};
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;after?:string;state?:string;kind?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase,user}=await loadContext(),q=await searchParams;
 if(!selected||!canReadGoodsCatalog(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","asset_goods").maybeSingle();
 if(m.error||m.data?.enabled!==true)redirect("/account?status=forbidden");
 const r=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name").order("id");
 if(r.error)throw Error("Could not load sites");
 const sites:Site[]=r.data??[],site=q.site===undefined?sites[0]:sites.find(s=>s.id===q.site),after=validGoodsCode(q.after)?q.after:null,manager=canManageGoodsCatalog(selected.role);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 const state=q.state==="active"||q.state==="retired"?q.state:"all",kind=q.kind==="asset"||q.kind==="merchandise"?q.kind:null;
 let rows:GoodsItem[]=[];
 if(site){
  const v=await supabase.rpc("list_goods_items",{p_org:selected.id,p_site:site.id,p_after:after,p_state:state,p_kind:kind});
  if(v.error?.code==="42501")redirect("/account?status=forbidden");
  if(v.error||!Array.isArray(v.data)||v.data.length>51||!v.data.every(validGoodsItem))throw Error("Could not load goods catalog");
  rows=v.data;
 }
 const href=(cursor?:string)=>"/account/goods?"+new URLSearchParams({site:site?.id??"",state,...(kind?{kind}:{}),...(cursor?{after:cursor}:{})});
 return <AdminShell title="Activos y mercancías" description={selected.name+" · Catálogo por instalación"} email={user.email??""}>
 <p className="notice">Catálogo de referencias para futuro control de acceso de bienes. No registra existencias, entradas, salidas ni autoriza el movimiento físico. No es el inventario de equipos internos.</p>
 {manager&&<p><Link href={"/account/goods/authorizations"+(site?"?"+new URLSearchParams({site:site.id}):"")} prefetch={false}>Pases administrativos de bienes</Link> · <Link href={"/account/goods/history"+(site?"?"+new URLSearchParams({site:site.id}):"")} prefetch={false}>Historial y reportes</Link></p>}
 {typeof q.status==="string"&&Object.hasOwn(messages,q.status)&&<p role="status">{messages[q.status]}</p>}
 {!site?<p>No hay instalaciones disponibles.</p>:<>
 <section className="card"><form method="get" className="shift-filters"><label>Instalación<select name="site" defaultValue={site.id}>{sites.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><label>Estado<select name="state" defaultValue={state}><option value="all">Todos</option><option value="active">Activos</option><option value="retired">Retirados</option></select></label><label>Tipo<select name="kind" defaultValue={kind??""}><option value="">Todos</option><option value="asset">Activo</option><option value="merchandise">Mercancía</option></select></label><button>Consultar</button></form></section>
 {manager&&<section className="card"><h2>Nueva referencia</h2><form action={registerGoods} className="form">
 <input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="request" value={randomUUID()}/>
 <label>Código interno<input name="code" required maxLength={32} placeholder="REF-01"/></label>
 <label>Nombre corto<input name="label" required maxLength={80} placeholder="Herramienta o caja de material"/></label>
 <label>Tipo<select name="kind"><option value="asset">Activo</option><option value="merchandise">Mercancía</option></select></label>
 <label>Unidad de referencia<select name="unit"><option value="piece">Pieza</option><option value="box">Caja (mercancía)</option><option value="pallet">Tarima (mercancía)</option></select></label>
 <p className="muted">Usa un nombre genérico, sin datos personales, series, documentos o precios. Los activos sólo admiten pieza.</p>
 <label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Confirmo registrar sólo una referencia de catálogo.</label><button>Registrar</button></form></section>}
 <section className="card"><h2>Referencias · {site.name}</h2>{!rows.length?<p className="muted">No hay referencias en esta página.</p>:<div className="table-wrap" role="region" aria-label="Catálogo de referencias" tabIndex={0}><table className="admin-table"><thead><tr><th scope="col">Código</th><th scope="col">Nombre</th><th scope="col">Tipo</th><th scope="col">Unidad</th><th scope="col">Estado</th>{manager&&<th scope="col">Acción</th>}</tr></thead><tbody>{rows.slice(0,50).map(v=><tr key={v.item_id}><th scope="row">{v.item_code}</th><td>{v.item_label}</td><td>{kinds[v.item_kind]}</td><td>{units[v.unit]}</td><td>{v.retired_at?"Retirada":"Activa"}</td>{manager&&<td>{!v.retired_at&&<form action={retireGoods} className="form"><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="item" value={v.item_id}/><label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Retiro definitivo</label><button className="secondary">Retirar</button></form>}</td>}</tr>)}</tbody></table></div>}
 <nav className="instruction-pagination" aria-label="Páginas del catálogo">{after&&<Link href={href()} prefetch={false}>Primera página</Link>}{rows.length>50&&<Link href={href(rows[49].item_code)} prefetch={false}>Siguiente</Link>}</nav></section>
 </>}
 </AdminShell>;
}
