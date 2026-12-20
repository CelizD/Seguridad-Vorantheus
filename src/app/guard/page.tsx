import type { Metadata } from "next";
import { redirect } from "next/navigation";
import { authConfig } from "../../lib/config";
import { loadContext } from "../../lib/context";
import { canUseGuardWorkspace } from "../../guard-queue.mjs";
import { roleLabels } from "../../lib/labels";
import { GuardWorkspace } from "./workspace";
export const dynamic="force-dynamic";
export const metadata:Metadata={
  title:"Operación | Seguridad Vorantheus",manifest:"/guard-assets/manifest.webmanifest",
  appleWebApp:{capable:true,title:"Seguridad Vorantheus",statusBarStyle:"default"},
  icons:{apple:"/guard-assets/icon-192.png",icon:"/guard-assets/icon-192.png"},
};
export default async function GuardPage(){
  if(!authConfig())redirect("/?status=config");
  const {user,selected}=await loadContext();
  if(!selected||!canUseGuardWorkspace(selected.role))redirect("/account?status=forbidden");
  return <GuardWorkspace key={user.id+":"+selected.id} userId={user.id} organizationId={selected.id}
    organizationName={selected.name} roleLabel={roleLabels[selected.role]}/>;
}
