export const VISITOR_NAME_LIMIT:number;
export const VISITOR_PURPOSES:Readonly<Record<string,string>>;
export function validVisitor(name:unknown,purpose:unknown):boolean;
export function visitorState(state:unknown):"all"|"open"|"closed";
