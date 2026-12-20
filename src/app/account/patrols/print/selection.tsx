"use client";
import {useState} from "react";
import {MAX_PRINT_LABELS} from "../../../../patrol.mjs";
import type {Point} from "../types";
export function PrintSelection({site,points}:{site:string;points:Point[]}){
 const [selected,setSelected]=useState<string[]>([]);
 const select=(id:string,checked:boolean)=>setSelected(old=>checked?(old.length<MAX_PRINT_LABELS?[...old,id]:old):old.filter(x=>x!==id));
 return <section className="card section-card"><div className="split-title"><h2>Selecciona etiquetas</h2><span className="state-pill neutral">{selected.length}/{MAX_PRINT_LABELS}</span></div>
 {!points.length?<p className="muted">No hay puntos activos.</p>:<>
 <div className="inline-form"><button type="button" className="secondary" onClick={()=>setSelected(points.slice(0,MAX_PRINT_LABELS).map(p=>p.point_id))}>Seleccionar {Math.min(points.length,MAX_PRINT_LABELS)}</button><button type="button" className="secondary" onClick={()=>setSelected([])}>Limpiar selección</button></div>
 <form action="/account/patrols/print/sheet" method="get" target="_blank" rel="noopener" className="form"><input type="hidden" name="site" value={site}/>
 <div className="print-points">{points.map(p=><label className="check-label" key={p.point_id}><input type="checkbox" name="point" value={p.point_id} checked={selected.includes(p.point_id)} disabled={!selected.includes(p.point_id)&&selected.length>=MAX_PRINT_LABELS} onChange={e=>select(p.point_id,e.target.checked)}/>{p.point_code} · {p.name}</label>)}</div>
 <button disabled={!selected.length}>Preparar {selected.length} etiquetas</button></form></>}
 </section>;
}
