export const MONITORING_PAGE_SIZE=50;
export function canViewMonitoring(role){return ["owner","admin","supervisor","monitor"].includes(role);}
export function monitoringPage(value){
 if(typeof value!=="string"||!/^\d{1,4}$/.test(value))return 1;
 const n=Number(value);return Number.isInteger(n)&&n>=1&&n<=2001?n:1;
}
