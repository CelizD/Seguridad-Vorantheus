"use client";
import { useState } from "react";
import { saveRoute } from "./actions";
import { movePoint,MAX_PATROL_STEPS } from "../../../patrol.mjs";
import type {Point,Post,PatrolRoute} from "./types";
export function RouteEditor({organization,site,points,posts,route}:{organization:string;site:string;points:Point[];posts:Post[];route?:PatrolRoute}){
 const [selected,setSelected]=useState<string[]>(route?.point_ids??[]),[choice,setChoice]=useState("");
 const byId=new Map(points.map(p=>[p.point_id,p])),options=points.filter(p=>p.active&&!selected.includes(p.point_id));
 const usable=selected.length>0&&selected.every(id=>byId.get(id)?.active);
 return <form action={saveRoute} className="form route-editor">
  <input type="hidden" name="organization" value={organization}/><input type="hidden" name="site" value={site}/>
  <input type="hidden" name="route" value={route?.route_id??""}/><input type="hidden" name="expected" value={route?.revision_id??""}/>
  {route?<><input type="hidden" name="post" value={route.post_id}/><label>Puesto<input disabled value={route.post_name}/></label></>:<label>Puesto<select name="post" required defaultValue=""><option value="">Seleccionar</option>{posts.map(p=><option key={p.id} value={p.id}>{p.name}</option>)}</select></label>}
  <label>Nombre del recorrido<input name="name" required maxLength={100} defaultValue={route?.name??""}/></label>
  <label>Frecuencia prevista (minutos)<input type="number" name="interval" required min={15} max={480} defaultValue={route?.interval_minutes??60}/></label>
  <div className="route-point-picker"><label>Agregar punto<select value={choice} onChange={e=>setChoice(e.target.value)} disabled={selected.length>=MAX_PATROL_STEPS||!options.length}><option value="">Seleccionar</option>{options.map(p=><option key={p.point_id} value={p.point_id}>{p.point_code} · {p.name}</option>)}</select></label><button type="button" className="secondary" disabled={!choice||selected.length>=MAX_PATROL_STEPS} onClick={()=>{if(options.some(p=>p.point_id===choice))setSelected(old=>[...old,choice]);setChoice("");}}>Agregar</button></div>
  <p className="muted">Orden del recorrido · {selected.length}/{MAX_PATROL_STEPS} puntos</p>
  <ol className="route-steps">{selected.map((id,i)=>{const p=byId.get(id);return <li key={id}><input type="hidden" name="point" value={id}/><div><strong>{p?p.point_code+" · "+p.name:route?.point_labels[i]??"Punto no disponible"}</strong>{!p?.active&&<small className="shift-review">Inactivo; retíralo de la revisión.</small>}</div><div className="step-buttons"><button type="button" className="secondary" aria-label={"Subir punto "+(i+1)} disabled={i===0} onClick={()=>setSelected(old=>movePoint(old,i,-1))}>↑</button><button type="button" className="secondary" aria-label={"Bajar punto "+(i+1)} disabled={i===selected.length-1} onClick={()=>setSelected(old=>movePoint(old,i,1))}>↓</button><button type="button" className="secondary" aria-label={"Quitar punto "+(i+1)} onClick={()=>setSelected(old=>old.filter(x=>x!==id))}>Quitar</button></div></li>;})}</ol>
  <button disabled={!usable||(!route&&!posts.length)}>{route?"Guardar nueva revisión":"Crear recorrido desactivado"}</button>
 </form>;
}
