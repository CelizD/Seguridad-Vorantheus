import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {monitoringPage,MONITORING_PAGE_SIZE} from "../../../../monitoring.mjs";
import {AdminShell} from "../../../components/admin-shell";
import {grantAccess,revokeAccess} from "./actions";
export const dynamic="force-dynamic";
type Grant={grant_id:string;email:string|null;active:boolean;changed_at:string};
const messages:Record<string,string>={saved:"Acceso actualizado.",failed:"No se pudo actualizar el acceso. Comprueba la cuenta verificada, el cliente y la configuración.",invalid:"Revisa los datos y confirma la autorización."};
export default async function Page({searchParams}:{searchParams:Promise<{client?:string;page?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase,user}=await loadContext();
 if(!selected||selected.role!=="owner")redirect("/account?status=forbidden");
 const q=await searchParams,page=monitoringPage(q.page);
 const [c,m]=await Promise.all([supabase.from("clients").select("id,name").eq("organization_id",selected.id).order("name").order("id"),supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","client_portal").maybeSingle()]);
 if(c.error||m.error)throw Error("Could not load client access");
 const client=q.client===undefined?c.data?.[0]:c.data?.find(x=>x.id===q.client);
 if(q.client!==undefined&&!client)redirect("/account?status=forbidden");
 let rows:Grant[]=[];
 if(client){const r=await supabase.rpc("list_client_portal_grants",{p_org:selected.id,p_client:client.id,p_offset:(page-1)*MONITORING_PAGE_SIZE});if(r.error)throw Error("Could not load grants");rows=r.data??[];}
 const href=(n:number)=>"/account/admin/client-access?"+new URLSearchParams({client:client?.id??"",page:String(n)});
 return <AdminShell title="Accesos de clientes" description={selected.name+" · Autorizaciones de solo lectura"} email={user.email??""} back="/account/admin">
 {q.status&&Object.hasOwn(messages,q.status)&&<p role="status" className="notice">{messages[q.status]}</p>}
 {!client?<p>No hay clientes registrados.</p>:<>
 <section className="card"><form method="get" className="shift-filters"><label>Cliente<select name="client" defaultValue={client.id}>{(c.data??[]).map(x=><option key={x.id} value={x.id}>{x.name}</option>)}</select></label><button>Consultar</button></form></section>
 {m.data?.enabled?<section className="card"><h2>Autorizar cuenta</h2><p>El destinatario debe registrarse y confirmar su correo antes del alta. No se envían invitaciones automáticas.</p>
 <form className="form" action={grantAccess}><input type="hidden" name="org" value={selected.id}/><input type="hidden" name="client" value={client.id}/>
 <label>Correo verificado<input type="email" name="email" required maxLength={254}/></label>
 <label><input name="confirmed" type="checkbox" required/> Confirmo que esta persona puede consultar todas las instalaciones de {client.name}.</label><button>Autorizar acceso</button></form></section>:<p className="notice">Portal deshabilitado. Puedes revocar autorizaciones existentes.</p>}
 <section className="card"><h2>Autorizaciones</h2>{!rows.length?<p>Sin autorizaciones en esta página.</p>:<ul className="admin-list">{rows.slice(0,MONITORING_PAGE_SIZE).map(r=><li key={r.grant_id}><strong>{r.email??"Cuenta sin correo"}</strong><span>{r.active?"Activa":"Revocada"}</span>{r.active&&<form action={revokeAccess}><input type="hidden" name="org" value={selected.id}/><input type="hidden" name="client" value={client.id}/><input type="hidden" name="grant" value={r.grant_id}/><button className="secondary">Revocar</button></form>}</li>)}</ul>}</section>
 <nav className="instruction-pagination" aria-label="Paginación">{page>1&&<Link href={href(page-1)} prefetch={false}>Anterior</Link>}{rows.length>MONITORING_PAGE_SIZE&&page<2001&&<Link href={href(page+1)} prefetch={false}>Siguiente</Link>}</nav>
 </>}
 </AdminShell>;
}
