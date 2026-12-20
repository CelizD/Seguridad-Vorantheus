import Link from "next/link";
import {notFound,redirect} from "next/navigation";
import {evidenceKey} from "../../../../../lib/patrol-evidence-server";
import {ReportActions} from "../../../../guard/patrols/evidence";
import type {EvidenceState} from "../../../../../patrol-evidence.mjs";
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
 const [{data,error},e]=await Promise.all([supabase.rpc("get_patrol_run",{p_org:selected.id,p_run:id,p_own:false}),supabase.rpc("get_patrol_evidence_state",{p_org:selected.id,p_run:id,p_own:false})]);
 if(error||e.error)throw Error("Could not load patrol");
 if(!data||!e.data)notFound();const run=data as RunDetail,state=e.data as EvidenceState;
 return <AdminShell title="Detalle del rondín" description={selected.name} email={user.email??""}><nav className="section-nav"><Link href="/account/patrols/runs" className="nav-link" prefetch={false}>Historial de rondines</Link></nav><RunDetails run={run}/><ReportActions organization={selected.id} runId={run.run_id} own={false} report={state.report} closed={run.status!=="in_progress"} configured={!!evidenceKey()} temporaries={state.positions.length}/></AdminShell>;
}
