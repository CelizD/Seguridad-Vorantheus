import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {canWriteLogbook} from "../../../logbook.mjs";
import {instructionPage} from "../../../instructions.mjs";
import {VISITOR_PURPOSES,VISITOR_NAME_LIMIT} from "../../../visitors.mjs";
import type {ShiftOption} from "../logbook/shared";
import {registerEntry,registerExit} from "./actions";
export const dynamic="force-dynamic";
export const metadata={title:"Visitantes | Seguridad Vorantheus",manifest:"/guard-assets/manifest.webmanifest"};
type Visit={visit_id:string;visitor_name:string;purpose:string;entered_at:string};
const messages:Record<string,string>={saved:"Movimiento confirmado.",closed:"El turno o la visita ya está cerrado.",invalid:"Revisa los datos.",selection:"Cambió la empresa seleccionada.",failed:"No se pudo confirmar el movimiento. Revisa la lista antes de reintentar."};
export default async function Page({searchParams}:{searchParams:Promise<{shift?:string;page?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {supabase,selected}=await loadContext();
 if(!selected||!canWriteLogbook(selected.role))redirect("/account?status=forbidden");
 const query=await searchParams,page=instructionPage(query.page);
 const prereg=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","preregistration").maybeSingle();
 const result=await supabase.rpc("list_logbook_shift_options",{p_org:selected.id});
 if(result.error)throw Error("Could not load shifts");
 const shifts=(result.data??[]) as ShiftOption[],shift=shifts.find(s=>s.shift_id===query.shift)??shifts[0];
 let rows:Visit[]=[];
 if(shift){const r=await supabase.rpc("list_visitors_on_shift",{p_org:selected.id,p_shift:shift.shift_id,p_offset:(page-1)*20});if(r.error)throw Error("Could not load visitors");rows=r.data??[];}
 const href=(n:number)=>"/guard/visitors?"+new URLSearchParams({shift:shift.shift_id,page:String(n)});
 return <main className="guard-shell"><header className="guard-header"><div className="brand"><span className="brand-mark">V</span>Seguridad Vorantheus</div><Link href="/guard" className="guard-link" prefetch={false}>Operación</Link></header><div className="guard-main"><h1>Visitantes</h1>{prereg.data?.enabled&&<Link className="guard-primary" href="/guard/visitors/invitations" prefetch={false}>Consultar invitaciones</Link>}<p className="muted">{selected.name} · Requiere conexión</p>
 {query.status&&Object.hasOwn(messages,query.status)&&<p role="status" className="notice">{messages[query.status]}</p>}
 {!shift?<section className="card"><p>No tienes turno abierto con entrada confirmada.</p></section>:<>
 <section className="card"><form method="get" className="form"><label>Turno<select name="shift" defaultValue={shift.shift_id}>{shifts.map(s=><option key={s.shift_id} value={s.shift_id}>{s.site_name} · {s.post_name}</option>)}</select></label><button>Consultar puesto</button></form></section>
 <section className="card"><h2>Registrar entrada</h2><form className="form" action={registerEntry}>
 <input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="shift" value={shift.shift_id}/><input type="hidden" name="request" value={randomUUID()}/>
 <label>Nombre declarado<input name="name" required maxLength={VISITOR_NAME_LIMIT}/></label>
 <label>Motivo<select name="purpose">{Object.entries(VISITOR_PURPOSES).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label>
 <p className="hint">No captures documentos, teléfono ni fotografías.</p><button>Confirmar entrada</button></form></section>
 <h2>Visitantes presentes en este puesto</h2>{!rows.length?<p className="muted">No hay visitas presentes en esta página.</p>:rows.slice(0,20).map(v=><article key={v.visit_id} className="card instruction-card"><h3>{v.visitor_name}</h3><p>{VISITOR_PURPOSES[v.purpose]} · Entrada {new Date(v.entered_at).toISOString().replace("T"," ").slice(0,16)} UTC</p>
 <form action={registerExit} className="form"><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="shift" value={shift.shift_id}/><input type="hidden" name="visit" value={v.visit_id}/><input type="hidden" name="request" value={randomUUID()}/><label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Confirmo que la persona salió.</label><button className="secondary">Registrar salida</button></form></article>)}
 <nav className="instruction-pagination" aria-label="Paginación de visitantes">{page>1&&<Link href={href(page-1)} prefetch={false}>Anterior</Link>}{rows.length>20&&page<5000&&<Link href={href(page+1)} prefetch={false}>Siguiente</Link>}</nav>
 </>}</div></main>;
}
