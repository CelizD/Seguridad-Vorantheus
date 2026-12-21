export const INCIDENT_CATEGORIES:Readonly<Record<string,string>>,INCIDENT_SEVERITIES:Readonly<Record<string,string>>,INCIDENT_STATES:Readonly<Record<string,string>>;
export const TITLE_LIMIT:number,DESCRIPTION_LIMIT:number,NOTE_LIMIT:number;
export function validIncident(category:unknown,severity:unknown,title:unknown,description:unknown):boolean;
export function validIncidentTransition(expected:unknown,next:unknown,note:unknown):boolean;
export function incidentState(value:unknown):"all"|"open"|"in_review"|"resolved";
