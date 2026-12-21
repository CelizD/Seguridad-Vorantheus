export const VISITOR_REPORT_STATES:readonly string[];
export function validVisitorReportRange(from:unknown,until:unknown):boolean;
export function visitorReportState(v:unknown):string|null;
export function defaultVisitorReportRange(now?:number):{from:string;until:string};
