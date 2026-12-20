import type {Metadata} from "next";
import {redirect} from "next/navigation";
import Link from "next/link";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {canReadInstructions,instructionPage,INSTRUCTION_PAGE_SIZE} from "../../../instructions.mjs";
import {InstructionReader} from "./reader";
import type {OwnInstruction} from "../../account/instructions/types";
export const dynamic="force-dynamic";
export const metadata:Metadata={title:"Mis consignas | Seguridad Vorantheus",manifest:"/guard-assets/manifest.webmanifest"};
export default async function Page({searchParams}:{searchParams:Promise<{page?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {supabase,user,selected}=await loadContext();
 if(!selected||!canReadInstructions(selected.role))redirect("/account?status=forbidden");
 const page=instructionPage((await searchParams).page);
 const {data,error}=await supabase.rpc("list_my_instructions",{p_org:selected.id,p_offset:(page-1)*INSTRUCTION_PAGE_SIZE});
 if(error)throw Error("Could not load instructions");
 const rows=(data??[]) as OwnInstruction[];
 return <main className="guard-shell"><header className="guard-header"><div className="brand"><span className="brand-mark">V</span>Seguridad Vorantheus</div><Link href="/guard" className="guard-link" prefetch={false}>Operación</Link></header>
 <div className="guard-main"><div className="guard-heading"><div><h1>Mis consignas</h1><p className="muted">{selected.name}</p></div></div><InstructionReader key={user.id+":"+selected.id+":"+page} userId={user.id} organizationId={selected.id} rows={rows.slice(0,INSTRUCTION_PAGE_SIZE)} page={page} more={rows.length>INSTRUCTION_PAGE_SIZE}/></div></main>;
}
