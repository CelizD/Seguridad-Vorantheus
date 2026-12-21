import {INCIDENT_CATEGORIES,INCIDENT_SEVERITIES,INCIDENT_STATES} from "../../../incidents.mjs";
export type IncidentRow={incident_id:string;site_name:string;post_name:string;category:string;severity:string;title:string;description:string;status:string;reported_at:string};
export function incidentTime(value:string){return new Intl.DateTimeFormat("es-MX",{dateStyle:"medium",timeStyle:"short",timeZone:"UTC"}).format(new Date(value))+" UTC";}
export function IncidentCard({row,children}:{row:IncidentRow;children?:React.ReactNode}){
 return <article className="card instruction-card"><div className="instruction-tags"><span className={"state-pill "+(row.status==="resolved"?"positive":"neutral")}>{INCIDENT_STATES[row.status]}</span><span className={"state-pill "+(row.severity==="high"?"warning":"neutral")}>Prioridad {INCIDENT_SEVERITIES[row.severity]}</span></div>
 <h2>{row.title}</h2><small>{INCIDENT_CATEGORIES[row.category]} · {row.site_name} · {row.post_name}</small><small>{incidentTime(row.reported_at)}</small><p style={{whiteSpace:"pre-wrap",overflowWrap:"anywhere"}}>{row.description}</p>{children}</article>;
}
