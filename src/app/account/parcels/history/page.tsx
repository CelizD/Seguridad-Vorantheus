import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {AdminShell} from "../../../components/admin-shell";
import {isUuid} from "../../../../identity.mjs";
import {canManageParcelPoints,validParcelHistory,validParcelReport,parcelKindLabels,parcelHistoryLabels} from "../../../../parcels.mjs";
import type {ParcelHistory,ParcelReport,ParcelReportKey} from "../../../../parcels.mjs";
export const dynamic="force-dynamic";
const labels:Record<ParcelReportKey,string>={received:"Recepciones registradas",delivered:"Entregas registradas",authorization_valid:"Permisos vigentes",authorization_expired:"Permisos vencidos",authorization_revoked:"Permisos revocados",authorization_delivered:"Permisos consumidos"};
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;days?:string;at?:string;id?:string;kind?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase,user}=await loadContext(),q=await searchParams;
 if(!selected||!canManageParcelPoints(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","parcels").maybeSingle();
 if(m.error||m.data?.enabled!==true)redirect("/account?status=forbidden");
 const r=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name").order("id");
 if(r.error)throw Error("Could not load sites");
 const sites:{id:string;name:string}[]=r.data??[],site=q.site===undefined?sites[0]:sites.find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 const days=q.days==="30"?30:7;
 const after=typeof q.at==="string"&&q.at.length<=40&&Number.isFinite(Date.parse(q.at))&&typeof q.id==="string"&&isUuid(q.id)&&(q.kind==="received"||q.kind==="delivered")?{at:q.at,id:q.id,kind:q.kind}:null;
 let rows:ParcelHistory[]=[],report:ParcelReport|null=null;
 if(site){
  const [v,b]=await Promise.all([supabase.rpc("list_parcel_history",{p_org:selected.id,p_site:site.id,p_days:days,p_after_at:after?.at??null,p_after_id:after?.id??null,p_after_kind:after?.kind??null}),supabase.rpc("get_parcel_report",{p_org:selected.id,p_site:site.id,p_days:days})]);
  if(v.error?.code==="42501"||b.error?.code==="42501")redirect("/account?status=forbidden");
  if(v.error?.code==="22023"&&after)redirect("/account/parcels/history?"+new URLSearchParams({site:site.id,days:String(days)}));
  if(v.error||b.error||!Array.isArray(v.data)||v.data.length>51||!v.data.every(validParcelHistory)||!validParcelReport(b.data,selected.id,site.id,days))throw Error("Could not load parcel history");
  rows=v.data;report=b.data;
 }
 const href=(row?:ParcelHistory)=>"/account/parcels/history?"+new URLSearchParams({site:site?.id??"",days:String(days),...(row?{at:row.event_at,id:row.receipt_id,kind:row.event_kind}:{})});
 return <AdminShell title="Historial y reportes de paquetería" description={selected.name+" · Consulta autorizada"} email={user.email??""}>
 <p><Link href="/account/parcels" prefetch={false}>Volver a puntos de recepción</Link> · <Link href={"/account/parcels/custody"+(site?"?"+new URLSearchParams({site:site.id}):"")} prefetch={false}>Custodia y permisos</Link></p>
 {!site||!report?<p>No hay instalaciones disponibles.</p>:<>
 <section className="card"><form method="get" className="shift-filters"><label>Instalación<select name="site" defaultValue={site.id}>{sites.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><label>Periodo UTC<select name="days" defaultValue={days}><option value="7">7 días</option><option value="30">30 días</option></select></label><button>Consultar</button></form></section>
 <section className="card"><h2>Recepciones y entregas registradas</h2><p className="muted">Eventos independientes por su fecha de registro. El recibo interno enlaza la recepción y entrega sin exponer folios, destinos, permisos ni identidad de operadores.</p>{rows.length===0?<p>No hay eventos en esta página.</p>:<div className="table-wrap" role="region" tabIndex={0} aria-label="Historial de paquetería"><table className="admin-table"><thead><tr><th scope="col">Fecha UTC</th><th scope="col">Evento</th><th scope="col">Tipo</th><th scope="col">Recibo interno</th></tr></thead><tbody>{rows.slice(0,50).map(row=><tr key={row.receipt_id+":"+row.event_kind}><td><time dateTime={row.event_at}>{new Date(row.event_at).toISOString().slice(0,19).replace("T"," ")}</time></td><th scope="row">{parcelHistoryLabels[row.event_kind]}</th><td>{parcelKindLabels[row.parcel_kind]}</td><td><code>{row.receipt_id}</code></td></tr>)}</tbody></table></div>}
 <nav className="instruction-pagination" aria-label="Páginas de historial">{after&&<Link href={href()} prefetch={false}>Primera página</Link>}{rows.length>50&&<Link href={href(rows[49])} prefetch={false}>Siguiente</Link>}</nav></section>
 <section className="card"><h2>Reporte agregado</h2><p>{report.from_day} a {report.to_day} UTC · Día actual parcial. Las recepciones y entregas se cuentan por sus propias fechas; los permisos se cuentan por fecha de emisión y estado actual.</p><p className="notice">Los grupos de 1 a 4 registros se ocultan. Cero significa ausencia de eventos del grupo. No refleja existencias ni custodia física, y no garantiza anonimato.</p><div className="table-wrap"><table className="admin-table"><thead><tr><th scope="col">Grupo</th><th scope="col">Registros</th></tr></thead><tbody>{report.rows.map(row=><tr key={row.key}><th scope="row">{labels[row.key]}</th><td>{row.status==="suppressed"?"Protegido":row.count}</td></tr>)}</tbody></table></div>
 <form method="post" action={"/api/parcels/report?"+new URLSearchParams({org:selected.id,site:site.id,days:String(days)})}><button>Descargar reporte JSON</button></form><p className="muted">La exportación se recalcula y audita; no incluye eventos individuales ni identificadores de recibos.</p></section>
 </>}
 </AdminShell>;
}
