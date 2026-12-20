import { redirect } from "next/navigation";
import { authConfig } from "../../../lib/config";
import { loadContext } from "../../../lib/context";
import { canAuditCompany } from "../../../administration.mjs";
import { AdminShell } from "../../components/admin-shell";
import { AuditList,type AuditEvent } from "../../components/audit-list";
export const dynamic="force-dynamic";
export default async function AuditPage(){
 if(!authConfig())redirect("/?status=config");
 const {supabase,user,selected}=await loadContext();
 if(!selected||!canAuditCompany(selected.role))redirect("/account?status=forbidden");
 const {data,error}=await supabase.rpc("list_organization_audit",{p_org:selected.id});
 if(error)throw new Error("Could not read audit");
 const events:AuditEvent[]=data??[];
 return <AdminShell title="Auditoría empresarial" description={selected.name+" · Últimos 100 eventos registrados"} email={user.email??""}><section className="card section-card"><h2>Registro de actividad</h2><p className="muted">Identificadores de actor, cambios de configuración, membresías y estructura. No se almacenan contraseñas ni códigos de invitación.</p><AuditList events={events}/></section></AdminShell>;
}
