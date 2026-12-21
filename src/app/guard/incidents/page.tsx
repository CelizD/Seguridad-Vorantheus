import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {canWriteLogbook} from "../../../logbook.mjs";
import {instructionPage} from "../../../instructions.mjs";
import {INCIDENT_CATEGORIES,INCIDENT_SEVERITIES,TITLE_LIMIT,DESCRIPTION_LIMIT} from "../../../incidents.mjs";
import type {ShiftOption} from "../logbook/shared";
import {IncidentCard,type IncidentRow} from "./shared";
import {reportIncident} from "./actions";
export const dynamic="force-dynamic";
export const metadata={title:"Mis incidentes | Seguridad Vorantheus",manifest:"/guard-assets/manifest.webmanifest"};
const messages:Record<string,string>={saved:"Reporte confirmado.",closed:"El turno ya no está abierto.",invalid:"Revisa los campos.",selection:"Cambió la empresa seleccionada.",failed:"No se pudo confirmar el reporte. Consulta el historial antes de repetirlo."};
export default async function Page({searchParams}:{searchParams:Promise<{page?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {supabase,selected}=await loadContext();
 if(!selected||!canWriteLogbook(selected.role))redirect("/account?status=forbidden");
 const query=await searchParams,page=instructionPage(query.page);
 const [options,history]=await Promise.all([supabase.rpc("list_logbook_shift_options",{p_org:selected.id}),supabase.rpc("list_incidents",{p_org:selected.id,p_site:null,p_own:true,p_state:"all",p_offset:(page-1)*20})]);
 if(options.error||history.error)throw Error("Could not load incidents");
 const shifts=(options.data??[]) as ShiftOption[],rows=(history.data??[]) as IncidentRow[];
 return <main className="guard-shell"><header className="guard-header"><div className="brand"><span className="brand-mark">V</span>Seguridad Vorantheus</div><Link href="/guard" className="guard-link" prefetch={false}>Operación</Link></header><div className="guard-main">
 <h1>Mis incidentes</h1><p className="muted">{selected.name} · Requiere conexión</p><p className="hint">Este registro no envía alertas automáticas ni sustituye los protocolos de emergencia.</p>
 {query.status&&Object.hasOwn(messages,query.status)&&<p role="status" className="notice">{messages[query.status]}</p>}
 <section className="card"><h2>Nuevo incidente</h2>{shifts.length?<form className="form" action={reportIncident}>
 <input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="request" value={randomUUID()}/>
 <label>Turno<select name="shift" required>{shifts.map(s=><option key={s.shift_id} value={s.shift_id}>{s.site_name} · {s.post_name}</option>)}</select></label>
 <label>Categoría<select name="category">{Object.entries(INCIDENT_CATEGORIES).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label>
 <label>Prioridad<select name="severity">{Object.entries(INCIDENT_SEVERITIES).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label>
 <label>Título<input name="title" required maxLength={TITLE_LIMIT}/></label><label>Descripción<textarea name="description" rows={5} required maxLength={DESCRIPTION_LIMIT}/></label><p className="hint">Registra hechos observados, sin documentos personales, contraseñas ni información sensible innecesaria.</p><button>Registrar incidente</button></form>:<p>No tienes un turno abierto con entrada confirmada.</p>}</section>
 <h2>Mis reportes</h2>{!rows.length?<p>No hay reportes en esta página.</p>:rows.slice(0,20).map(row=><IncidentCard key={row.incident_id} row={row}/>)}
 <nav className="instruction-pagination" aria-label="Paginación">{page>1&&<Link href={"/guard/incidents?page="+(page-1)} prefetch={false}>Anterior</Link>}{rows.length>20&&page<5000&&<Link href={"/guard/incidents?page="+(page+1)} prefetch={false}>Siguiente</Link>}</nav></div></main>;
}
