import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {AdminShell} from "../../components/admin-shell";
import {VEHICLE_TYPES,VEHICLE_USAGES,vehicleState} from "../../../vehicles.mjs";
import {registerVehicle,retireVehicle} from "./actions";
export const dynamic="force-dynamic";
type Vehicle={vehicle_id:string;vehicle_code:string;plate:string;country_code:string;region_code:string;vehicle_type:string;usage_type:string;created_at:string;retired_at:string|null};
const messages:Record<string,string>={saved:"Vehículo registrado.",retired:"Baja definitiva registrada. Se conserva el historial.",duplicate:"El código o matrícula de esa jurisdicción ya está reservado, o la solicitud tiene datos diferentes.",present:"El vehículo está presente. Registra su salida antes de darlo de baja.",invalid:"Revisa los campos.",failed:"No se confirmó la operación. Consulta el catálogo antes de reintentar.",selection:"Cambió la empresa seleccionada."};
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;state?:string;type?:string;usage?:string;after?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext(),q=await searchParams;
 if(!selected||!["owner","admin","supervisor"].includes(selected.role))redirect("/account?status=forbidden");
 const org=selected.id,manager=selected.role!=="supervisor";
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",org).eq("module_key","vehicles").maybeSingle();
 if(m.error)throw Error("Could not verify vehicle module");if(!m.data?.enabled)redirect("/account?status=forbidden");
 const sites=await supabase.from("sites").select("id,name").eq("organization_id",org).order("name").order("id");if(sites.error)throw Error("Could not read sites");
 const site=q.site===undefined?sites.data?.[0]:sites.data?.find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 const state=vehicleState(q.state??"active"),type=q.type??"",usage=q.usage??"",after=q.after??null;
 const valid=state!==null&&(type===""||Object.hasOwn(VEHICLE_TYPES,type))&&(usage===""||Object.hasOwn(VEHICLE_USAGES,usage))&&(after===null||/^[A-Z0-9-]{1,32}$/.test(after));
 let rows:Vehicle[]=[];
 if(site&&valid){const r=await supabase.rpc("list_vehicles",{p_org:org,p_site:site.id,p_after:after,p_state:state,p_type:type||null,p_usage:usage||null});
 if(r.error?.code==="42501")redirect("/account?status=forbidden");if(r.error)throw Error("Could not load vehicles");rows=r.data??[];}
 const base="/account/vehicles?"+new URLSearchParams({site:site?.id??"",state:state??"active",type,usage});
 return <AdminShell title="Catálogo de vehículos" description={selected.name} email={user.email??""}>
 <nav className="section-nav"><Link className="nav-link" href={"/account/vehicles/reports"+(site?"?site="+site.id:"")}>Seguimiento e historial</Link></nav>
 {typeof q.status==="string"&&Object.hasOwn(messages,q.status)&&<p className="notice" role="status">{messages[q.status]}</p>}
 {site?<><section className="card"><form method="get" className="shift-filters"><label>Instalación<select name="site" defaultValue={site.id}>{(sites.data??[]).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label>
 <label>Estado<select name="state" defaultValue={state??"active"}><option value="active">Activos</option><option value="retired">Bajas</option><option value="all">Todos</option></select></label>
 <label>Tipo<select name="type" defaultValue={type}><option value="">Todos</option>{Object.entries(VEHICLE_TYPES).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label>
 <label>Uso<select name="usage" defaultValue={usage}><option value="">Todos</option>{Object.entries(VEHICLE_USAGES).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label><button>Consultar</button></form></section>
 {manager&&<section className="card"><h2>Registrar vehículo en {site.name}</h2><form action={registerVehicle} className="form"><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="request" value={randomUUID()}/>
 <label>Código interno<input name="code" required maxLength={32} placeholder="VEH-001"/></label><label>Matrícula<input name="plate" required maxLength={24} autoComplete="off" spellCheck={false} placeholder="ABC-123"/></label>
 <label>País (código de dos letras)<input name="country" required maxLength={2} defaultValue="MX"/></label><label>Región emisora (clave)<input name="region" required maxLength={12} placeholder="BC" autoComplete="off"/></label>
 <label>Tipo<select name="type" defaultValue="" required><option value="" disabled>Seleccionar</option>{Object.entries(VEHICLE_TYPES).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label>
 <label>Uso<select name="usage" defaultValue="" required><option value="" disabled>Seleccionar</option>{Object.entries(VEHICLE_USAGES).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label>
 <p className="hint">La matrícula se guarda sin espacios ni guiones. Usa una clave de región coherente. No captures identidad del conductor; el registro no autoriza el ingreso.</p><button>Registrar vehículo</button></form></section>}
 {!valid?<p role="alert" className="notice">Filtros inválidos.</p>:<section className="card"><h2>Vehículos de {site.name}</h2>{!rows.length?<p>Sin vehículos para esta consulta.</p>:<div className="shift-grid">{rows.slice(0,50).map(v=><article className="shift-card" key={v.vehicle_id}><strong>{v.vehicle_code} · {v.plate}</strong><p>{v.country_code} / {v.region_code} · {VEHICLE_TYPES[v.vehicle_type]} · {VEHICLE_USAGES[v.usage_type]}</p><p>{v.retired_at?"Baja definitiva":"Activo en catálogo"}</p>{manager&&!v.retired_at&&<form className="form" action={retireVehicle}><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="vehicle" value={v.vehicle_id}/><label><input type="checkbox" name="confirm" value="yes" required/>Confirmo la baja definitiva</label><button className="secondary">Dar de baja</button></form>}</article>)}</div>}
 <nav className="section-nav" aria-label="Paginación">{after&&<Link href={base}>Primera página</Link>}{rows.length>50&&<Link href={base+"&after="+encodeURIComponent(rows[49].vehicle_code)}>Siguiente página</Link>}</nav></section>}
 </>:<p>No hay instalaciones disponibles.</p>}</AdminShell>;
}
