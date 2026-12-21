export type AuditEvent = {id:string;organization_id:string|null;scope:string;actor_user_id:string|null;action:string;entity_type:string;entity_id:string;details:Record<string,unknown>;occurred_at:string};
const entityLabels:Record<string,string>={organizations:"Empresa",platform_staff:"Personal de Staff",organization_members:"Miembro",organization_modules:"Módulo",site_assignments:"Asignación de instalación",organization_invitations:"Invitación",clients:"Cliente",sites:"Instalación",posts:"Puesto",work_shifts:"Turno",attendance_events:"Marca de asistencia",attendance_operations:"Recibo de sincronización",patrol_points:"Punto de control",patrol_point_codes:"Etiqueta QR",patrol_routes:"Recorrido",patrol_route_revisions:"Revisión del recorrido",patrol_runs:"Rondín",patrol_visits:"Visita a punto",patrol_evidence:"Evidencia temporal",patrol_reports:"PDF de rondín",operational_instructions:"Consigna operativa",instruction_revisions:"Versión de consigna",instruction_receipts:"Confirmación de lectura",attendance_site_locations:"Ubicación de asistencia",personnel_profiles:"Expediente",personnel_posts:"Asignación de puesto",personnel_credentials:"Credencial"};
const actionLabels:Record<string,string>={insert:"Creación",update:"Actualización",delete:"Eliminación"};
const fieldLabels:Record<string,string>={status:"Estado",previous_status:"Estado anterior",role:"Rol",previous_role:"Rol anterior",plan:"Plan",previous_plan:"Plan anterior",enabled:"Habilitado",previous_enabled:"Habilitado antes",user_id:"Usuario",accepted:"Aceptada",revoked:"Revocada"};
export function AuditList({events,showOrg=false}: {events:AuditEvent[];showOrg?:boolean}) {
  if(!events.length) return <p className="muted">No hay eventos registrados todavía.</p>;
  return <div className="table-wrap"><table className="admin-table"><thead><tr><th>Fecha UTC</th><th>Acción</th><th>Entidad</th><th>Actor</th>{showOrg&&<th>Empresa</th>}<th>Detalle</th></tr></thead><tbody>{events.map(event=><tr key={event.id}>
    <td>{new Date(event.occurred_at).toLocaleString("es-MX",{timeZone:"UTC",dateStyle:"short",timeStyle:"short"})}</td>
    <td>{actionLabels[event.action]??event.action}</td>
    <td><strong>{entityLabels[event.entity_type]??event.entity_type}</strong><small className="id-line">{event.entity_id}</small></td>
    <td><span className="id-line">{event.actor_user_id??"Sistema"}</span></td>{showOrg&&<td><span className="id-line">{event.organization_id??"Plataforma"}</span></td>}
    <td><dl className="audit-details">{Object.entries(event.details??{}).map(([key,value])=><div key={key}><dt>{fieldLabels[key]??key}</dt><dd>{typeof value==="boolean"?(value?"Sí":"No"):String(value)}</dd></div>)}</dl></td>
  </tr>)}</tbody></table></div>;
}
