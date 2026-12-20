import Link from "next/link";
import {notFound,redirect} from "next/navigation";
import {authConfig} from "../../../../../lib/config";
import {loadContext} from "../../../../../lib/context";
import {isUuid} from "../../../../../identity.mjs";
import {canViewPatrols} from "../../../../../patrol.mjs";
import {AdminShell} from "../../../../components/admin-shell";
import {RunDetails} from "../../../../guard/patrols/shared";
import type {RunDetail} from "../../../../guard/patrols/types";
export const dynamic="force-dynamic";
export default async function Page({params}:{params:Promise<{id:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {supabase,user,selected}=await loadContext(),{id}=await params;
 if(!selected||!canViewPatrols(selected.role))redirect("/account?status=forbidden");
 if(!isUuid(id))notFound();
 const {data,error}=await supabase.rpc("get_patrol_run",{p_org:selected.id,p_run:id,p_own:false});
 if(error)throw Error("Could not load patrol");
 if(!data)notFound();
 return <AdminShell title="Detalle del rondín" description={selected.name} email={user.email??""}><nav className="section-nav"><Link href="/account/patrols/runs" className="nav-link" prefetch={false}>Historial de rondines</Link></nav><RunDetails run={data as RunDetail}/></AdminShell>;
}
