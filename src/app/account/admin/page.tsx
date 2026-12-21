import { redirect } from "next/navigation";
import Link from "next/link";
import { authConfig } from "../../../lib/config";
import { loadContext } from "../../../lib/context";
import { canAdministerCompany,isAssignableRole,ACCOUNT_STATUSES } from "../../../administration.mjs";
import { INVITABLE_ROLES } from "../../../identity.mjs";
import { moduleLabels,roleLabels,statusLabels } from "../../../lib/labels";
import { AdminShell } from "../../components/admin-shell";
import { saveCompanyName,saveCompanyMember,saveModule,createStructure,renameStructure,addAssignment,removeAssignment } from "./actions";
export const dynamic="force-dynamic";
type Member={user_id:string;email:string;role:string;status:string};
type Module={module_key:string;enabled:boolean};
type Named={id:string;name:string};
type Site=Named&{client_id:string};
type Post=Named&{site_id:string};
type Assignment={site_id:string;user_id:string};
const messages:Record<string,string>={saved:"Cambios guardados.",failed:"No se pudo guardar. Revisa los datos, permisos y relaciones.",invalid:"Revisa los campos solicitados.",selection:"La empresa seleccionada cambió en otra pestaña. Vuelve a intentarlo."};
function StructureList({org,kind,items,parentNames}: {org:string;kind:string;items:Named[];parentNames?:Map<string,string>}){
  if(!items.length)return <p className="muted">Sin registros.</p>;
  return <ul className="admin-list">{items.map(item=><li key={item.id}><strong>{item.name}</strong>{parentNames?.has(item.id)&&<small>{parentNames.get(item.id)}</small>}<form action={renameStructure} className="inline-form"><input type="hidden" name="organization" value={org}/><input type="hidden" name="kind" value={kind}/><input type="hidden" name="id" value={item.id}/><input name="name" aria-label={"Nombre de "+item.name} defaultValue={item.name} maxLength={160} required/><button className="secondary">Renombrar</button></form></li>)}</ul>;
}
export default async function CompanyAdmin({searchParams}:{searchParams:Promise<{status?:string}>}){
  if(!authConfig())redirect("/?status=config");
  const {supabase,user,selected}=await loadContext();
  if(!selected||!canAdministerCompany(selected.role))redirect("/account?status=forbidden");
  const org=selected.id,owner=selected.role==="owner";
  const [memberRes,moduleRes,clientRes,siteRes,postRes,assignmentRes]=await Promise.all([
    supabase.rpc("list_organization_members",{p_org:org}),
    supabase.from("organization_modules").select("module_key,enabled").eq("organization_id",org).order("module_key"),
    supabase.from("clients").select("id,name").eq("organization_id",org).order("name"),
    supabase.from("sites").select("id,name,client_id").eq("organization_id",org).order("name"),
    supabase.from("posts").select("id,name,site_id").eq("organization_id",org).order("name"),
    supabase.from("site_assignments").select("site_id,user_id").eq("organization_id",org),
  ]);
  if([memberRes,moduleRes,clientRes,siteRes,postRes,assignmentRes].some(res=>res.error))throw new Error("Could not load company administration");
  const members:Member[]=memberRes.data??[],modules:Module[]=moduleRes.data??[],clients:Named[]=clientRes.data??[],sites:Site[]=siteRes.data??[],posts:Post[]=postRes.data??[],assignments:Assignment[]=assignmentRes.data??[];
  const assignable=members.filter(m=>m.status==="active"&&isAssignableRole(m.role));
  const clientNames=new Map(clients.map(c=>[c.id,c.name])),siteNames=new Map(sites.map(s=>[s.id,s.name])),memberNames=new Map(members.map(m=>[m.user_id,m.email]));
  const {status}=await searchParams;
  return <AdminShell title={selected.name} description={"Configuración empresarial · "+roleLabels[selected.role]} email={user.email??""}>
    {typeof status==="string"&&Object.hasOwn(messages,status)&&<div className="notice" role="status">{messages[status]}</div>}
    <div className="section-nav"><Link className="nav-link" href="/account">Volver a empresas e invitaciones</Link><Link className="nav-link" href="/account/audit">Consultar auditoría</Link>{owner&&<Link className="nav-link" href="/account/admin/client-access" prefetch={false}>Accesos de clientes</Link>}</div>
    <div className="account-grid">
      <section className="card"><h2>Datos de la empresa</h2><p className="muted">{owner?"Actualiza el nombre visible de la organización.":"Solo el propietario puede editar los datos de la empresa."}</p>
       <form className="form" action={saveCompanyName}><input type="hidden" name="organization" value={org}/><label>Nombre<input name="name" defaultValue={selected.name} required maxLength={160} disabled={!owner}/></label>{owner&&<button>Guardar nombre</button>}</form>
      </section>
      <section className="card"><h2>Módulos opcionales</h2><p className="muted">Preferencias de la empresa. Los módulos se habilitarán funcionalmente a medida que se implementen.</p><ul className="admin-list">{modules.map(m=><li key={m.module_key}><div className="split-title"><strong>{moduleLabels[m.module_key]??m.module_key}</strong><span className={"state-pill "+(m.enabled?"positive":"neutral")}>{m.enabled?"Habilitado":"Deshabilitado"}</span></div>{owner&&<form action={saveModule} className="inline-form"><input type="hidden" name="organization" value={org}/><input type="hidden" name="module" value={m.module_key}/><input type="hidden" name="enabled" value={String(!m.enabled)}/><button className="secondary">{m.enabled?"Desactivar":"Activar"}</button></form>}</li>)}</ul></section>
    </div>
    <section className="card section-card"><h2>Personal y roles</h2><p className="muted">Hasta 500 miembros. El propietario gestiona los roles y suspensiones. Invita nuevos colaboradores desde Mis empresas.</p>
      {!members.length?<p className="muted">Sin miembros.</p>:<div className="table-wrap"><table className="admin-table"><thead><tr><th>Cuenta</th><th>Rol</th><th>Estado</th>{owner&&<th>Modificar</th>}</tr></thead><tbody>{members.map(m=><tr key={m.user_id}><td><strong>{m.email}</strong><small className="id-line">{m.user_id}</small></td><td>{roleLabels[m.role]}</td><td><span className={"state-pill "+(m.status==="active"?"positive":"neutral")}>{statusLabels[m.status]}</span></td>{owner&&<td>{m.role!=="owner"?<form action={saveCompanyMember} className="inline-form"><input type="hidden" name="organization" value={org}/><input type="hidden" name="user" value={m.user_id}/><select name="role" aria-label={"Rol de "+m.email} defaultValue={m.role}>{INVITABLE_ROLES.map(r=><option key={r} value={r}>{roleLabels[r]}</option>)}</select><select name="status" aria-label={"Estado de "+m.email} defaultValue={m.status}>{ACCOUNT_STATUSES.map(s=><option key={s} value={s}>{statusLabels[s]}</option>)}</select><button className="secondary">Guardar</button></form>:<span className="muted">Protegido</span>}</td>}</tr>)}</tbody></table></div>}
    </section>
    <div className="three-grid">
      <section className="card"><h2>Clientes</h2><form className="form" action={createStructure}><input type="hidden" name="organization" value={org}/><input type="hidden" name="kind" value="clients"/><label>Nuevo cliente<input name="name" required maxLength={160}/></label><button>Crear cliente</button></form><StructureList org={org} kind="clients" items={clients}/></section>
      <section className="card"><h2>Instalaciones</h2><form className="form" action={createStructure}><input type="hidden" name="organization" value={org}/><input type="hidden" name="kind" value="sites"/><label>Cliente<select name="parent" required disabled={!clients.length}><option value="">Seleccionar</option>{clients.map(c=><option key={c.id} value={c.id}>{c.name}</option>)}</select></label><label>Nueva instalación<input name="name" required maxLength={160} disabled={!clients.length}/></label><button disabled={!clients.length}>Crear instalación</button></form><StructureList org={org} kind="sites" items={sites} parentNames={new Map(sites.map(s=>[s.id,clientNames.get(s.client_id)??"Cliente"]))}/></section>
      <section className="card"><h2>Puestos</h2><form className="form" action={createStructure}><input type="hidden" name="organization" value={org}/><input type="hidden" name="kind" value="posts"/><label>Instalación<select name="parent" required disabled={!sites.length}><option value="">Seleccionar</option>{sites.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><label>Nuevo puesto<input name="name" required maxLength={160} disabled={!sites.length}/></label><button disabled={!sites.length}>Crear puesto</button></form><StructureList org={org} kind="posts" items={posts} parentNames={new Map(posts.map(p=>[p.id,siteNames.get(p.site_id)??"Instalación"]))}/></section>
    </div>
    <div className="account-grid">
      <section className="card"><h2>Asignar instalación</h2><p className="muted">Delimita el acceso de guardias, supervisores y monitoristas activos.</p><form className="form" action={addAssignment}><input type="hidden" name="organization" value={org}/><label>Instalación<select name="site" required disabled={!sites.length}><option value="">Seleccionar</option>{sites.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><label>Colaborador<select name="user" required disabled={!assignable.length}><option value="">Seleccionar</option>{assignable.map(m=><option key={m.user_id} value={m.user_id}>{m.email} · {roleLabels[m.role]}</option>)}</select></label><button disabled={!sites.length||!assignable.length}>Asignar</button></form></section>
      <section className="card"><h2>Asignaciones vigentes</h2>{!assignments.length?<p className="muted">Todavía no hay asignaciones.</p>:<ul className="admin-list">{assignments.map(a=><li key={a.site_id+":"+a.user_id}><div className="split-title"><div><strong>{siteNames.get(a.site_id)??a.site_id}</strong><small>{memberNames.get(a.user_id)??a.user_id}</small></div><form action={removeAssignment}><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={a.site_id}/><input type="hidden" name="user" value={a.user_id}/><button className="secondary">Quitar</button></form></div></li>)}</ul>}</section>
    </div>
  </AdminShell>;
}
