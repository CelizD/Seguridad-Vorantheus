import {redirect} from "next/navigation";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {canViewTeamLogbook} from "../../../logbook.mjs";
import {instructionPage} from "../../../instructions.mjs";
import {AdminShell} from "../../components/admin-shell";
import {LogbookRows,type LogbookRow} from "../../guard/logbook/shared";
export const dynamic="force-dynamic";
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;page?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext();
 if(!selected||!canViewTeamLogbook(selected.role))redirect("/account?status=forbidden");
 const query=await searchParams,page=instructionPage(query.page);
 const {data:sites,error}=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name");
 if(error)throw Error("Could not load sites");
 const site=(sites??[]).find(s=>s.id===query.site)??sites?.[0];
 let rows:LogbookRow[]=[];
 if(site){const result=await supabase.rpc("list_logbook_entries",{p_org:selected.id,p_site:site.id,p_own:false,p_offset:(page-1)*20});if(result.error)throw Error("Could not load logbook");rows=result.data??[];}
 return <AdminShell title="Bitácora digital" description={selected.name+" · Historial por instalación"} email={user.email??""}>
 {site?<><section className="card"><form className="shift-filters" method="get"><label>Instalación<select name="site" defaultValue={site.id}>{(sites??[]).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><button>Consultar</button></form></section>
 <LogbookRows rows={rows.slice(0,20)} page={page} more={rows.length>20} href={n=>"/account/logbook?"+new URLSearchParams({site:site.id,page:String(n)})}/></>:<p>No hay instalaciones disponibles.</p>}
 </AdminShell>;
}
