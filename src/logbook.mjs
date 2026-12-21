export const LOGBOOK_CATEGORIES=Object.freeze({routine:"Rutina",observation:"Observación",handover_note:"Nota de relevo"});
export const LOGBOOK_LIMIT=2000;
export const canWriteLogbook=role=>role==="guard"||role==="supervisor";
export const canViewTeamLogbook=role=>["owner","admin","supervisor"].includes(role);
export function validLogbookContent(category,body){
 return typeof category==="string"&&Object.hasOwn(LOGBOOK_CATEGORIES,category)&&typeof body==="string"&&Array.from(body.trim()).length>0&&Array.from(body.trim()).length<=LOGBOOK_LIMIT;
}
