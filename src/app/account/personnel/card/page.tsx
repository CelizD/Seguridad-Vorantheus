import Link from "next/link";
import QRCode from "qrcode";
import { redirect } from "next/navigation";
import { authConfig } from "../../../../lib/config";
import { loadContext } from "../../../../lib/context";
import { roleLabels } from "../../../../lib/labels";
import { isUuid } from "../../../../identity.mjs";
import { canManagePersonnel,isPersonnelRole,credentialPayload } from "../../../../personnel.mjs";
import { AdminShell } from "../../../components/admin-shell";
export const dynamic="force-dynamic";
export default async function CardPage({searchParams}:{searchParams:Promise<{user?:string}>}){
  if(!authConfig())redirect("/?status=config");
  const {supabase,user,selected}=await loadContext();
  if(!selected||(!isPersonnelRole(selected.role)&&!canManagePersonnel(selected.role)))redirect("/account?status=forbidden");
  const query=await searchParams,target=query.user??user.id;
  if(!isUuid(target)||(target!==user.id&&!canManagePersonnel(selected.role)))redirect("/account?status=forbidden");
  const {data,error}=await supabase.rpc("get_personnel_card",{p_org:selected.id,p_user:target});
  if(error)throw new Error("Could not load credential");
  const card=data?.[0],valid=card?.credential_status==="valid"&&card.code;
  const qr=valid?await QRCode.toDataURL(credentialPayload(card.code),{width:272,margin:4,errorCorrectionLevel:"M"}):null;
  return <AdminShell title="Credencial digital" description={selected.name} email={user.email??""}>
    <nav className="section-nav"><Link className="nav-link" href={canManagePersonnel(selected.role)?"/account/personnel":"/account"} prefetch={false}>Volver</Link></nav>
    <section className="card digital-credential">
      {!qr?<><h2>Credencial no disponible</h2><p className="muted">Solicita al administrador una credencial vigente.</p></>:<>
        {card.has_photo&&<img className="credential-photo" src={"/api/personnel/photo?org="+selected.id+"&user="+target} alt="Foto del titular"/>}
        <span className="state-pill positive">Vigente</span><h2>{card.display_name}</h2><p>{card.employee_number} · {roleLabels[card.role]}</p>
        <img src={qr} className="credential-qr" width={272} height={272} alt="Código QR de identificación"/>
        <code className="credential-code">{credentialPayload(card.code)}</code>
        <p className="muted">Vence: {new Date(card.expires_at).toLocaleDateString("es-MX",{timeZone:"UTC"})} (UTC)</p>
        <p className="muted">Identificación interna. La vigencia se confirma en línea; no sustituye una identificación oficial ni registra asistencia.</p>
      </>}
    </section>
  </AdminShell>;
}
