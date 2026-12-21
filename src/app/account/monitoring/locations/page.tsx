import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {canViewMonitoring,monitoringPage,MONITORING_PAGE_SIZE} from "../../../../monitoring.mjs";
import {plotSamples,SAMPLE_LABELS} from "../../../../monitoring-map.mjs";
import {AdminShell} from "../../../components/admin-shell";
export const dynamic="force-dynamic";
type Row={shift_id:string;display_name:string;post_name:string;as_of:string;last_scan_at:string|null;sample_state:string;latitude:number|null;longitude:number|null;accuracy_m:number|null};
const utc=(value:string)=>new Date(value).toISOString().replace("T"," ").slice(0,19)+" UTC";
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;page?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext();
 if(!selected||!canViewMonitoring(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","monitoring").maybeSingle();
 if(m.error)throw Error("Could not check monitoring configuration");
 if(!m.data?.enabled)redirect("/account?status=forbidden");
 const q=await searchParams,page=monitoringPage(q.page);
 const sites=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name").order("id");
 if(sites.error)throw Error("Could not load sites");
 const site=q.site===undefined?sites.data?.[0]:sites.data?.find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 let rows:Row[]=[];
 if(site){
  const r=await supabase.rpc("monitoring_locations",{p_org:selected.id,p_site:site.id,p_offset:(page-1)*MONITORING_PAGE_SIZE});
  if(r.error){if(r.error.code==="42501")redirect("/account?status=forbidden");throw Error("Could not load last locations");}
  rows=r.data??[];
 }
 const visible=rows.slice(0,MONITORING_PAGE_SIZE),plot=plotSamples(visible);
 const href=(n:number)=>"/account/monitoring/locations?"+new URLSearchParams({site:site?.id??"",page:String(n)});
 return <AdminShell title="Últimas ubicaciones" description={selected.name+" · Personal en turno confirmado"} email={user.email??""} back="/account/monitoring">
  <p className="notice">Lecturas puntuales de QR, no GPS en vivo. Solo se dibuja la última lectura en línea de los últimos 60 minutos, con precisión reportada de hasta 100 m. Las coordenadas se redondean a tres decimales; no acreditan presencia física.</p>
  {!site?<section className="card"><p>Sin instalaciones disponibles.</p></section>:<>
   <section className="card"><form className="shift-filters" method="get"><label>Instalación<select name="site" defaultValue={site.id}>{(sites.data??[]).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><button>Actualizar consulta</button></form>
   {rows[0]&&<p className="muted">Corte: {utc(rows[0].as_of)}</p>}</section>
   <section className="card"><h2>Mapa relativo de lecturas</h2>
   <p className="muted">Plano de coordenadas sin calles ni proveedor cartográfico. Norte arriba; escala ajustada a las lecturas de esta página. Los números corresponden a la lista.</p>
   {plot?<div style={{position:"relative",height:320,overflow:"hidden",border:"1px solid currentColor",borderRadius:12,backgroundImage:"linear-gradient(to right, #8294a333 1px, transparent 1px),linear-gradient(to bottom, #8294a333 1px, transparent 1px)",backgroundSize:"10% 10%"}} role="img" aria-label="Plano relativo de lecturas recientes; ubicación aproximada de cada número detallada en la lista">
    <strong style={{position:"absolute",top:8,right:12}}>↑ N</strong>
    {plot.points.map(p=><span key={p.lat+","+p.lon} title={p.indices.join(", ")} style={{position:"absolute",left:p.x+"%",top:p.y+"%",transform:"translate(-50%,-50%)",background:"#155e75",color:"#fff",border:"2px solid white",borderRadius:18,padding:"4px 7px",fontSize:12,whiteSpace:"nowrap"}}>{p.indices.length>3?p.indices.length+" lecturas":p.indices.join(",")}</span>)}
   </div>:<p>No hay lecturas recientes aptas para dibujar en esta página.</p>}
   </section>
   <div className="shift-grid">{visible.map((row,i)=><section className="card shift-card" key={row.shift_id}>
    <div className="split-title"><h2>{i+1}. {row.display_name}</h2><span className={"state-pill "+(row.sample_state==="recent"?"positive":"neutral")}>{SAMPLE_LABELS[row.sample_state]??"No disponible"}</span></div>
    <p className="muted">{row.post_name}</p><p>Último QR confirmado: {row.last_scan_at?utc(row.last_scan_at):"—"}</p>
    {row.sample_state==="recent"&&row.latitude!==null&&row.longitude!==null&&<p>Coordenadas aproximadas: {row.latitude.toFixed(3)}, {row.longitude.toFixed(3)} · GPS ±{row.accuracy_m} m (antes de redondear)</p>}
   </section>)}</div>
   {!visible.length&&<p>No hay personal en turno confirmado en esta página.</p>}
   <nav className="instruction-pagination" aria-label="Paginación">{page>1&&<Link href={href(page-1)} prefetch={false}>Anterior</Link>}{rows.length>MONITORING_PAGE_SIZE&&page<2001&&<Link href={href(page+1)} prefetch={false}>Siguiente</Link>}</nav>
  </>}
 </AdminShell>;
}
