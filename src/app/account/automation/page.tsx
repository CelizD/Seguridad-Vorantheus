import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {AdminShell} from "../../components/admin-shell";
import {canManageRules,canReadRules,validRuleCode,AUTOMATION_EVENTS,AUTOMATION_ACTIONS} from "../../../automation.mjs";
import {EvaluationForm} from "./evaluation-form";
import {createRule,archiveRule} from "./actions";
export const dynamic="force-dynamic";
type Site={id:string;name:string};
type Rule={rule_id:string;rule_code:string;event_kind:string;threshold:number;action_kind:string;mode:string;created_at:string;archived_at:string|null};
const messages:Record<string,string>={invalid:"Revisa la regla y sus límites de simulación.",duplicate:"El código ya existe o la solicitud entró en conflicto.",saved:"Borrador creado. No se ejecuta ninguna acción.",archived:"Borrador archivado.",failed:"No se confirmó la operación. Actualiza el catálogo."};
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;after?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase,user}=await loadContext(),q=await searchParams;
 if(!selected||!canReadRules(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","automation").maybeSingle();
 if(m.error||m.data?.enabled!==true)redirect("/account?status=forbidden");
 const r=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name").order("id");
 if(r.error)throw Error("Could not load sites");
 const sites:Site[]=r.data??[],site=q.site===undefined?sites[0]:sites.find(s=>s.id===q.site),after=validRuleCode(q.after)?q.after:null,manager=canManageRules(selected.role);
 let rows:Rule[]=[];
 if(site){
  const d=await supabase.rpc("list_automation_rules",{p_org:selected.id,p_site:site.id,p_after:after});
  if(d.error?.code==="42501")redirect("/account?status=forbidden");
  if(d.error)throw Error("Could not load automation rules");rows=d.data??[];
 }
 const href=(cursor?:string)=>"/account/automation?"+new URLSearchParams({site:site?.id??"",...(cursor?{after:cursor}:{})});
 return <AdminShell title="Automatización · Solo simulación" description={selected.name+" · Catálogo de borradores"} email={user.email??""}>
 <p className="notice">Evaluación manual de simulaciones. No se ejecutan acciones, no se envían comunicados ni se crean tareas.</p>
 {typeof q.status==="string"&&Object.hasOwn(messages,q.status)&&<p role="status" className="notice">{messages[q.status]}</p>}
 <section className="card"><form method="get" className="form"><label>Instalación<select name="site" defaultValue={site?.id??""} required><option value="" disabled>Seleccionar</option>{sites.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><button className="secondary">Consultar</button></form></section>
 {manager&&site&&<p><Link href={"/account/automation/history?"+new URLSearchParams({site:site.id})} prefetch={false}>Historial y métricas de simulaciones</Link></p>}
 {manager&&site&&<section className="card"><h2>Crear borrador</h2><form action={createRule} className="form"><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="request" value={randomUUID()}/>
 <label>Código interno<input name="code" required maxLength={32} pattern="[A-Za-z0-9][A-Za-z0-9\-]{0,31}" placeholder="COBERTURA-01"/></label>
 <label>Condición propuesta<select name="event" required defaultValue=""><option value="" disabled>Seleccionar</option>{Object.entries(AUTOMATION_EVENTS).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label>
 <label>Umbral (mayor o igual a)<input type="number" name="threshold" min={1} max={43200} step={1} required/></label><p className="hint">Cobertura: 1–1000 personas faltantes; formularios/mantenimiento: 1–43200 minutos desde asignación/apertura, no un vencimiento contractual.</p>
 <label>Acción simulada<select name="action" required defaultValue=""><option value="" disabled>Seleccionar</option>{Object.entries(AUTOMATION_ACTIONS).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label>
 <label className="check-label"><input type="checkbox" name="mode" value="simulation" required/>Confirmo que es sólo un borrador de simulación.</label><button>Crear borrador</button></form></section>}
 {!rows.length?<p className="muted">No hay reglas en esta página.</p>:rows.slice(0,50).map(v=><article className="card" key={v.rule_id}><h2>{v.rule_code}</h2><p>{v.archived_at?"Archivado":"Borrador"} · Simulación</p><p>{AUTOMATION_EVENTS[v.event_kind]} ≥ {v.threshold}</p><p>{AUTOMATION_ACTIONS[v.action_kind]}</p>
 {manager&&site&&<Link href={"/account/automation/results?"+new URLSearchParams({site:site.id,rule:v.rule_id})} prefetch={false}>Consultar resultados y revisión</Link>}
 {manager&&site&&!v.archived_at&&<EvaluationForm key={v.rule_id} org={selected.id} site={site.id} rule={v.rule_id} initialRequest={randomUUID()}/>}
 {manager&&site&&!v.archived_at&&<form action={archiveRule} className="form"><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="rule" value={v.rule_id}/><label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Confirmo archivar definitivamente el borrador.</label><button className="secondary">Archivar</button></form>}</article>)}
 <nav className="instruction-pagination" aria-label="Páginas de reglas">{after&&<Link href={href()} prefetch={false}>Primera página</Link>}{rows.length>50&&<Link href={href(rows[49].rule_code)} prefetch={false}>Siguiente</Link>}</nav></AdminShell>;
}
