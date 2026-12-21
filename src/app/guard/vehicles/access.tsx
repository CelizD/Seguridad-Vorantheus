"use client";
import {useActionState,useState} from "react";
import {VEHICLE_TYPES,VEHICLE_USAGES,normalizeVehiclePlate} from "../../../vehicles.mjs";
import {validateAccess,registerEntry,type AccessState} from "./actions";
type Visitor={visit_id:string;visitor_name:string};
const initial:AccessState={status:"idle"};
const messages:Record<string,string>={visitor_required:"Esta clasificación requiere una visita presente. Selecciona una y vuelve a verificar.",unavailable:"Vehículo o visita no disponible para este puesto.",invalid:"Revisa los datos.",forbidden:"El turno o los permisos dejaron de estar disponibles.",failed:"No se pudo verificar. Intenta de nuevo."};
export function VehicleAccess({organization,shift,visitors}:{organization:string;shift:string;visitors:Visitor[]}){
 const [state,action,pending]=useActionState(validateAccess,initial),[plate,setPlate]=useState(""),[country,setCountry]=useState("MX"),[region,setRegion]=useState(""),[visit,setVisit]=useState("");
 const normalized=normalizeVehiclePlate(plate,country,region),current=normalized&&state.plate===normalized.plate&&state.country===normalized.country&&state.region===normalized.region&&state.visit===visit;
 return <section className="card"><h2>Validar acceso</h2><form action={action} className="form">
 <input type="hidden" name="organization" value={organization}/><input type="hidden" name="shift" value={shift}/>
 <label>Matrícula<input name="plate" value={plate} onChange={e=>setPlate(e.target.value)} required maxLength={24} autoComplete="off" spellCheck={false}/></label><label>País (código)<input name="country" value={country} onChange={e=>setCountry(e.target.value)} required maxLength={2}/></label><label>Región emisora<input name="region" value={region} onChange={e=>setRegion(e.target.value)} required maxLength={12} placeholder="BC" autoComplete="off"/></label>
 <label>Visita presente<select name="visit" value={visit} onChange={e=>setVisit(e.target.value)}><option value="">Sin vínculo</option>{visitors.map(v=><option key={v.visit_id} value={v.visit_id}>{v.visitor_name} · {v.visit_id.slice(0,8)}</option>)}</select></label><p className="hint">Obligatoria para vehículos de visitante. La consulta no autoriza el ingreso.</p><button disabled={pending}>{pending?"Verificando…":"Verificar acceso"}</button></form>
 {!pending&&messages[state.status]&&<p role="status" className="notice">{messages[state.status]}</p>}
 {!pending&&state.status==="eligible"&&current&&<article className="shift-card"><strong>Última consulta: {state.plate} · {state.country}/{state.region}</strong><p>{VEHICLE_TYPES[state.type??""]} · {VEHICLE_USAGES[state.usage??""]}</p><p>{state.visit?(visitors.find(v=>v.visit_id===state.visit)?.visitor_name??"Visita vinculada"):"Sin visita vinculada"} · Se revalidará al confirmar.</p>
 <form action={registerEntry} className="form"><input type="hidden" name="organization" value={organization}/><input type="hidden" name="shift" value={shift}/><input type="hidden" name="request" value={state.request}/><input type="hidden" name="plate" value={state.plate}/><input type="hidden" name="country" value={state.country}/><input type="hidden" name="region" value={state.region}/><input type="hidden" name="visit" value={state.visit??""}/>
 <label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Verifiqué la identidad y autorización conforme al procedimiento del puesto y confirmo la entrada física.</label><button>Confirmar entrada</button></form></article>}</section>;
}
