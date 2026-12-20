import { SHIFT_STATUS,LOCATION_STATUS,requiresReview,shiftRange,validDateRange } from "../../../attendance.mjs";
import { cancelShift } from "./actions";
import { AttendanceControls } from "./attendance-button";
export type Shift={
 shift_id:string;user_id:string;display_name:string;employee_number:string;site_name:string;post_name:string;
 starts_at:string;ends_at:string;time_zone:string;grace_minutes:number;shift_status:string;
 check_in_at:string|null;check_out_at:string|null;entry_status:string|null;late_minutes:number|null;worked_minutes:number|null;
 location_required:boolean;in_location:string|null;out_location:string|null;in_distance_m:number|null;out_distance_m:number|null;in_accuracy_m:number|null;out_accuracy_m:number|null;
 attendance_available:boolean;can_check_in:boolean;can_check_out:boolean;can_cancel:boolean;
 in_source:string|null;out_source:string|null;in_received_at:string|null;out_received_at:string|null;
};
export type Range={from:string;to:string;invalid:boolean};
export function resolveRange(query:{from?:string;to?:string}):Range{
 const fallback=shiftRange();
 if(query.from===undefined&&query.to===undefined)return {...fallback,invalid:false};
 return validDateRange(query.from,query.to)?{from:query.from!,to:query.to!,invalid:false}:{...fallback,invalid:true};
}
export function ShiftFilters({range,action}:{range:Range;action:string}){
 return <section className="card section-card"><form className="shift-filters" action={action} method="get"><label>Desde<input type="date" name="from" required defaultValue={range.from}/></label><label>Hasta<input type="date" name="to" required defaultValue={range.to}/></label><button>Consultar</button></form>{range.invalid&&<p role="alert" className="notice">Intervalo inválido. Mostrando el periodo inicial (máximo 62 días de diferencia).</p>}</section>;
}
export function formatShiftTime(value:string|null,zone:string){
 return value?new Intl.DateTimeFormat("es-MX",{dateStyle:"short",timeStyle:"short",timeZone:zone}).format(new Date(value)):"—";
}
function LocationLabel({state,distance,accuracy}:{state:string|null;distance:number|null;accuracy:number|null}){
 if(!state)return null;
 return <div><span className={"state-pill "+(requiresReview(state)?"warning":state==="inside"?"positive":"neutral")}>{LOCATION_STATUS[state]??state}</span>{distance!==null&&accuracy!==null&&<small className="muted"> · {distance} m del punto; precisión ±{accuracy} m</small>}{requiresReview(state)&&<small className="shift-review">Revisar evidencia</small>}</div>;
}
export function ShiftList({rows,org,actor,own,manager,range}:{rows:Shift[];org:string;actor:string;own:boolean;manager:boolean;range:Range}){
 const bounded=rows.slice(0,500);
 return <>
 {rows.length>500&&<p className="notice" role="alert">Hay más de 500 turnos. Reduce el periodo para consultarlos todos.</p>}
 {!bounded.length&&<section className="card"><h2>Sin turnos en este periodo</h2><p className="muted">Cambia las fechas o consulta al administrador.</p></section>}
 <div className="shift-grid">{bounded.map(s=><section className="card shift-card" key={s.shift_id}>
  <div className="split-title"><h2>{s.site_name}</h2><span className={"state-pill "+(["completed","in_progress"].includes(s.shift_status)?"positive":["absent","late_pending","checkout_pending"].includes(s.shift_status)?"warning":"neutral")}>{SHIFT_STATUS[s.shift_status]}</span></div>
  <p className="muted">{s.post_name}{!own?" · "+s.display_name+" ("+s.employee_number+")":""}</p>
  <div className="shift-schedule"><div><small>Inicio programado</small><strong>{formatShiftTime(s.starts_at,s.time_zone)}</strong></div><div><small>Fin programado</small><strong>{formatShiftTime(s.ends_at,s.time_zone)}</strong></div></div>
  <small className="muted">{s.time_zone} · Tolerancia {s.grace_minutes} min</small>
  {!s.attendance_available&&s.shift_status!=="completed"&&s.shift_status!=="cancelled"&&<p className="shift-review">Personal o asignación no vigente. Revisar con administración.</p>}
  <div className="shift-attendance"><div><small>Entrada registrada</small><strong>{formatShiftTime(s.check_in_at,s.time_zone)}</strong>
  {s.in_source==="offline_reviewed"&&<small className="shift-review">Hora declarada y revisada · recibida {formatShiftTime(s.in_received_at,s.time_zone)}</small>}
  {s.entry_status&&<small>{s.entry_status==="late"?"Retardo: "+s.late_minutes+" min desde inicio":"Dentro de tolerancia"}</small>}
  <LocationLabel state={s.in_location} distance={s.in_distance_m} accuracy={s.in_accuracy_m}/></div>
  <div><small>Salida registrada</small><strong>{formatShiftTime(s.check_out_at,s.time_zone)}</strong>{s.out_source==="offline_reviewed"&&<small className="shift-review">Hora declarada y revisada · recibida {formatShiftTime(s.out_received_at,s.time_zone)}</small>}<LocationLabel state={s.out_location} distance={s.out_distance_m} accuracy={s.out_accuracy_m}/></div></div>
  {s.worked_minutes!==null&&<p><strong>{Math.floor(s.worked_minutes/60)} h {s.worked_minutes%60} min</strong> de tiempo transcurrido entre marcas.</p>}
  {own&&<AttendanceControls shift={s.shift_id} startsAt={s.starts_at} endsAt={s.ends_at} locationRequired={s.location_required} confirmedIn={Boolean(s.check_in_at)} confirmedOut={Boolean(s.check_out_at)} available={s.attendance_available} cancelled={s.shift_status==="cancelled"}/>}
  {manager&&s.can_cancel&&<form className="inline-form" action={cancelShift}><input type="hidden" name="organization" value={org}/><input type="hidden" name="shift" value={s.shift_id}/><input type="hidden" name="from" value={range.from}/><input type="hidden" name="to" value={range.to}/><button className="secondary">Cancelar turno sin marcas</button></form>}
 </section>)}</div>
 </>;
}
