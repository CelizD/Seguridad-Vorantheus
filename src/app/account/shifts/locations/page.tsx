import Link from "next/link";
import { redirect } from "next/navigation";
import { authConfig } from "../../../../lib/config";
import { loadContext } from "../../../../lib/context";
import { canManageShifts } from "../../../../attendance.mjs";
import { AdminShell } from "../../../components/admin-shell";
import { saveLocation } from "../actions";
export const dynamic="force-dynamic";
type Location={site_id:string;latitude:number;longitude:number;radius_m:number};
const messages:Record<string,string>={saved:"Regla actualizada para nuevos turnos.",failed:"No fue posible guardar la ubicación.",invalid:"Revisa latitud, longitud y radio (25–2,000 m).",selection:"Cambió la empresa seleccionada."};
export default async function LocationsPage({searchParams}:{searchParams:Promise<{status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {supabase,user,selected}=await loadContext();
 if(!selected||!canManageShifts(selected.role))redirect("/account?status=forbidden");
 const org=selected.id,[sites,result]=await Promise.all([supabase.from("sites").select("id,name").eq("organization_id",org).order("name"),supabase.rpc("list_attendance_locations",{p_org:org})]);
 if(sites.error||result.error)throw new Error("Could not load attendance locations");
 const map=new Map((result.data as Location[]??[]).map(x=>[x.site_id,x]));
 const {status}=await searchParams;
 return <AdminShell title="Ubicación de asistencia" description={selected.name} email={user.email??""}>
  <nav className="section-nav"><Link className="nav-link" href="/account/shifts" prefetch={false}>Volver a turnos</Link></nav>
  <p className="muted">Configura un punto de referencia GPS y un radio por instalación. No es seguimiento continuo: se compara la posición solo al registrar entrada y salida. Los turnos ya programados conservan su regla original.</p>
  {typeof status==="string"&&Object.hasOwn(messages,status)&&<p className="notice" role="status">{messages[status]}</p>}
  <div className="personnel-grid">{(sites.data??[]).map(s=>{const current=map.get(s.id);return <section className="card personnel-item" key={s.id}>
   <div className="split-title"><h2>{s.name}</h2><span className={"state-pill "+(current?"positive":"neutral")}>{current?"Configurada":"Sin regla"}</span></div>
   <form className="form" action={saveLocation}><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={s.id}/>
    <label>Latitud<input type="number" name="latitude" min={-90} max={90} step="any" required defaultValue={current?.latitude}/></label>
    <label>Longitud<input type="number" name="longitude" min={-180} max={180} step="any" required defaultValue={current?.longitude}/></label>
    <label>Radio en metros<input type="number" name="radius" min={25} max={2000} required defaultValue={current?.radius_m??100}/></label>
    <button>Guardar regla</button>
   </form>
   {current&&<form action={saveLocation}><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={s.id}/><input type="hidden" name="remove" value="true"/><button className="secondary">Quitar regla para nuevos turnos</button></form>}
  </section>;})}</div>
  {!sites.data?.length&&<section className="card"><p>Primero crea una instalación desde Configuración empresarial.</p></section>}
 </AdminShell>;
}
