import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {canWriteLogbook} from "../../../logbook.mjs";
import {instructionPage} from "../../../instructions.mjs";
import {VEHICLE_TYPES,VEHICLE_USAGES} from "../../../vehicles.mjs";
import type {ShiftOption} from "../logbook/shared";
import {registerExit} from "./actions";
import {VehicleAccess} from "./access";
export const dynamic="force-dynamic";
export const metadata={title:"Movimientos de vehículos | Seguridad Vorantheus",manifest:"/guard-assets/manifest.webmanifest"};
type Movement={movement_id:string;plate:string;country_code:string;region_code:string;vehicle_type:string;usage_type:string;entered_at:string;visitor_visit_id:string|null;access_validation:string};
type Visitor={visit_id:string;visitor_name:string};
const messages:Record<string,string>={saved:"Movimiento confirmado.",unavailable:"El vehículo o movimiento no está disponible para este turno. Verifica el catálogo y el puesto antes de reintentar.",invalid:"Revisa los datos y la confirmación.",forbidden:"El turno o tus permisos ya no están disponibles.",selection:"Cambió la empresa seleccionada.",failed:"No se pudo confirmar. Revisa los vehículos presentes antes de reintentar."};
export default async function Page({searchParams}:{searchParams:Promise<{shift?:string;page?:string;visitorPage?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {supabase,selected}=await loadContext(),q=await searchParams;
 if(!selected||!canWriteLogbook(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","vehicles").maybeSingle();
 if(m.error)throw Error("Could not verify vehicle module");if(!m.data?.enabled)redirect("/account?status=forbidden");
 const result=await supabase.rpc("list_logbook_shift_options",{p_org:selected.id});
 if(result.error)throw Error("Could not load shifts");
 const shifts=(result.data??[]) as ShiftOption[],shift=q.shift===undefined?shifts[0]:shifts.find(s=>s.shift_id===q.shift),page=instructionPage(q.page),visitorPage=instructionPage(q.visitorPage);
 let rows:Movement[]=[],visitors:Visitor[]=[];
 if(shift){const r=await supabase.rpc("list_shift_vehicle_links",{p_org:selected.id,p_shift:shift.shift_id,p_offset:(page-1)*20});
 if(r.error?.code==="42501")redirect("/guard");if(r.error)throw Error("Could not load vehicle presence");rows=r.data??[];
 const v=await supabase.rpc("list_visitors_on_shift",{p_org:selected.id,p_shift:shift.shift_id,p_offset:(visitorPage-1)*20});if(v.error?.code==="42501")redirect("/guard");if(v.error)throw Error("Could not load visitor candidates");visitors=v.data??[];}
 const href=(n:number)=>"/guard/vehicles?"+new URLSearchParams({shift:shift?.shift_id??"",page:String(n),visitorPage:String(visitorPage)});
 const visitorHref=(n:number)=>"/guard/vehicles?"+new URLSearchParams({shift:shift?.shift_id??"",page:String(page),visitorPage:String(n)});
 return <main className="guard-shell"><header className="guard-header"><div className="brand"><span className="brand-mark">V</span>Seguridad Vorantheus</div><Link href="/guard" className="guard-link" prefetch={false}>Operación</Link></header><div className="guard-main"><h1>Control de vehículos</h1><p className="muted">{selected.name} · Requiere conexión</p>
 {typeof q.status==="string"&&Object.hasOwn(messages,q.status)&&<p role="status" className="notice">{messages[q.status]}</p>}
 {shifts.length>0&&<section className="card"><form method="get" className="form"><label>Turno<select name="shift" defaultValue={shift?.shift_id??""} required><option value="" disabled>Seleccionar</option>{shifts.map(s=><option key={s.shift_id} value={s.shift_id}>{s.site_name} · {s.post_name}</option>)}</select></label><button>Consultar puesto</button></form></section>}
 {!shift?<section className="card"><p>{shifts.length?"Selecciona un turno disponible.":"No tienes turno abierto con entrada confirmada."}</p></section>:<>
 <VehicleAccess key={selected.id+":"+shift.shift_id+":"+visitorPage} organization={selected.id} shift={shift.shift_id} visitors={visitors.slice(0,20)}/>
 <nav className="instruction-pagination" aria-label="Páginas de visitas para vincular">{visitorPage>1&&<Link href={visitorHref(visitorPage-1)} prefetch={false}>Visitas anteriores</Link>}{visitors.length>20&&visitorPage<5000&&<Link href={visitorHref(visitorPage+1)} prefetch={false}>Más visitas presentes</Link>}</nav>
 <h2>Vehículos presentes en este puesto</h2>{!rows.length?<p className="muted">No hay vehículos presentes en esta página.</p>:rows.slice(0,20).map(v=><article className="card instruction-card" key={v.movement_id}><h3>{v.plate} · {v.country_code}/{v.region_code}</h3><p>{VEHICLE_TYPES[v.vehicle_type]} · {VEHICLE_USAGES[v.usage_type]}</p><p>{v.access_validation==="visitor_confirmed"?"Vinculada a visita":v.access_validation==="legacy_recorded"?"Registro anterior a validación":"Validación de catálogo"}</p><small>Entrada: {new Date(v.entered_at).toISOString().replace("T"," ").slice(0,16)} UTC</small>
 <form action={registerExit} className="form"><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="shift" value={shift.shift_id}/><input type="hidden" name="movement" value={v.movement_id}/><input type="hidden" name="request" value={randomUUID()}/><label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Confirmo que el vehículo salió.</label><button className="secondary">Registrar salida</button></form></article>)}
 <nav className="instruction-pagination" aria-label="Páginas de vehículos">{page>1&&<Link href={href(page-1)} prefetch={false}>Anterior</Link>}{rows.length>20&&page<5000&&<Link href={href(page+1)} prefetch={false}>Siguiente</Link>}</nav>
 </>}</div></main>;
}
