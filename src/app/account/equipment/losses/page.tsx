import Link from "next/link";
import {randomUUID} from "node:crypto";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {AdminShell} from "../../../components/admin-shell";
import {reportLoss,recoverEquipment} from "./actions";
export const dynamic="force-dynamic";
type Asset={asset_id:string;site_id:string;asset_code:string;name:string;retired:boolean};
type Loss={loss_id:string;kind:string;reported_at:string;recovered_at:string|null;recovered_condition:string|null};
const conditions:Record<string,string>={good:"Bueno",worn:"Desgastado",damaged:"Dañado"};
const kinds:Record<string,string>={missing:"Extravío",suspected_theft:"Posible robo (sin confirmar)"};
const messages:Record<string,string>={reported:"Reporte registrado. Operaciones bloqueadas.",recovered:"Recuperación registrada. Revisa custodia y mantenimiento pendientes.",unavailable:"Equipo dado de baja o con reporte abierto.",failed:"No se pudo completar.",invalid:"Revisa los campos.",selection:"Cambió la empresa seleccionada."};
const stamp=(s:string)=>new Intl.DateTimeFormat("es-MX",{dateStyle:"medium",timeStyle:"short",timeZone:"UTC"}).format(new Date(s))+" UTC";
export default async function LossPage({searchParams}:{searchParams:Promise<{asset?:string;before?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext();
 if(!selected||!["owner","admin","supervisor"].includes(selected.role))redirect("/account?status=forbidden");
 const org=selected.id,manager=["owner","admin"].includes(selected.role),q=await searchParams;
 if(!isUuid(q.asset))redirect("/account/equipment");
 const path="/account/equipment/losses?asset="+q.asset,before=isUuid(q.before)?q.before:null;
 const [a,s,h]=await Promise.all([supabase.rpc("get_equipment_asset",{p_org:org,p_asset:q.asset}),supabase.rpc("get_equipment_loss",{p_org:org,p_asset:q.asset}),supabase.rpc("list_equipment_losses",{p_org:org,p_asset:q.asset,p_before:before})]);
 if([a,s,h].some(r=>r.error?.code==="42501"))redirect("/account?status=forbidden");
 if(h.error?.code==="22023")redirect(path);
 if(a.error||s.error||h.error)throw Error("Could not load equipment losses");
 const asset:Asset|undefined=a.data?.[0],active:{loss_id:string;kind:string;reported_at:string}|undefined=s.data?.[0],rows:Loss[]=h.data??[];
 if(!asset)redirect("/account/equipment");
 return <AdminShell title="Extravíos y recuperación" description={selected.name} email={user.email??""} back={"/account/equipment?site="+asset.site_id}>
 <nav className="section-nav"><Link className="nav-link" href={"/account/equipment/custody?asset="+asset.asset_id}>Custodia</Link><Link className="nav-link" href={"/account/equipment/maintenance?asset="+asset.asset_id}>Mantenimiento</Link></nav>
 <section className="card"><h2>{asset.asset_code} · {asset.name}</h2><p><strong>{asset.retired?"Baja definitiva":active?"Reporte abierto · Equipo no localizado":"Sin reporte abierto"}</strong></p>{active&&<p>{kinds[active.kind]} · {stamp(active.reported_at)}</p>}<p className="muted">Un reporte no determina responsabilidad individual ni confirma un delito. No cancela la custodia o mantenimiento existentes.</p></section>
 {typeof q.status==="string"&&Object.hasOwn(messages,q.status)&&<p className="notice" role="status">{messages[q.status]}</p>}
 {manager&&!asset.retired&&!active&&<section className="card"><h2>Reportar equipo no localizado</h2><form className="form" action={reportLoss}><input type="hidden" name="organization" value={org}/><input type="hidden" name="asset" value={asset.asset_id}/><input type="hidden" name="request" value={randomUUID()}/><label>Tipo de reporte<select name="kind" required defaultValue=""><option value="">Seleccionar</option>{Object.entries(kinds).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label><button>Registrar reporte</button></form></section>}
 {manager&&active&&<section className="card"><h2>Registrar recuperación</h2><form className="form" action={recoverEquipment}><input type="hidden" name="organization" value={org}/><input type="hidden" name="asset" value={asset.asset_id}/><input type="hidden" name="loss" value={active.loss_id}/><label>Condición física observada<select name="condition" required defaultValue=""><option value="">Seleccionar</option>{Object.entries(conditions).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label><label><input type="checkbox" name="confirmed" value="yes" required/> Confirmo haber verificado físicamente la recuperación</label><button>Registrar recuperación</button></form></section>}
 <section className="card"><h2>Historial de reportes</h2><div className="shift-grid">{rows.map(r=><article className="shift-card" key={r.loss_id}><strong>{kinds[r.kind]}</strong><p>Reporte: {stamp(r.reported_at)}</p><p>{r.recovered_at?"Recuperación: "+stamp(r.recovered_at)+" · "+conditions[r.recovered_condition??""]:"Pendiente de recuperación"}</p></article>)}</div>{!rows.length&&<p>Sin reportes registrados.</p>}<nav className="section-nav">{before&&<Link className="nav-link" href={path}>Primera página</Link>}{rows.length===100&&<Link className="nav-link" href={path+"&before="+rows[99].loss_id}>Siguiente página</Link>}</nav></section>
 </AdminShell>;
}
