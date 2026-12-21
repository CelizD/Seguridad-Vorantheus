export const LOGBOOK_CATEGORIES:Readonly<Record<string,string>>;
export const LOGBOOK_LIMIT:number;
export function canWriteLogbook(role:unknown):boolean;
export function canViewTeamLogbook(role:unknown):boolean;
export function validLogbookContent(category:unknown,body:unknown):boolean;
