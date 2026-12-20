import type {Metadata} from "next";
import Link from "next/link";
import {redirect} from "next/navigation";
import {evidenceKey} from "../../../lib/patrol-evidence-server";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {canExecutePatrol,patrolDateRange} from "../../../patrol-execution.mjs";
import {StartPatrols,PatrolSession} from "./operator";
import {HistoryFilters,RunHistory} from "./shared";
import type {RunOption,RunSummary} from "./types";
export const dynamic="force-dynamic";
export const metadata:Metadata={title:"Mis rondines | Seguridad Vorantheus",manifest:"/guard-assets/manifest.webmanifest"};
export default async function Page({searchParams}:{searchParams:Promise<{from?:string;to?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {supabase,user,selected}=await loadContext();
 if(!selected||!canExecutePatrol(selected.role))redirect("/account?status=forbidden");
 const range=patrolDateRange(await searchParams),org=selected.id;
 const [options,history,active]=await Promise.all([supabase.rpc("list_patrol_run_options",{p_org:org}),supabase.rpc("list_patrol_runs",{p_org:org,p_own:true,p_from:range.from,p_to:range.to}),supabase.rpc("get_active_patrol_run",{p_org:org})]);
 if(options.error||history.error||active.error)throw Error("Failed to load patrols");
 return <main className="guard-shell"><header className="guard-header"><div className="brand"><span className="brand-mark">V</span>Seguridad Vorantheus</div><Link href="/guard" className="guard-link" prefetch={false}>Operación</Link></header>
 <div className="guard-main"><PatrolSession key={user.id+":"+org} actor={user.id} organization={org}><div className="guard-heading"><div><h1>Mis rondines</h1><p className="muted">{selected.name}</p></div></div>
 <StartPatrols configured={!!evidenceKey()} options={(options.data??[]) as RunOption[]} active={active.data??null}/>
 <HistoryFilters range={range} action="/guard/patrols"/><RunHistory rows={(history.data??[]) as RunSummary[]} own/>
 </PatrolSession></div></main>;
}
