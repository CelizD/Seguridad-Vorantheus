import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {AdminShell} from "../../../components/admin-shell";
import {isUuid} from "../../../../identity.mjs";
import {canReadIntegrationDrafts,validReconciliationHistory,validReconciliationStatus} from "../../../../integrations.mjs";
export const dynamic="force-dynamic";
const labels={matched:"Coincidencia completa",differences:"Diferencias detectadas",no_data:"Sin datos elegibles"};
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;draft?:string;after?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase,user}=await loadContext(),q=await searchParams;
 if(!selected||!canReadIntegrationDrafts(selected.role))redirect("/account?status=forbidden");
 if(!isUuid(q.site)||!isUuid(q.draft))redirect("/account/integrations?status=invalid");
 const site=q.site,draft=q.draft,after=isUuid(q.after)?q.after:null,status=validReconciliationStatus(q.status)?q.status:null;
 const href=(filter:string|null,cursor?:string)=>"/account/integrations/history?"+new URLSearchParams({site,draft,...(filter?{status:filter}:{}),...(cursor?{after:cursor}:{})});
 const r=await supabase.rpc("list_integration_reconciliations",{p_org:selected.id,p_site:site,p_draft:draft,p_after:after,p_status:status});
 if(r.error?.code==="42501")redirect("/account?status=forbidden");
 if(r.error?.code==="22023"&&after)redirect(href(status));
 if(r.error||!validReconciliationHistory(r.data))throw Error("Could not load reconciliation history");
 const rows=r.data;
 return <AdminShell title="Historial de integraciones" description={selected.name+" · QSS"} email={user.email??""}>
 <p><Link href={"/account/integrations/mappings?"+new URLSearchParams({site,draft})} prefetch={false}>Volver al mapeo</Link></p>
 <p className="notice">Sandbox · Sin conexión. Resultados históricos inmutables; no indican el estado actual de QSS ni generan acciones.</p>
 <nav className="instruction-pagination" aria-label="Filtrar resultados">
 <Link href={href(null)} aria-current={status===null?"page":undefined} prefetch={false}>Todos</Link>
 {Object.entries(labels).map(([key,label])=><Link key={key} href={href(key)} aria-current={status===key?"page":undefined} prefetch={false}>{label}</Link>)}
 </nav>
 {!rows.length?<p className="muted">No hay reconciliaciones en esta página.</p>:rows.slice(0,50).map(v=><article className="card" key={v.run_id}>
 <h2>{labels[v.status]}</h2><p>Evaluada: <time dateTime={v.evaluated_at}>{v.evaluated_at}</time></p>
 <dl><dt>Mapeos locales elegibles</dt><dd>{v.local_count}</dd><dt>Referencias ficticias</dt><dd>{v.input_count}</dd><dt>Coincidencias</dt><dd>{v.matched_count}</dd><dt>Faltantes</dt><dd>{v.missing_count}</dd><dt>Desconocidas o no elegibles</dt><dd>{v.unknown_count}</dd><dt>Retirados excluidos</dt><dd>{v.retired_count}</dd></dl>
 <p>Recibo: {v.run_id} · Contrato v{v.contract_version}</p></article>)}
 <nav className="instruction-pagination" aria-label="Páginas de historial">{after&&<Link href={href(status)} prefetch={false}>Primera página</Link>}{rows.length>50&&<Link href={href(status,rows[49].run_id)} prefetch={false}>Siguiente</Link>}</nav>
 </AdminShell>;
}
