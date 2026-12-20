export const LABELS_PER_PAGE:number;
export const labelCsp:string;
export type PrintRow={point_id:string;point_code:string;name:string;site_name:string;code:string;issued_at:string};
export function escapeLabel(value:unknown):string;
export function patrolQrPng(code:string):Promise<string>;
export function renderPatrolLabelSheet(rows:PrintRow[],siteId:string):Promise<string>;
