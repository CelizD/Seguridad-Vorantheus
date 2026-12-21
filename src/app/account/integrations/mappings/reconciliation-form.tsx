"use client";
import {useActionState,useState} from "react";
import {reconcileDraft} from "../actions";
import type {ReconciliationState} from "../../../../integrations.mjs";
type Props={org:string;site:string;draft:string;plant:string;initialRequest:string};
const labels={no_data:"Sin datos elegibles",matched:"Coincidencia completa",differences:"Diferencias detectadas"};
export function ReconciliationForm(props:Props){
 const [request,setRequest]=useState(props.initialRequest);
 return <RequestForm key={request} {...props} request={request} onNew={()=>setRequest(crypto.randomUUID())}/>;
}
function RequestForm({org,site,draft,plant,request,onNew}:Props&{request:string;onNew:()=>void}){
 const [state,action,pending]=useActionState<ReconciliationState,FormData>(reconcileDraft,{});
 const [references,setReferences]=useState("");
 const r=state.receipt;
 return <section className="card"><h2>Reconciliación simulada</h2><p>Introduce un inventario ficticio de hasta 100 referencias distintas para la planta {plant}. Una referencia por línea; vacío simula un inventario sin activos.</p>
 <form action={action} className="form"><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={site}/><input type="hidden" name="draft" value={draft}/><input type="hidden" name="plant" value={plant}/><input type="hidden" name="request" value={request}/>
 <label>Referencias ficticias<textarea name="references" maxLength={4000} rows={5} value={references} onChange={e=>setReferences(e.target.value)} readOnly={pending||Boolean(r)} placeholder="SIM-ASSET-01"/></label>
 <label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Confirmo usar exclusivamente datos sintéticos, sin conexión.</label><button disabled={pending||Boolean(r)}>{pending?"Reconciliando…":"Ejecutar prueba"}</button>
 <button type="button" className="secondary" disabled={pending} onClick={onNew}>Preparar nueva prueba</button></form>
 {state.error&&<p role="alert" className="notice">{state.error}</p>}
 {r&&<div role="status" className="notice"><strong>{labels[r.status]}</strong><dl><dt>Mapeos locales elegibles</dt><dd>{r.local_count}</dd><dt>Referencias ficticias recibidas</dt><dd>{r.input_count}</dd><dt>Coincidencias</dt><dd>{r.matched_count}</dd><dt>Faltantes en lote</dt><dd>{r.missing_count}</dd><dt>Desconocidas o no elegibles</dt><dd>{r.unknown_count}</dd><dt>Mapeos retirados excluidos</dt><dd>{r.retired_count}</dd></dl><p>Recibo: {r.run_id} · {r.evaluated_at}</p><p>Sandbox. Sin intercambio ni efectos.</p></div>}
 </section>;
}
