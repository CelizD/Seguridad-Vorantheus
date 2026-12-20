import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {canViewPatrols} from "../../../../patrol.mjs";
import {patrolDateRange} from "../../../../patrol-execution.mjs";
import {AdminShell} from "../../../components/admin-shell";
import {HistoryFilters,RunHistory} from "../../../guard/patrols/shared";
import type {RunSummary} from "../../../guard/patrols/types";
export const dynamic="force-dynamic";
export default async function Page({searchParams}:{searchParams:Promise<{from?:string;to?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {supabase,user,selected}=await loadContext();
 if(!selected||!canViewPatrols(selected.role))redirect("/account?status=forbidden");
 const range=patrolDateRange(await searchParams),{data,error}=await supabase.rpc("list_patrol_runs",{p_org:selected.id,p_own:false,p_from:range.from,p_to:range.to});
 if(error)throw Error("Could not load patrol history");
 return <AdminShell title="Historial de rondines" description={selected.name} email={user.email??""}><nav className="section-nav"><Link href="/account/patrols" className="nav-link" prefetch={false}>Puntos y recorridos</Link></nav><p className="muted">Consulta avance y resultados de ubicación por punto. Las visitas sin validación GPS se distinguen de la conclusión del recorrido.</p><HistoryFilters range={range} action="/account/patrols/runs"/><RunHistory rows={(data??[]) as RunSummary[]} own={false}/></AdminShell>;
}
