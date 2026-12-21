import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {canWriteLogbook} from "../../../../logbook.mjs";
import {instructionPage} from "../../../../instructions.mjs";
import {VISITOR_PURPOSES} from "../../../../visitors.mjs";
import type {ShiftOption} from "../../logbook/shared";
import {LookupCard} from "./lookup";
export const dynamic="force-dynamic";
export const metadata={title:"Invitaciones de visitantes | Seguridad Vorantheus",manifest:"/guard-assets/manifest.webmanifest"};
type Invite={preregistration_id:string;visitor_name:string;purpose:string;starts_at:string;ends_at:string;time_zone:string;state:string};
const format=(v:string,z:string)=>new Date(v).toLocaleString("es-MX",{timeZone:z,dateStyle:"short",timeStyle:"short"});
export default async function Page({searchParams}:{searchParams:Promise<{shift?:string;page?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase}=await loadContext(),q=await searchParams;
 if(!selected||!canWriteLogbook(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","preregistration").maybeSingle();
 if(m.error)throw Error("Could not verify preregistration module");if(!m.data?.enabled)redirect("/account?status=forbidden");
 const result=await supabase.rpc("list_logbook_shift_options",{p_org:selected.id});if(result.error)throw Error("Could not load shift");
 const shifts:ShiftOption[]=result.data??[],shift=q.shift===undefined?shifts[0]:shifts.find(s=>s.shift_id===q.shift),page=instructionPage(q.page);
 if(q.shift!==undefined&&!shift)redirect("/guard/visitors/invitations");
 let rows:Invite[]=[];
 if(shift){const r=await supabase.rpc("list_shift_visitor_invitations",{p_org:selected.id,p_shift:shift.shift_id,p_offset:(page-1)*20});if(r.error?.code==="42501")redirect("/guard/visitors");if(r.error)throw Error("Could not load invitations");rows=r.data??[];}
 const href=(n:number)=>"/guard/visitors/invitations?"+new URLSearchParams({shift:shift?.shift_id??"",page:String(n)});
 return <main className="guard-shell"><header className="guard-header"><div className="brand"><span className="brand-mark">V</span>Seguridad Vorantheus</div><Link href="/guard/visitors" className="guard-link" prefetch={false}>Visitantes</Link></header><div className="guard-main"><h1>Invitaciones de visitantes</h1><p className="muted">{selected.name} · Requiere conexión</p>
 {shift?<><section className="card"><form method="get" className="form"><label>Turno<select name="shift" defaultValue={shift.shift_id}>{shifts.map(s=><option key={s.shift_id} value={s.shift_id}>{s.site_name} · {s.post_name}</option>)}</select></label><button>Consultar puesto</button></form></section>
 <LookupCard key={selected.id+":"+shift.shift_id} organization={selected.id} shift={shift.shift_id}/>
 <section className="card"><h2>Visitas esperadas en este turno</h2>{!rows.length&&<p>Sin invitaciones en esta página.</p>}{rows.slice(0,20).map(x=><article className="shift-card" key={x.preregistration_id}><strong>{x.visitor_name}</strong><p>{VISITOR_PURPOSES[x.purpose]} · {x.state==="active"?"En ventana":"Programada"}</p><p>{format(x.starts_at,x.time_zone)} – {format(x.ends_at,x.time_zone)} · {x.time_zone}</p></article>)}<nav className="section-nav">{page>1&&<Link href={href(page-1)} prefetch={false}>Anterior</Link>}{rows.length>20&&page<5000&&<Link href={href(page+1)} prefetch={false}>Siguiente</Link>}</nav></section></>:<section className="card"><p>No tienes turno abierto con entrada confirmada.</p></section>}</div></main>;
}
