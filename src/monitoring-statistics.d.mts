export type StatisticsField="scheduled"|"confirmed"|"late_confirmed"|"absent"|"patrol_completed"|"patrol_incomplete"|"patrol_in_progress"|"incidents_reported";
export type StatisticsDay=Record<StatisticsField,number>&{day:string};
export const STATISTICS_FIELDS:readonly StatisticsField[];
export function statisticsDays(value:unknown):7|30;
export function statisticsTotals(rows:StatisticsDay[]):Record<StatisticsField,number>;
export function percent(n:number,d:number):number|null;
