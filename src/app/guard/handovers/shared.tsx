import type {MasterMeta} from "../../../handover-master-meta.mjs";
export type HandoverRow={handover_id:string;site_name:string;post_name:string;outgoing_shift_id:string;incoming_shift_id:string;outgoing_name:string;incoming_name:string;prepared_at:string;received_at:string|null;logbook_count:number;open_visitor_count:number;open_incident_count:number};
export function handoverTime(value:string){return new Intl.DateTimeFormat("es-MX",{dateStyle:"medium",timeStyle:"short",timeZone:"UTC"}).format(new Date(value))+" UTC";}
export function HandoverCard({row,children}:{row:HandoverRow;children?:React.ReactNode}){
 return <article className="card instruction-card"><span className={"state-pill "+(row.received_at?"positive":"neutral")}>{row.received_at?"Recibido preliminar":"Pendiente de confirmación"}</span><h2>{row.site_name} · {row.post_name}</h2><p>Entrega: {row.outgoing_name} · Recibe: {row.incoming_name}</p><small>Preparado: {handoverTime(row.prepared_at)}</small>{row.received_at&&<small>Recibido: {handoverTime(row.received_at)}</small>}<ul><li>Entradas de bitácora: {row.logbook_count}</li><li>Visitantes presentes: {row.open_visitor_count}</li><li>Incidentes abiertos o en revisión: {row.open_incident_count}</li></ul><p className="hint">Conteos al preparar el relevo, pueden cambiar después.</p>{children}</article>;
}

export type PhotoSide="outgoing"|"incoming";
export type PhotoStatus={handover_id:string;outgoing_photo:boolean;incoming_photo:boolean;own_side:PhotoSide|null};
export function HandoverPhotos({organization,handover,status,own,configured,consolidated=false}:{organization:string;handover:string;status:PhotoStatus|undefined;own:boolean;configured:boolean;consolidated?:boolean}){
 if(!status)return <p className="muted">Estado de fotografías no disponible.</p>;
 const sides:PhotoSide[]=["outgoing","incoming"];
 return <ul aria-label="Fotografías del relevo">{sides.map(side=>{
  const present=side==="outgoing"?status.outgoing_photo:status.incoming_photo;
  const href="/api/guard/handover-photo?"+new URLSearchParams({org:organization,handover,side,own:String(own)});
  return <li key={side}>{side==="outgoing"?"Foto saliente":"Foto entrante"}: {present?(consolidated?"consolidada en PDF":"confirmada"):"pendiente"}{present&&!consolidated&&configured&&(!own||status.own_side===side)&&<> · <a href={href} download>Descargar</a></>}</li>;
 })}</ul>;
}

export type SignatureStatus={handover_id:string;outgoing_signed_at:string|null;incoming_signed_at:string|null};
export function HandoverSignatures({status}:{status:SignatureStatus|undefined}){
 if(!status)return <p className="muted">Estado de firmas no disponible.</p>;
 return <ul aria-label="Firmas del relevo"><li>Firma saliente: {status.outgoing_signed_at?handoverTime(status.outgoing_signed_at):"pendiente"}</li><li>Firma entrante: {status.incoming_signed_at?handoverTime(status.incoming_signed_at):"pendiente"}</li></ul>;
}

export type MasterStatus={handover_id:string;ready:boolean;report:MasterMeta|null};
