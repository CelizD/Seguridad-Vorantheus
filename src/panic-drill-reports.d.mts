export function validDrillReportRange(from:unknown,until:unknown):boolean;
export function defaultDrillReportRange(now?:number):{from:string;until:string};
export const DRILL_COUNT_KEYS:readonly string[];
export const DRILL_AVG_KEYS:readonly string[];
export function validDrillMetricsExport(data:unknown,org:string,site:string,from:string,until:string):boolean;
