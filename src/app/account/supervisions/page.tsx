import Link from "next/link";
import {randomUUID} from "node:crypto";
import {redirect} from "next/navigation";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
import {roleLabels} from "../../../lib/labels";
import {AdminShell} from "../../components/admin-shell";
import {submitSupervision} from "./actions";
export const dynamic="force-dynamic";
const items={presence:"Presencia del personal",uniform:"Uniforme",logbook:"Bitácora",equipment:"Equipo",site_condition:"Condiciones de la instalación"} as const;
type Item=keyof typeof items;
const statuses:Record<string,string>={ok:"Conforme",issue:"Observación",not_checked:"No revisado"};
const messages:Record<string,string>={saved:"Supervisión registrada.",invalid:"Revisa las respuestas; al menos un punto debe revisarse.",failed:"No se pudo registrar la supervisión.",selection:"Cambió la empresa seleccionada."};
type Row=Record<Item,string>&{supervision_id:string;created_at:string;actor_user_id:string;actor_role:string};
export default async function SupervisionsPage({searchParams}:{searchParams:Promise<{site?:string;after?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext();
 if(!selected||!["owner","admin","supervisor"].includes(selected.role))redirect("/account?status=forbidden");
 const q=await searchParams,org=selected.id;
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",org).eq("module_key","supervision").maybeSingle();
 if(m.error)throw Error("Could not verify supervision module");
 if(!m.data?.enabled)redirect("/account?status=forbidden");
 const sites=await supabase.from("sites").select("id,name").eq("organization_id",org).order("name").order("id");
 if(sites.error)throw Error("Could not load sites");
 const site=q.site===undefined?sites.data?.[0]:sites.data?.find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 const after=typeof q.after==="string"&&isUuid(q.after)?q.after:null;
 let rows:Row[]=[];
 if(site){const r=await supabase.rpc("list_supervisions",{p_org:org,p_site:site.id,p_after:after});if(r.error){if(r.error.code==="42501")redirect("/account?status=forbidden");if(r.error.code==="22023")redirect("/account/supervisions?site="+site.id);throw Error("Could not load supervisions");}rows=r.data??[];}
 const base="/account/supervisions?site="+(site?.id??"");
 return <AdminShell title="Supervisiones" description={selected.name} email={user.email??""}>
 <nav className="section-nav"><Link className="nav-link" href={"/account/supervisions/visits"+(site?"?site="+site.id:"")}>Planificación y seguimiento de visitas</Link><Link className="nav-link" href={"/account/supervisions/findings"+(site?"?site="+site.id:"")}>Hallazgos y acciones correctivas</Link></nav>
 {typeof q.status==="string"&&Object.hasOwn(messages,q.status)&&<p className="notice" role="status">{messages[q.status]}</p>}
 {site?<><section className="card"><form method="get" className="shift-filters"><label>Instalación<select name="site" defaultValue={site.id}>{(sites.data??[]).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><button>Consultar</button></form></section>
 <section className="card"><h2>Nueva supervisión</h2><p className="muted">Registra observaciones de esta visita. No genera asistencia ni incidentes automáticamente.</p><form className="form" action={submitSupervision}><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="request" value={randomUUID()}/>
 {Object.entries(items).map(([key,label])=><label key={key}>{label}<select name={key} required defaultValue=""><option value="" disabled>Seleccionar resultado</option>{Object.entries(statuses).map(([value,text])=><option value={value} key={value}>{text}</option>)}</select></label>)}<button>Registrar supervisión</button></form></section>
 <section className="card"><h2>Historial de {site.name}</h2><div className="shift-grid">{rows.map(r=><article className="shift-card" key={r.supervision_id}><strong>{new Date(r.created_at).toLocaleString("es-MX",{timeZone:"UTC"})} UTC</strong><p>{roleLabels[r.actor_role]} · {r.actor_user_id}</p><p>Registro: {r.supervision_id}</p><p>{(Object.keys(items) as Item[]).some(k=>r[k]==="issue")?"Con observaciones":(Object.keys(items) as Item[]).some(k=>r[k]==="not_checked")?"Revisión parcial":"Conforme"}</p><dl>{(Object.keys(items) as Item[]).map(k=><div key={k}><dt>{items[k]}</dt><dd>{statuses[r[k]]}</dd></div>)}</dl>{(["owner","admin"].includes(selected.role)||r.actor_user_id===user.id)&&(Object.keys(items) as Item[]).some(k=>r[k]==="issue")&&<Link className="nav-link" href={"/account/supervisions/findings?site="+site.id+"&report="+r.supervision_id}>Registrar hallazgo</Link>}</article>)}</div>{!rows.length&&<p className="muted">Sin supervisiones registradas en esta página.</p>}<nav className="section-nav">{after&&<Link className="nav-link" href={base}>Primera página</Link>}{rows.length===100&&<Link className="nav-link" href={base+"&after="+rows[99].supervision_id}>Siguiente página</Link>}</nav></section></>:<p>Sin instalaciones disponibles.</p>}
 </AdminShell>;
}
