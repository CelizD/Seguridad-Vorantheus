import type {Metadata} from "next";
import {notFound,redirect} from "next/navigation";
import Link from "next/link";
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
 const {data,error}=await supabase.rpc("get_patrol_run",{p_org:selected.id,p_run:id,p_own:true});
 if(error)throw Error("Could not load patrol");
 if(!data)notFound();const run=data as RunDetail;
 return <main className="guard-shell"><header className="guard-header"><div className="brand"><span className="brand-mark">V</span>Seguridad Vorantheus</div><Link className="guard-link" href="/guard/patrols" prefetch={false}>Mis rondines</Link></header>
 <div className="guard-main"><PatrolSession key={user.id+":"+selected.id+":"+run.run_id} organization={selected.id} actor={user.id}><h1>Rondín</h1><RunDetails run={run}><PatrolControls run={run}/></RunDetails></PatrolSession></div></main>;
}
