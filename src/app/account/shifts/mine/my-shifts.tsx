import Link from "next/link";
import { redirect } from "next/navigation";
import { authConfig } from "../../../../lib/config";
import { loadContext } from "../../../../lib/context";
import { canMarkAttendance } from "../../../../attendance.mjs";
import { canUseGuardWorkspace } from "../../../../guard-queue.mjs";
import { AdminShell } from "../../../components/admin-shell";
import { resolveRange,ShiftFilters,ShiftList,type Shift } from "../shared";
export async function MyShifts({searchParams,inGuard=false}:{searchParams:Promise<{from?:string;to?:string}>;inGuard?:boolean}){
 if(!authConfig())redirect("/?status=config");
 const {supabase,user,selected}=await loadContext();
 if(!selected||!canMarkAttendance(selected.role))redirect("/account?status=forbidden");
 if(inGuard&&!canUseGuardWorkspace(selected.role))redirect("/account?status=forbidden");
 const range=resolveRange(await searchParams);
 const {data,error}=await supabase.rpc("list_work_shifts",{p_org:selected.id,p_from:range.from,p_to:range.to,p_own:true});
 if(error)throw new Error("Could not load own shifts");
 const rows:Shift[]=data??[];
 return <AdminShell title="Mis turnos" description={selected.name} email={user.email??""}>
  <nav className="section-nav">{canUseGuardWorkspace(selected.role)&&<Link className="nav-link" href="/guard" prefetch={false}>Volver a operación</Link>}{selected.role==="supervisor"&&<Link className="nav-link" href="/account/shifts" prefetch={false}>Supervisión</Link>}</nav>
  <p className="muted">Marca tu entrada desde 60 minutos antes del inicio y antes del fin. Cierra tu turno anterior antes de iniciar otro. Se requiere conexión; el servidor confirma la hora real. Actualiza con Consultar si acaba de iniciar tu ventana de entrada. Consulta fechas anteriores si tienes una salida pendiente.</p>
  <ShiftFilters range={range} action={inGuard?"/guard/shifts":"/account/shifts/mine"}/>
  <ShiftList rows={rows} org={selected.id} actor={user.id} own={true} manager={false} range={range}/>
 </AdminShell>;
}
