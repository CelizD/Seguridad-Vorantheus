import Link from "next/link";
import {randomUUID} from "node:crypto";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {AdminShell} from "../../../components/admin-shell";
import {issueEquipment,returnEquipment} from "./actions";
export const dynamic="force-dynamic";
type Asset={asset_id:string;site_id:string;asset_code:string;name:string;retired:boolean;current_custody_id:string|null;holder_kind:string|null;holder_label:string|null;last_condition:string|null};
type Movement={custody_id:string;holder_kind:string;holder_label:string;issued_at:string;issued_condition:string;returned_at:string|null;returned_condition:string|null};
const conditions:Record<string,string>={good:"Bueno",worn:"Desgastado",damaged:"Dañado"};
const holder=(kind:string|null,label:string|null)=>kind==="guard"?"Guardia: "+label:kind==="post"?"Puesto: "+label:"Sin custodia abierta";
const messages:Record<string,string>={issued:"Entrega registrada.",returned:"Devolución registrada.",unavailable:"Equipo con custodia, mantenimiento, daño registrado o baja.",failed:"No se pudo completar. Revisa permisos y estado actual.",invalid:"Revisa los campos.",selection:"Cambió la empresa seleccionada."};
function Condition({allowDamaged=true}:{allowDamaged?:boolean}){return <label>Estado físico observado<select name="condition" required defaultValue=""><option value="">Seleccionar</option>{Object.entries(conditions).filter(([key])=>allowDamaged||key!=="damaged").map(([key,label])=><option key={key} value={key}>{label}</option>)}</select></label>;}
function stamp(s:string){return new Intl.DateTimeFormat("es-MX",{dateStyle:"medium",timeStyle:"short",timeZone:"UTC"}).format(new Date(s))+" UTC";}
export default async function CustodyPage({searchParams}:{searchParams:Promise<{asset?:string;before?:string;search?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext();
 if(!selected||!["owner","admin","supervisor"].includes(selected.role))redirect("/account?status=forbidden");
 const q=await searchParams;
 if(!isUuid(q.asset))redirect("/account/equipment");
 const org=selected.id,manager=["owner","admin"].includes(selected.role);
 const result=await supabase.rpc("get_equipment_asset",{p_org:org,p_asset:q.asset});
 if(result.error){if(result.error.code==="42501")redirect("/account?status=forbidden");throw Error("Could not load equipment");}
 const asset:Asset|undefined=result.data?.[0];
 if(!asset)redirect("/account/equipment");
 const before=isUuid(q.before)?q.before:null;
 const history=await supabase.rpc("list_equipment_custodies",{p_org:org,p_asset:asset.asset_id,p_before:before});
 if(history.error){if(history.error.code==="42501")redirect("/account?status=forbidden");if(history.error.code==="22023")redirect("/account/equipment/custody?asset="+asset.asset_id);throw Error("Could not load history");}
 const rows:Movement[]=history.data??[];
 const maintenance=await supabase.rpc("get_equipment_maintenance",{p_org:org,p_asset:asset.asset_id});
 if(maintenance.error){if(maintenance.error.code==="42501")redirect("/account?status=forbidden");throw Error("Could not load availability");}
 const availability:string|undefined=maintenance.data?.[0]?.availability;
 const canIssue=manager&&!asset.retired&&!asset.current_custody_id&&availability==="available";
 const search=typeof q.search==="string"?q.search.trim().slice(0,80):"";
 let guards:{user_id:string;display_name:string;employee_number:string}[]=[],posts:{id:string;name:string}[]=[];
 if(canIssue){
  const [g,p]=await Promise.all([supabase.rpc("list_equipment_guards",{p_org:org,p_site:asset.site_id,p_search:search||null}),supabase.from("posts").select("id,name").eq("organization_id",org).eq("site_id",asset.site_id).order("name").order("id")]);
  if(g.error||p.error)throw Error("Could not load custody recipients");
  guards=g.data??[];posts=p.data??[];
 }
 const path="/account/equipment/custody?asset="+asset.asset_id;
 return <AdminShell title="Custodia de equipo" description={selected.name} email={user.email??""} back={"/account/equipment?site="+asset.site_id}>
 <nav className="section-nav"><Link className="nav-link" href={"/account/equipment/maintenance?asset="+asset.asset_id}>Mantenimiento e historial</Link><Link className="nav-link" href={"/account/equipment/losses?asset="+asset.asset_id}>Extravíos y recuperación</Link></nav>
 {["maintenance","damaged"].includes(availability??"")&&<p className="notice">Entregas bloqueadas: consulta el mantenimiento del equipo.</p>}
 <section className="card"><h2>{asset.asset_code} · {asset.name}</h2><p><strong>{asset.retired?"Baja definitiva":holder(asset.holder_kind,asset.holder_label)}</strong></p><p>Último estado observado: {asset.last_condition?conditions[asset.last_condition]:"Sin registro"}</p><p className="muted">La custodia es un registro administrativo, no una certificación de entrega física, aptitud o ubicación.</p></section>
 {typeof q.status==="string"&&Object.hasOwn(messages,q.status)&&<p className="notice" role="status">{messages[q.status]}</p>}
 {canIssue&&<section className="card"><h2>Registrar entrega</h2><form method="get" className="shift-filters"><input type="hidden" name="asset" value={asset.asset_id}/><label>Buscar guardia (nombre o número)<input name="search" maxLength={80} defaultValue={search}/></label><button>Buscar</button></form><form className="form" action={issueEquipment}><input type="hidden" name="asset" value={asset.asset_id}/><input type="hidden" name="organization" value={org}/><input type="hidden" name="request" value={randomUUID()}/><label>Responsable<select name="recipient" required defaultValue=""><option value="">Seleccionar</option><optgroup label="Guardias de la instalación">{guards.map(g=><option key={g.user_id} value={"guard:"+g.user_id}>{g.display_name} · {g.employee_number}</option>)}</optgroup><optgroup label="Puestos de la instalación">{posts.map(p=><option key={p.id} value={"post:"+p.id}>{p.name}</option>)}</optgroup></select></label>{guards.length===100&&<p className="muted">Se muestran hasta 100 guardias. Usa la búsqueda para localizar otro.</p>}<Condition allowDamaged={false}/><button>Registrar entrega</button></form></section>}
 {availability==="missing"&&<p className="notice">Equipo no localizado. La custodia se conserva; registra la recuperación antes de devolverlo.</p>}
 {manager&&asset.current_custody_id&&availability!=="missing"&&<section className="card"><h2>Registrar devolución</h2><form className="form" action={returnEquipment}><input type="hidden" name="organization" value={org}/><input type="hidden" name="asset" value={asset.asset_id}/><input type="hidden" name="custody" value={asset.current_custody_id}/><Condition/><button>Registrar devolución</button></form></section>}
 <section className="card"><h2>Historial de movimientos</h2><div className="shift-grid">{rows.map(r=><article className="shift-card" key={r.custody_id}><strong>{holder(r.holder_kind,r.holder_label)}</strong><p>Entrega: {stamp(r.issued_at)} · {conditions[r.issued_condition]}</p><p>{r.returned_at?"Devolución: "+stamp(r.returned_at)+" · "+conditions[r.returned_condition??""]:"Sin devolución registrada"}</p></article>)}</div>{rows.length===0&&<p className="muted">Sin movimientos.</p>}<nav className="section-nav">{before&&<Link className="nav-link" href={path}>Primera página</Link>}{rows.length===100&&<Link className="nav-link" href={path+"&before="+rows[99].custody_id}>Siguiente página</Link>}</nav></section>
 </AdminShell>;
}
