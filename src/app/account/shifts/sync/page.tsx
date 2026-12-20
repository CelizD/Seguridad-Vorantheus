import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {canSuperviseShifts,canManageShifts,canMarkAttendance} from "../../../../attendance.mjs";
import {SYNC_LABELS,SYNC_REASON_LABELS} from "../../../../attendance-queue.mjs";
import {AdminShell} from "../../../components/admin-shell";
import {reviewAttendance} from "../actions";
import {formatShiftTime} from "../shared";
import type {Operation} from "../operation-types";
export const dynamic="force-dynamic";
const messages:Record<string,string>={confirmed:"Marca aprobada y registrada en asistencia.",rejected:"Evidencia rechazada; se conserva su historial.",conflict:"No se pudo aprobar por un conflicto operativo. Revisa el motivo.",failed:"No se pudo guardar la decisión.",invalid:"Solicitud inválida.",selection:"Cambió la empresa seleccionada."};
export default async function SyncPage({searchParams}:{searchParams:Promise<{own?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {supabase,user,selected}=await loadContext(),query=await searchParams;
 if(!selected)redirect("/account?status=forbidden");
 const own=query.own==="true"||!canSuperviseShifts(selected.role);
 if((own&&!canMarkAttendance(selected.role))||(!own&&!canSuperviseShifts(selected.role)))redirect("/account?status=forbidden");
 const {data,error}=await supabase.rpc("list_attendance_operations",{p_org:selected.id,p_own:own});
 if(error)throw Error("Could not load operation receipts");
 const rows:Operation[]=data??[],manager=!own&&canManageShifts(selected.role);
 return <AdminShell title={own?"Mis recibos de asistencia":"Revisión de asistencia"} description={selected.name} email={user.email??""}>
  <nav className="section-nav"><Link className="nav-link" href={own?"/account/shifts/mine":"/account/shifts"} prefetch={false}>Volver a turnos</Link></nav>
  <p className="muted">Las capturas offline o entregadas tarde son evidencia, no marcas oficiales. Revisa la hora declarada y la hora de recepción. Solo administración puede aprobar o rechazar; no se permite sobrescribir una marca existente.</p>
  {typeof query.status==="string"&&Object.hasOwn(messages,query.status)&&<p className="notice" role="status">{messages[query.status]}</p>}
  {rows.length>500&&<p className="notice">Se muestran hasta 500 recibos, con revisiones y conflictos primero.</p>}
  {!rows.length&&<section className="card"><h2>Sin recibos</h2></section>}
  <div className="shift-grid">{rows.slice(0,500).map(r=><section className="card shift-card" key={r.operation_id}>
    <div className="split-title"><h2>{r.kind==="in"?"Entrada":"Salida"} · {r.site_name}</h2><span className={"state-pill "+(r.status==="confirmed"?"positive":"warning")}>{SYNC_LABELS[r.status]}</span></div>
    <p className="muted">{r.post_name}{own?"":" · "+r.display_name+" ("+r.employee_number+")"}</p>
    <div className="shift-schedule"><div><small>Capturada (reloj dispositivo)</small><strong>{formatShiftTime(r.captured_at,r.time_zone)}</strong></div><div><small>Recibida (servidor)</small><strong>{formatShiftTime(r.received_at,r.time_zone)}</strong></div></div>
    <small className="muted">{r.time_zone} · {SYNC_REASON_LABELS[r.reason]??r.reason}</small>
    {r.decided_at&&<p className="muted">Última revisión: {formatShiftTime(r.decided_at,r.time_zone)}</p>}
    <small className="id-line">Recibo {r.operation_id}</small>
    {manager&&["pending_review","conflict"].includes(r.status)&&<form className="inline-form" action={reviewAttendance}><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="operation" value={r.operation_id}/><button name="decision" value="approve">Aprobar hora declarada</button><button className="secondary" name="decision" value="reject">Rechazar evidencia</button></form>}
   </section>)}</div>
 </AdminShell>;
}
