import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {AdminShell} from "../../components/admin-shell";
import {registerEquipment,retireEquipment} from "./actions";
export const dynamic="force-dynamic";
type Asset={asset_id:string;asset_code:string;name:string;category:string;retired:boolean};
const labels:Record<string,string>={radio:"Radio",flashlight:"Linterna",phone:"Teléfono",uniform:"Uniforme",protective:"Protección personal",other:"Otro"};
const messages:Record<string,string>={saved:"Equipo registrado.",retired:"Equipo dado de baja. Se conserva el historial.",duplicate:"El código ya está en uso o fue dado de baja.",invalid:"Revisa los campos.",failed:"No se pudo completar la operación.",selection:"Cambió la empresa seleccionada.",custody:"Cierra la custodia, mantenimiento o reporte de extravío antes de darlo de baja."};
export default async function EquipmentPage({searchParams}:{searchParams:Promise<{site?:string;after?:string;retired?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext();
 if(!selected||!["owner","admin","supervisor"].includes(selected.role))redirect("/account?status=forbidden");
 const org=selected.id,manager=["owner","admin"].includes(selected.role),q=await searchParams;
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",org).eq("module_key","equipment").maybeSingle();
 if(m.error)throw Error("Could not check equipment module");
 if(!m.data?.enabled)redirect("/account?status=forbidden");
 const sites=await supabase.from("sites").select("id,name").eq("organization_id",org).order("name").order("id");
 if(sites.error)throw Error("Could not load sites");
 const site=q.site===undefined?sites.data?.[0]:sites.data?.find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 const showRetired=q.retired==="1",after=typeof q.after==="string"&&/^[A-Z0-9-]{1,32}$/.test(q.after)?q.after:null;
 let rows:Asset[]=[];
 if(site){const r=await supabase.rpc("list_equipment",{p_org:org,p_site:site.id,p_after:after,p_include_retired:showRetired});if(r.error){if(r.error.code==="42501")redirect("/account?status=forbidden");throw Error("Could not load equipment");}rows=r.data??[];}
 const base="/account/equipment?site="+(site?.id??"")+(showRetired?"&retired=1":"");
 return <AdminShell title="Equipo y activos" description={selected.name} email={user.email??""}>
 {typeof q.status==="string"&&Object.hasOwn(messages,q.status)&&<p className="notice" role="status">{messages[q.status]}</p>}
 {site?<><section className="card"><form method="get" className="shift-filters"><label>Instalación<select name="site" defaultValue={site.id}>{(sites.data??[]).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><label>Estado<select name="retired" defaultValue={showRetired?"1":"0"}><option value="0">Solo activos</option><option value="1">Incluir bajas</option></select></label><button>Consultar</button></form></section>
 {manager&&<section className="card"><h2>Registrar equipo</h2><form className="form" action={registerEquipment}><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={site.id}/><label>Código interno<input name="code" required maxLength={32} pattern="[A-Za-z0-9\\-]+" placeholder="EQ-001"/></label><label>Nombre<input name="name" required maxLength={120}/></label><label>Categoría<select name="category" required defaultValue=""><option value="">Seleccionar</option>{Object.entries(labels).map(([key,label])=><option value={key} key={key}>{label}</option>)}</select></label><button>Registrar</button></form></section>}
 <section className="card"><h2>Inventario de {site.name}</h2><div className="shift-grid">{rows.map(r=><article className="shift-card" key={r.asset_id}><strong>{r.asset_code} · {r.name}</strong><p>{labels[r.category]} · {r.retired?"Baja":"Activo en catálogo"}</p><Link className="nav-link" href={"/account/equipment/custody?asset="+r.asset_id}>Custodia e historial</Link><Link className="nav-link" href={"/account/equipment/maintenance?asset="+r.asset_id}>Mantenimiento</Link><Link className="nav-link" href={"/account/equipment/losses?asset="+r.asset_id}>Extravíos</Link>{manager&&!r.retired&&<form className="form" action={retireEquipment}><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="asset" value={r.asset_id}/><label><input type="checkbox" name="confirm" value="yes" required/> Confirmo la baja definitiva del catálogo</label><button className="secondary">Dar de baja</button></form>}</article>)}</div>{!rows.length&&<p className="muted">Sin equipos en esta página.</p>}<nav className="section-nav">{after&&<Link className="nav-link" href={base}>Primera página</Link>}{rows.length===100&&<Link className="nav-link" href={base+"&after="+encodeURIComponent(rows[99].asset_code)}>Siguiente página</Link>}</nav><p className="muted">Consulta custodia e historial para conocer el registro administrativo de entregas y devoluciones.</p></section></>:<p>Sin instalaciones disponibles.</p>}
 </AdminShell>;
}
