import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {canWriteLogbook,LOGBOOK_CATEGORIES,LOGBOOK_LIMIT} from "../../../logbook.mjs";
import {instructionPage} from "../../../instructions.mjs";
import {appendLogbook} from "./actions";
import {LogbookRows,type LogbookRow,type ShiftOption} from "./shared";
export const dynamic="force-dynamic";
export const metadata={title:"Mi bitácora | Seguridad Vorantheus",manifest:"/guard-assets/manifest.webmanifest"};
const messages:Record<string,string>={saved:"Registro guardado.",closed:"El turno ya no está abierto.",invalid:"Revisa los campos del registro.",selection:"Cambió la empresa seleccionada.",failed:"No se pudo confirmar el registro. Consulta el historial antes de reintentar."};
export default async function Page({searchParams}:{searchParams:Promise<{page?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {supabase,selected}=await loadContext();
 if(!selected||!canWriteLogbook(selected.role))redirect("/account?status=forbidden");
 const query=await searchParams,page=instructionPage(query.page);
 const [options,history]=await Promise.all([supabase.rpc("list_logbook_shift_options",{p_org:selected.id}),supabase.rpc("list_logbook_entries",{p_org:selected.id,p_site:null,p_own:true,p_offset:(page-1)*20})]);
 if(options.error||history.error)throw Error("Could not load logbook");
 const shifts=(options.data??[]) as ShiftOption[],rows=(history.data??[]) as LogbookRow[];
 return <main className="guard-shell"><header className="guard-header"><div className="brand"><span className="brand-mark">V</span>Seguridad Vorantheus</div><Link href="/guard" className="guard-link" prefetch={false}>Operación</Link></header><div className="guard-main">
 <h1>Mi bitácora</h1><p className="muted">{selected.name} · Requiere conexión</p>
 {query.status&&Object.hasOwn(messages,query.status)&&<p role="status" className="notice">{messages[query.status]}</p>}
 <section className="card"><h2>Nuevo registro</h2>{shifts.length?<form className="form" action={appendLogbook}>
 <input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="request" value={randomUUID()}/>
 <label>Turno<select name="shift" required>{shifts.map(s=><option key={s.shift_id} value={s.shift_id}>{s.site_name} · {s.post_name}</option>)}</select></label>
 <label>Categoría<select name="category">{Object.entries(LOGBOOK_CATEGORIES).map(([key,label])=><option key={key} value={key}>{label}</option>)}</select></label>
 <label>Descripción<textarea name="body" required maxLength={LOGBOOK_LIMIT} rows={5}/></label><p className="hint">El registro no puede modificarse. Evita datos sensibles, contraseñas y documentos personales.</p><button>Guardar registro</button></form>:<p className="muted">No tienes un turno abierto con entrada confirmada.</p>}</section>
 <h2>Mis registros</h2><LogbookRows rows={rows.slice(0,20)} page={page} more={rows.length>20} href={n=>"/guard/logbook?page="+n}/></div></main>;
}
