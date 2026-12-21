export const STATISTICS_FIELDS=Object.freeze(["scheduled","confirmed","late_confirmed","absent","patrol_completed","patrol_incomplete","patrol_in_progress","incidents_reported"]);
export function statisticsDays(value){return value==="30"?30:7;}
export function statisticsTotals(rows){
 const sums=Object.fromEntries(STATISTICS_FIELDS.map(k=>[k,0]));
 for(const row of rows)for(const key of STATISTICS_FIELDS){const value=row[key];if(!Number.isSafeInteger(value)||value<0||!Number.isSafeInteger(sums[key]+value))throw Error("Invalid statistics count");sums[key]+=value;}
 return sums;
}
export function percent(n,d){return Number.isSafeInteger(n)&&Number.isSafeInteger(d)&&n>=0&&d>0&&n<=d?Math.round(n/d*1000)/10:null;}
