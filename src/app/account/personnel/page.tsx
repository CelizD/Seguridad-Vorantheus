import Link from "next/link";
import { redirect } from "next/navigation";
import { authConfig } from "../../../lib/config";
import { loadContext } from "../../../lib/context";
import { roleLabels,statusLabels } from "../../../lib/labels";
import { canManagePersonnel } from "../../../personnel.mjs";
import { AdminShell } from "../../components/admin-shell";
import { saveProfile,setPost,issueCard,revokeCard,savePhoto } from "./actions";
export const dynamic="force-dynamic";
const credentialLabels:Record<string,string>={valid:"Vigente",none:"Sin credencial",revoked:"Revocada",expired:"Vencida",inactive:"Personal inactivo"};
const messages:Record<string,string>={saved:"Cambios guardados.",duplicate:"El número de empleado ya está en uso.",failed:"No se pudieron guardar los cambios. Revisa permisos, vigencia y asignaciones.",invalid:"Revisa los campos.",selection:"La empresa seleccionada cambió. Vuelve a intentarlo.",photo:"Usa una foto JPEG o PNG de hasta 512 KB.",cleanup:"Foto actualizada; queda pendiente la limpieza del archivo anterior."};
type Person={user_id:string;email:string;role:string;status:string;employee_number:string|null;display_name:string|null;has_photo:boolean;credential_status:string;expires_at:string|null};
type Assignment={user_id:string;site_id:string;post_id?:string};
type Post={id:string;name:string;site_id:string};
type Site={id:string;name:string};
function Hidden({org,user}:{org:string;user:string}){return <><input type="hidden" name="organization" value={org}/><input type="hidden" name="user" value={user}/></>;}
export default async function PersonnelPage({searchParams}:{searchParams:Promise<{status?:string}>}){
  if(!authConfig())redirect("/?status=config");
  const {supabase,user,selected}=await loadContext();
  if(!selected||!canManagePersonnel(selected.role))redirect("/account?status=forbidden");
  const org=selected.id;
  const [people,sites,posts,assignments,postAssignments]=await Promise.all([
    supabase.rpc("list_personnel",{p_org:org}),supabase.from("sites").select("id,name").eq("organization_id",org),
    supabase.from("posts").select("id,name,site_id").eq("organization_id",org),supabase.from("site_assignments").select("site_id,user_id").eq("organization_id",org),
    supabase.rpc("list_personnel_posts",{p_org:org})
  ]);
  if([people,sites,posts,assignments,postAssignments].some(x=>x.error))throw new Error("Could not load personnel");
  const persons:Person[]=people.data??[],siteNames=new Map((sites.data as Site[]??[]).map(s=>[s.id,s.name])),postList:Post[]=posts.data??[],siteAssignments:Assignment[]=assignments.data??[],assigned:Assignment[]=postAssignments.data??[];
  const {status}=await searchParams;
  return <AdminShell title="Personal y credenciales" description={selected.name} email={user.email??""}>
    <nav className="section-nav"><Link className="nav-link" href="/account/admin">Invitaciones, roles y asignaciones de instalaciones</Link><Link className="nav-link" href="/account/personnel/verify" prefetch={false}>Verificar credencial QR</Link></nav>
    {typeof status==="string"&&Object.hasOwn(messages,status)&&<p className="notice" role="status">{messages[status]}</p>}
    {!persons.length&&<section className="card"><h2>Sin personal operativo</h2><p className="muted">Invita guardias, supervisores o monitoristas desde Mis empresas.</p></section>}
    <div className="personnel-grid">{persons.map(p=>{
      const permittedSites=siteAssignments.filter(a=>a.user_id===p.user_id).map(a=>a.site_id),current=assigned.filter(a=>a.user_id===p.user_id);
      const options=postList.filter(x=>permittedSites.includes(x.site_id)&&!current.some(a=>a.post_id===x.id));
      return <section className="card personnel-item" key={p.user_id}>
        <div className="person-heading">{p.has_photo?<img className="person-photo" alt="" src={"/api/personnel/photo?org="+org+"&user="+p.user_id}/>:<span className="person-placeholder" aria-hidden="true">{(p.display_name??p.email).slice(0,1).toUpperCase()}</span>}
        <div><h2>{p.display_name??p.email}</h2><p className="muted">{p.email}</p><p className="muted">{roleLabels[p.role]} · {statusLabels[p.status]}</p></div></div>
        <form className="form" action={saveProfile}><Hidden org={org} user={p.user_id}/><label>Nombre completo<input required name="name" maxLength={120} defaultValue={p.display_name??""}/></label><label>Número de empleado<input required name="number" maxLength={32} pattern="[A-Za-z0-9\\-]+" defaultValue={p.employee_number??""}/></label><button>Guardar expediente</button></form>
        {p.employee_number&&<>
          <div className="person-section"><h3>Fotografía del perfil</h3><form className="form" action={savePhoto}><Hidden org={org} user={p.user_id}/><label>JPEG o PNG · máximo 512 KB<input name="photo" type="file" accept="image/jpeg,image/png" required/></label><button className="secondary">Guardar fotografía</button></form>{p.has_photo&&<form className="inline-form" action={savePhoto}><Hidden org={org} user={p.user_id}/><input type="hidden" name="remove" value="true"/><button className="secondary">Eliminar fotografía</button></form>}</div>
          <div className="person-section"><div className="split-title"><h3>Credencial digital</h3><span className={"state-pill "+(p.credential_status==="valid"?"positive":"neutral")}>{credentialLabels[p.credential_status]}</span></div>
          {p.credential_status==="valid"&&<Link className="nav-link" href={"/account/personnel/card?user="+p.user_id} prefetch={false}>Ver credencial</Link>}
          {p.status==="active"&&<form className="form" action={issueCard}><Hidden org={org} user={p.user_id}/><label>Vigencia (días)<input name="days" type="number" min={1} max={365} defaultValue={365} required/></label><button>{p.credential_status==="valid"?"Reemplazar y revocar anterior":"Emitir credencial"}</button></form>}
          {["valid","expired"].includes(p.credential_status)&&<form className="inline-form" action={revokeCard}><Hidden org={org} user={p.user_id}/><button className="secondary">Revocar credencial</button></form>}</div>
          <div className="person-section"><h3>Instalaciones y puestos</h3><p className="muted">{permittedSites.map(id=>siteNames.get(id)).join(" · ")||"Sin instalaciones asignadas"}</p>
          <ul className="admin-list">{current.map(a=><li key={a.post_id}><div className="split-title"><span>{siteNames.get(a.site_id)} / {postList.find(x=>x.id===a.post_id)?.name}</span><form action={setPost}><Hidden org={org} user={p.user_id}/><input type="hidden" name="post" value={a.post_id}/><input type="hidden" name="enabled" value="false"/><button className="secondary">Quitar</button></form></div></li>)}</ul>
          {options.length>0&&p.status==="active"&&<form className="form" action={setPost}><Hidden org={org} user={p.user_id}/><input type="hidden" name="enabled" value="true"/><label>Puesto<select name="post" required><option value="">Seleccionar</option>{options.map(x=><option key={x.id} value={x.id}>{siteNames.get(x.site_id)} / {x.name}</option>)}</select></label><button className="secondary">Asignar puesto</button></form>}</div>
        </>}
      </section>;
    })}</div>
  </AdminShell>;
}
