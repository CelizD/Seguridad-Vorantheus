import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {SHIFT_ZONES} from "../../../../attendance.mjs";
import {VISITOR_PURPOSES,VISITOR_NAME_LIMIT,preregistrationState} from "../../../../visitors.mjs";
import {AdminShell} from "../../../components/admin-shell";
import {createPreregistration,cancelPreregistration} from "./actions";
export const dynamic="force-dynamic";
type Row={preregistration_id:string;visitor_name:string;purpose:string;post_name:string;starts_at:string;ends_at:string;time_zone:string;state:string;created_at:string;cancelled_at:string|null};
const states:Record<string,string>={all:"Todas",planned:"Programada",active:"En ventana",expired:"Vencida",cancelled:"Cancelada",arrived:"Llegada registrada"};
const messages:Record<string,string>={created:"Prerregistro creado. No autoriza el ingreso.",cancelled:"Prerregistro cancelado; se conserva el historial.",invalid:"Revisa los datos y la ventana de llegada.",conflict:"El identificador se utilizó con datos diferentes.",unavailable:"La ventana ya venció.",failed:"No se pudo confirmar. Consulta el historial antes de reintentar.",selection:"Cambió la empresa seleccionada."};
const format=(v:string,z:string)=>new Date(v).toLocaleString("es-MX",{timeZone:z,dateStyle:"short",timeStyle:"short"});
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;state?:string;after?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext(),q=await searchParams;
 if(!selected||!["owner","admin","supervisor"].includes(selected.role))redirect("/account?status=forbidden");
 const org=selected.id,manager=selected.role!=="supervisor",state=preregistrationState(q.state),after=isUuid(q.after)?q.after:null;
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",org).eq("module_key","preregistration").maybeSingle();
 if(m.error)throw Error("Could not verify preregistration module");if(!m.data?.enabled)redirect("/account?status=forbidden");
 const sites=await supabase.from("sites").select("id,name").eq("organization_id",org).order("name").order("id");if(sites.error)throw Error("Could not load sites");
 const site=q.site===undefined?sites.data?.[0]:sites.data?.find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 let rows:Row[]=[],posts:{id:string;name:string}[]=[];
 if(site){
  const r=await supabase.rpc("list_visitor_preregistrations",{p_org:org,p_site:site.id,p_state:state,p_after:after});
  if(r.error?.code==="42501")redirect("/account?status=forbidden");
  if(r.error?.code==="22023")redirect("/account/visitors/preregistration?site="+site.id);
  if(r.error)throw Error("Could not load preregistrations");rows=r.data??[];
  if(manager){const p=await supabase.from("posts").select("id,name").eq("organization_id",org).eq("site_id",site.id).order("name").order("id");if(p.error)throw Error("Could not load posts");posts=p.data??[];}
 }
 const base="/account/visitors/preregistration?"+new URLSearchParams({site:site?.id??"",state});
 return <AdminShell title="Prerregistro de visitantes" description={selected.name} email={user.email??""}>
 <nav className="section-nav"><Link className="nav-link" href={"/account/visitors"+(site?"?site="+site.id:"")}>Historial de ingresos</Link><Link className="nav-link" href={"/account/visitors/preregistration/reports"+(site?"?site="+site.id:"")}>Seguimiento y reportes</Link></nav>
 {q.status&&Object.hasOwn(messages,q.status)&&<p role="status" className="notice">{messages[q.status]}</p>}
 {site?<><section className="card"><form className="shift-filters" method="get"><label>Instalación<select name="site" defaultValue={site.id}>{(sites.data??[]).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><label>Estado<select name="state" defaultValue={state}>{Object.entries(states).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label><button>Consultar</button></form></section>
 {manager&&<section className="card"><h2>Programar visitante</h2>{posts.length?<form action={createPreregistration} className="form"><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="request" value={randomUUID()}/>
 <label>Puesto de acceso<select name="post" required defaultValue=""><option value="" disabled>Seleccionar puesto</option>{posts.map(p=><option key={p.id} value={p.id}>{p.name}</option>)}</select></label>
 <label>Nombre declarado<input name="name" maxLength={VISITOR_NAME_LIMIT} required/></label><label>Motivo<select name="purpose">{Object.entries(VISITOR_PURPOSES).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label>
 <label>Inicio de ventana<input type="datetime-local" name="start" required/></label><label>Fin de ventana<input type="datetime-local" name="end" required/></label><label>Zona horaria<select name="zone" defaultValue="America/Tijuana">{SHIFT_ZONES.map(z=><option key={z} value={z}>{z}</option>)}</select></label>
 <p className="hint">Ventana máxima de 24 horas, hasta 90 días de anticipación. No captures identificaciones, teléfonos ni fotografías. Programar no autoriza el ingreso.</p><button>Crear prerregistro</button></form>:<p>Configura un puesto de acceso en esta instalación.</p>}</section>}
 <section className="card"><h2>Visitas programadas</h2>{!rows.length&&<p>No hay prerregistros en esta página.</p>}{rows.map(r=><article className="shift-card" key={r.preregistration_id}><strong>{r.visitor_name}</strong><Link className="nav-link" href={"/account/visitors/preregistration/invitations?"+new URLSearchParams({site:site.id,id:r.preregistration_id})}>Invitaciones</Link><p>{r.post_name} · {VISITOR_PURPOSES[r.purpose]} · {states[r.state]}</p><p>{format(r.starts_at,r.time_zone)} – {format(r.ends_at,r.time_zone)} · {r.time_zone}</p>{manager&&["planned","active"].includes(r.state)&&<form className="form" action={cancelPreregistration}><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="preregistration" value={r.preregistration_id}/><label><input type="checkbox" name="confirm" value="yes" required/> Confirmo cancelar la visita programada</label><button className="secondary">Cancelar</button></form>}</article>)}
 <nav className="section-nav">{after&&<Link href={base}>Primera página</Link>}{rows.length===100&&<Link href={base+"&after="+rows[99].preregistration_id}>Siguiente página</Link>}</nav></section></>:<p>No hay instalaciones disponibles.</p>}</AdminShell>;
}
