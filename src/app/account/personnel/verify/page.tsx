import { redirect } from "next/navigation";
import { authConfig } from "../../../../lib/config";
import { loadContext } from "../../../../lib/context";
import { canVerifyPersonnel } from "../../../../personnel.mjs";
import { AdminShell } from "../../../components/admin-shell";
import { Verifier } from "./verifier";
export const dynamic="force-dynamic";
export default async function VerifyPage(){
  if(!authConfig())redirect("/?status=config");
  const {user,selected}=await loadContext();
  if(!selected||!canVerifyPersonnel(selected.role))redirect("/account?status=forbidden");
  return <AdminShell title="Verificar credencial" description={selected.name} email={user.email??""}><Verifier key={selected.id} organization={selected.id}/></AdminShell>;
}
