import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {AdminShell} from "../../../components/admin-shell";
import {isUuid} from "../../../../identity.mjs";
import {canManageGoodsCatalog,validGoodsHistory,validGoodsReport,movementDirectionLabels} from "../../../../goods.mjs";
import type {GoodsHistory,GoodsReport,GoodsReportKey} from "../../../../goods.mjs";
export const dynamic="force-dynamic";
const labels:Record<GoodsReportKey,string>={available:"Pases vigentes",consumed:"Pases consumidos",entry_linked:"Entradas con pase",entry_unlinked:"Entradas sin pase",exit_linked:"Salidas con pase",exit_unlinked:"Salidas sin pase",expired:"Pases vencidos",revoked:"Pases revocados",unavailable:"Pases con referencia retirada"};
const units={piece:"pieza(s)",box:"caja(s)",pallet:"tarima(s)"};
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;days?:string;at?:string;id?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase,user}=await loadContext(),q=await searchParams;
 if(!selected||!canManageGoodsCatalog(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","asset_goods").maybeSingle();
 if(m.error||m.data?.enabled!==true)redirect("/account?status=forbidden");
 const r=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name").order("id");
 if(r.error)throw Error("Could not load sites");
 const sites:{id:string;name:string}[]=r.data??[],site=q.site===undefined?sites[0]:sites.find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 const days=q.days==="30"?30:7;
 const after=typeof q.at==="string"&&q.at.length<=40&&Number.isFinite(Date.parse(q.at))&&typeof q.id==="string"&&isUuid(q.id)?{at:q.at,id:q.id}:null;
 let rows:GoodsHistory[]=[],report:GoodsReport|null=null;
 if(site){
 const [v,b]=await Promise.all([supabase.rpc("list_goods_history",{p_org:selected.id,p_site:site.id,p_days:days,p_after_at:after?.at??null,p_after_id:after?.id??null}),supabase.rpc("get_goods_report",{p_org:selected.id,p_site:site.id,p_days:days})]);
 if(v.error?.code==="42501"||b.error?.code==="42501")redirect("/account?status=forbidden");
 if(v.error?.code==="22023"&&after)redirect("/account/goods/history?"+new URLSearchParams({site:site.id,days:String(days)}));
 if(v.error||b.error||!Array.isArray(v.data)||v.data.length>51||!v.data.every(validGoodsHistory)||!validGoodsReport(b.data,selected.id,site.id,days))throw Error("Could not load goods history");
 rows=v.data;report=b.data;
 }
 const href=(row?:GoodsHistory)=>"/account/goods/history?"+new URLSearchParams({site:site?.id??"",days:String(days),...(row?{at:row.recorded_at,id:row.movement_id}:{})});
 return <AdminShell title="Historial y reportes de bienes" description={selected.name+" · Consulta autorizada"} email={user.email??""}>
 <p><Link href="/account/goods" prefetch={false}>Volver al catálogo</Link></p>
 {!site||!report?<p>No hay instalaciones disponibles.</p>:<>
 <section className="card"><form method="get" className="shift-filters"><label>Instalación<select name="site" defaultValue={site.id}>{sites.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><label>Periodo UTC<select name="days" defaultValue={days}><option value="7">7 días</option><option value="30">30 días</option></select></label><button>Consultar</button></form></section>
 <section className="card"><h2>Movimientos registrados</h2><p className="muted">Observaciones independientes, no existencias ni confirmación de acceso físico. Historial interno sin folios ni identidad del operador.</p>{rows.length===0?<p>No hay registros en esta página.</p>:<div className="table-wrap" role="region" tabIndex={0} aria-label="Historial de bienes"><table className="admin-table"><thead><tr><th scope="col">Fecha UTC</th><th scope="col">Referencia</th><th scope="col">Dirección</th><th scope="col">Cantidad</th><th scope="col">Pase</th></tr></thead><tbody>{rows.slice(0,50).map(row=><tr key={row.movement_id}><td><time dateTime={row.recorded_at}>{new Date(row.recorded_at).toISOString().slice(0,19).replace("T"," ")}</time></td><th scope="row">{row.item_code} · {row.item_label}</th><td>{movementDirectionLabels[row.direction]}</td><td>{row.quantity} {units[row.unit]}</td><td>{row.linked?"Vinculado":"Sin vínculo"}</td></tr>)}</tbody></table></div>}
 <nav className="instruction-pagination" aria-label="Páginas de historial">{after&&<Link href={href()} prefetch={false}>Primera página</Link>}{rows.length>50&&<Link href={href(rows[49])} prefetch={false}>Siguiente</Link>}</nav></section>
 <section className="card"><h2>Reporte agregado</h2><p>{report.from_day} a {report.to_day} UTC · Día actual parcial. Los estados de pases corresponden al corte actual y a pases emitidos durante la ventana.</p><p className="notice">Los grupos de 1 a 4 registros se ocultan; cero significa que no se registraron eventos en el grupo. No son datos anónimos ni existencias.</p><div className="table-wrap"><table className="admin-table"><thead><tr><th scope="col">Grupo</th><th scope="col">Registros</th></tr></thead><tbody>{report.rows.map(row=><tr key={row.key}><th scope="row">{labels[row.key]}</th><td>{row.status==="suppressed"?"Protegido":row.count}</td></tr>)}</tbody></table></div>
 <form method="post" action={"/api/goods/report?"+new URLSearchParams({org:selected.id,site:site.id,days:String(days)})}><button>Descargar reporte JSON</button></form><p className="muted">La exportación se recalcula y audita; no incluye filas individuales.</p></section>
 </>}
 </AdminShell>;
}
