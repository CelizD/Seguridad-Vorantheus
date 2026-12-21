import Link from "next/link";
import {randomUUID} from "node:crypto";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {AdminShell} from "../../../components/admin-shell";
import {openMaintenance,completeMaintenance} from "./actions";
export const dynamic="force-dynamic";
type Asset={asset_id:string;site_id:string;asset_code:string;name:string};
type State={maintenance_id:string|null;availability:string;last_condition:string|null};
type Maintenance={maintenance_id:string;kind:string;opened_at:string;completed_at:string|null;result_condition:string|null};
const conditions:Record<string,string>={good:"Bueno",worn:"Desgastado",damaged:"Dañado"};
const states:Record<string,string>={available:"Sin bloqueo administrativo",in_custody:"En custodia",maintenance:"En mantenimiento",damaged:"Bloqueado por daño",retired:"Baja definitiva",missing:"Equipo no localizado"};
const kinds:Record<string,string>={preventive:"Preventivo",corrective:"Correctivo"};
const messages:Record<string,string>={opened:"Mantenimiento abierto. Entregas bloqueadas.",completed:"Resultado de mantenimiento registrado.",unavailable:"El equipo está dado de baja, en custodia o en mantenimiento.",failed:"No se pudo completar la operación.",invalid:"Revisa los campos.",selection:"Cambió la empresa seleccionada."};
const stamp=(s:string)=>new Intl.DateTimeFormat("es-MX",{dateStyle:"medium",timeStyle:"short",timeZone:"UTC"}).format(new Date(s))+" UTC";
export default async function MaintenancePage({searchParams}:{searchParams:Promise<{asset?:string;before?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext();
 if(!selected||!["owner","admin","supervisor"].includes(selected.role))redirect("/account?status=forbidden");
 const org=selected.id,manager=["owner","admin"].includes(selected.role),q=await searchParams;
 if(!isUuid(q.asset))redirect("/account/equipment");
 const path="/account/equipment/maintenance?asset="+q.asset,before=isUuid(q.before)?q.before:null;
 const [a,s,h]=await Promise.all([supabase.rpc("get_equipment_asset",{p_org:org,p_asset:q.asset}),supabase.rpc("get_equipment_maintenance",{p_org:org,p_asset:q.asset}),supabase.rpc("list_equipment_maintenance",{p_org:org,p_asset:q.asset,p_before:before})]);
 if([a,s,h].some(r=>r.error?.code==="42501"))redirect("/account?status=forbidden");
 if(h.error?.code==="22023")redirect(path);
 if(a.error||s.error||h.error)throw Error("Could not load maintenance");
 const asset:Asset|undefined=a.data?.[0],state:State|undefined=s.data?.[0],rows:Maintenance[]=h.data??[];
 if(!asset||!state)redirect("/account/equipment");
 return <AdminShell title="Mantenimiento de equipo" description={selected.name} email={user.email??""} back={"/account/equipment?site="+asset.site_id}>
 <nav className="section-nav"><Link className="nav-link" href={"/account/equipment/custody?asset="+asset.asset_id}>Custodia e historial de entregas</Link><Link className="nav-link" href={"/account/equipment/losses?asset="+asset.asset_id}>Extravíos y recuperación</Link></nav>
 <section className="card"><h2>{asset.asset_code} · {asset.name}</h2><p><strong>{states[state.availability]}</strong></p><p>Última condición observada: {state.last_condition?conditions[state.last_condition]:"Sin registro"}</p><p className="muted">El estado es administrativo. Verifica físicamente el equipo antes de usarlo.</p></section>
 {typeof q.status==="string"&&Object.hasOwn(messages,q.status)&&<p className="notice" role="status">{messages[q.status]}</p>}
 {manager&&["available","damaged"].includes(state.availability)&&<section className="card"><h2>Abrir mantenimiento</h2><form className="form" action={openMaintenance}><input type="hidden" name="organization" value={org}/><input type="hidden" name="asset" value={asset.asset_id}/><input type="hidden" name="request" value={randomUUID()}/><label>Tipo<select name="kind" required defaultValue={state.availability==="damaged"?"corrective":""}><option value="">Seleccionar</option>{Object.entries(kinds).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label><button>Abrir mantenimiento</button></form></section>}
 {state.availability==="missing"&&<p className="notice">Primero registra la recuperación del equipo.</p>}
 {manager&&state.maintenance_id&&state.availability!=="missing"&&<section className="card"><h2>Registrar resultado</h2><form className="form" action={completeMaintenance}><input type="hidden" name="organization" value={org}/><input type="hidden" name="asset" value={asset.asset_id}/><input type="hidden" name="maintenance" value={state.maintenance_id}/><label>Condición observada al finalizar<select name="condition" required defaultValue=""><option value="">Seleccionar</option>{Object.entries(conditions).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label><p className="muted">Si permanece dañado, el equipo seguirá bloqueado para nuevas entregas.</p><button>Completar mantenimiento</button></form></section>}
 <section className="card"><h2>Historial de mantenimiento</h2><div className="shift-grid">{rows.map(r=><article className="shift-card" key={r.maintenance_id}><strong>{kinds[r.kind]}</strong><p>Apertura: {stamp(r.opened_at)}</p><p>{r.completed_at?"Cierre: "+stamp(r.completed_at)+" · "+conditions[r.result_condition??""]:"Abierto"}</p></article>)}</div>{!rows.length&&<p>Sin mantenimientos registrados.</p>}<nav className="section-nav">{before&&<Link className="nav-link" href={path}>Primera página</Link>}{rows.length===100&&<Link className="nav-link" href={path+"&before="+rows[99].maintenance_id}>Siguiente página</Link>}</nav></section>
 </AdminShell>;
}
