import Link from "next/link";
import {LOGBOOK_CATEGORIES} from "../../../logbook.mjs";
export type LogbookRow={entry_id:string;shift_id:string;site_name:string;post_name:string;author_name:string;category:string;body:string;recorded_at:string};
export type ShiftOption={shift_id:string;site_name:string;post_name:string;ends_at:string};
export function LogbookRows({rows,page,more,href}:{rows:LogbookRow[];page:number;more:boolean;href:(p:number)=>string}){
 return <><div className="instruction-grid">{rows.length===0?<p className="muted">No hay registros en esta página.</p>:rows.map(r=><article className="card instruction-card" key={r.entry_id+":"+r.shift_id}><span className="state-pill neutral">{LOGBOOK_CATEGORIES[r.category]??r.category}</span><small>{r.site_name} · {r.post_name} · {r.author_name}</small><small>{new Intl.DateTimeFormat("es-MX",{dateStyle:"medium",timeStyle:"short",timeZone:"UTC"}).format(new Date(r.recorded_at))} UTC</small><p style={{whiteSpace:"pre-wrap",overflowWrap:"anywhere"}}>{r.body}</p></article>)}</div>
 <nav className="instruction-pagination" aria-label="Páginas de bitácora">{page>1&&<Link href={href(page-1)} prefetch={false}>Anterior</Link>}{more&&page<5000&&<Link href={href(page+1)} prefetch={false}>Siguiente</Link>}</nav></>;
}
