import type { Metadata } from "next";
import { redirect } from "next/navigation";
import { authConfig } from "../../lib/config";
import { loadContext } from "../../lib/context";
import { canUseGuardWorkspace } from "../../guard-queue.mjs";
import {canWriteLogbook} from "../../logbook.mjs";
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
  const {user,selected,supabase}=await loadContext();
  if(!selected||!canUseGuardWorkspace(selected.role))redirect("/account?status=forbidden");
  const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","vehicles").maybeSingle();
  const forms=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","forms").maybeSingle();
  const drill=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","panic_drills").maybeSingle();
  const goods=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","asset_goods").maybeSingle();
  const parcels=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","parcels").maybeSingle();
  const emergencies=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","emergencies").maybeSingle();
  return <GuardWorkspace key={user.id+":"+selected.id} userId={user.id} organizationId={selected.id}
    organizationName={selected.name} roleLabel={roleLabels[selected.role]} formsEnabled={!forms.error&&forms.data?.enabled===true} vehiclesEnabled={canWriteLogbook(selected.role)&&!m.error&&m.data?.enabled===true} emergenciesEnabled={canWriteLogbook(selected.role)&&!emergencies.error&&emergencies.data?.enabled===true} parcelsEnabled={canWriteLogbook(selected.role)&&!parcels.error&&parcels.data?.enabled===true} goodsEnabled={canWriteLogbook(selected.role)&&!goods.error&&goods.data?.enabled===true} panicDrillsEnabled={canWriteLogbook(selected.role)&&!drill.error&&drill.data?.enabled===true}/>;
}
