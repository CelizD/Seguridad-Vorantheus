import Link from "next/link";
import { redirect } from "next/navigation";
import { authConfig } from "../../../../lib/config";
import { loadContext } from "../../../../lib/context";
import { canViewPatrols } from "../../../../patrol.mjs";
import { AdminShell } from "../../../components/admin-shell";
import { PointVerifier } from "./verifier";
export const dynamic="force-dynamic";
export default async function Page(){
 if(!authConfig())redirect("/?status=config");
 const {user,selected}=await loadContext();
 if(!selected||!canViewPatrols(selected.role))redirect("/account?status=forbidden");
 return <AdminShell title="Comprobar etiqueta QR" description={selected.name} email={user.email??""}><nav className="section-nav"><Link className="nav-link" href="/account/patrols">Volver a puntos</Link></nav><PointVerifier key={selected.id} organization={selected.id}/></AdminShell>;
}
