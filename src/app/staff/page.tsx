import { requireStaff } from "../../lib/staff";
import { canManageCompanies,canManageStaff,STAFF_ROLES,ACCOUNT_STATUSES,PLAN_CODES } from "../../administration.mjs";
import { planLabels,statusLabels,staffLabels } from "../../lib/labels";
import { AdminShell } from "../components/admin-shell";
import { AuditList,type AuditEvent } from "../components/audit-list";
import { provisionCompany,setCompanyState,setStaffMember } from "./actions";
export const dynamic="force-dynamic";
type Org={organization_id:string;name:string;status:string;plan_code:string;member_count:number;created_at:string};
type StaffMember={user_id:string;email:string;role:string;status:string};
const messages:Record<string,string>={invalid:"Revisa los datos y la autorización.",failed:"No se pudo completar la acción. Comprueba las referencias y el correo confirmado.",forbidden:"No tienes permiso para esta operación.",provisioned:"Empresa registrada con su propietario.",updated:"Configuración de empresa guardada.","staff-updated":"Acceso de Staff actualizado."};
export default async function StaffPage({searchParams}:{searchParams:Promise<{status?:string}>}){
  const {supabase,user,role}=await requireStaff();
  const manage=canManageCompanies(role),manageStaff=canManageStaff(role);
  const [orgResult,staffResult,auditResult]=await Promise.all([
    supabase.rpc("staff_list_organizations"),
    manageStaff?supabase.rpc("staff_list_members"):Promise.resolve({data:[],error:null}),
    manage?supabase.rpc("staff_list_audit"):Promise.resolve({data:[],error:null}),
  ]);
  if(orgResult.error||staffResult.error||auditResult.error)throw new Error("Could not load staff panel");
  const orgs:Org[]=orgResult.data??[],members:StaffMember[]=staffResult.data??[],events:AuditEvent[]=auditResult.data??[];
  const {status}=await searchParams;
  return <AdminShell title="Vorantheus Staff" description={staffLabels[role]+" · Administración de la plataforma"} email={user.email??""}>
    {typeof status==="string"&&Object.hasOwn(messages,status)&&<div className="notice" role="status">{messages[status]}</div>}
    <div className="stat-grid">
      <div className="card stat"><span>Empresas listadas</span><strong>{orgs.length}</strong></div>
      <div className="card stat"><span>Activas</span><strong>{orgs.filter(o=>o.status==="active").length}</strong></div>
      <div className="card stat"><span>Suspendidas</span><strong>{orgs.filter(o=>o.status==="suspended").length}</strong></div>
    </div>
    <section className="card section-card"><h2>Empresas</h2><p className="muted">Hasta 200 registros recientes. Los planes son una clasificación comercial, sin cobros automáticos.</p>
      {!orgs.length?<p className="muted">Aún no hay empresas registradas.</p>:<div className="table-wrap"><table className="admin-table"><thead><tr><th>Empresa</th><th>Miembros activos</th><th>Estado y plan</th>{manage&&<th>Configuración</th>}</tr></thead><tbody>
       {orgs.map(org=><tr key={org.organization_id}><td><strong>{org.name}</strong><small className="id-line">{org.organization_id}</small></td><td>{org.member_count}</td><td><span className={"state-pill "+(org.status==="active"?"positive":"neutral")}>{statusLabels[org.status]}</span><div className="muted">{planLabels[org.plan_code]}</div></td>
       {manage&&<td><form action={setCompanyState} className="inline-form"><input type="hidden" name="organization" value={org.organization_id}/><select name="status" aria-label={"Estado de "+org.name} defaultValue={org.status}>{ACCOUNT_STATUSES.map(s=><option key={s} value={s}>{statusLabels[s]}</option>)}</select><select name="plan" aria-label={"Plan de "+org.name} defaultValue={org.plan_code}>{PLAN_CODES.map(p=><option key={p} value={p}>{planLabels[p]}</option>)}</select><button className="secondary">Guardar</button></form></td>}</tr>)}
      </tbody></table></div>}
    </section>
    {manage&&<section className="card section-card"><h2>Registrar empresa aprobada</h2><p className="muted">El propietario debe tener una cuenta con correo verificado. Utiliza una referencia UUID de aprobación única.</p>
      <form className="form admin-form" action={provisionCompany}><label>Nombre de la empresa<input name="name" required maxLength={160}/></label><label>Correo del propietario<input name="email" type="email" required maxLength={254}/></label><label>UUID de la aprobación<input name="approval" required maxLength={36} placeholder="00000000-0000-0000-0000-000000000000"/></label><label className="check-label"><input type="checkbox" name="approved" required/>Confirmo que la solicitud fue autorizada por Vorantheus.</label><button>Registrar empresa</button></form>
    </section>}
    {manageStaff&&<div className="account-grid">
      <section className="card"><h2>Autorizar personal de Staff</h2><p className="muted">Solo cuentas con correo confirmado. Esta acción no concede membresías en empresas clientes.</p><form className="form" action={setStaffMember}><label>Correo<input name="email" type="email" required maxLength={254}/></label><label>Rol<select name="role" defaultValue="support">{STAFF_ROLES.map(r=><option key={r} value={r}>{staffLabels[r]}</option>)}</select></label><input type="hidden" name="status" value="active"/><button>Autorizar acceso</button></form></section>
      <section className="card"><h2>Personal de Staff</h2><ul className="admin-list">{members.map(m=><li key={m.user_id}><strong>{m.email}</strong><small>{staffLabels[m.role]} · {statusLabels[m.status]}</small>{m.user_id!==user.id&&<form className="inline-form" action={setStaffMember}><input type="hidden" name="email" value={m.email}/><select name="role" aria-label={"Rol de "+m.email} defaultValue={m.role}>{STAFF_ROLES.map(r=><option key={r} value={r}>{staffLabels[r]}</option>)}</select><select name="status" aria-label={"Estado de "+m.email} defaultValue={m.status}>{ACCOUNT_STATUSES.map(s=><option key={s} value={s}>{statusLabels[s]}</option>)}</select><button className="secondary">Guardar</button></form>}</li>)}</ul></section>
    </div>}
    {manage&&<section className="card section-card"><h2>Auditoría de plataforma</h2><p className="muted">Últimos 100 eventos administrativos. No incluye registros operativos de las empresas.</p><AuditList events={events} showOrg/></section>}
  </AdminShell>;
}
