import type {Metadata} from "next";
import {notFound,redirect} from "next/navigation";
import Link from "next/link";
import {evidenceKey} from "../../../../lib/patrol-evidence-server";
import {ReportActions} from "../evidence";
import type {EvidenceState} from "../../../../patrol-evidence.mjs";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {canExecutePatrol} from "../../../../patrol-execution.mjs";
import {RunDetails} from "../shared";
import {PatrolControls,PatrolSession} from "../operator";
import type {RunDetail} from "../types";
export const dynamic="force-dynamic";
export const metadata:Metadata={title:"Rondín | Seguridad Vorantheus",manifest:"/guard-assets/manifest.webmanifest"};
export default async function Page({params}:{params:Promise<{id:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {supabase,user,selected}=await loadContext(),{id}=await params;
 if(!selected||!canExecutePatrol(selected.role))redirect("/account?status=forbidden");
 if(!isUuid(id))notFound();
 const [{data,error},e]=await Promise.all([supabase.rpc("get_patrol_run",{p_org:selected.id,p_run:id,p_own:true}),supabase.rpc("get_patrol_evidence_state",{p_org:selected.id,p_run:id,p_own:true})]);
 if(error||e.error)throw Error("Could not load patrol");
 if(!data||!e.data)notFound();const run=data as RunDetail,state=e.data as EvidenceState,configured=!!evidenceKey();
 return <main className="guard-shell"><header className="guard-header"><div className="brand"><span className="brand-mark">V</span>Seguridad Vorantheus</div><Link className="guard-link" href="/guard/patrols" prefetch={false}>Mis rondines</Link></header>
 <div className="guard-main"><PatrolSession key={user.id+":"+selected.id+":"+run.run_id} organization={selected.id} actor={user.id}><h1>Rondín</h1><RunDetails run={run}><PatrolControls run={run} evidence={state} organization={selected.id} configured={configured}/></RunDetails><ReportActions organization={selected.id} runId={run.run_id} own report={state.report} closed={run.status!=="in_progress"} configured={configured} temporaries={state.positions.length}/></PatrolSession></div></main>;
}
