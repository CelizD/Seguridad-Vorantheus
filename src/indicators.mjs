// F17.01: fixed, versioned definitions. No values, personal records or predictions.
export const canReadIndicators=role=>role==="owner"||role==="admin";
export const INDICATOR_DEFINITIONS=Object.freeze({
 coverage_gap_posts:Object.freeze({source_module:"monitoring",unit:"count",temporal_kind:"snapshot",label:"Puestos con cobertura insuficiente",definition:"Cantidad de puestos con dotación mínima configurada y cobertura confirmada inferior al objetivo en el instante de consulta."}),
 maintenance_open_count:Object.freeze({source_module:"equipment",unit:"count",temporal_kind:"snapshot",label:"Mantenimientos abiertos",definition:"Cantidad de registros de mantenimiento iniciados y no finalizados en el instante de consulta."}),
 patrol_completion_pct:Object.freeze({source_module:"monitoring",unit:"percent",temporal_kind:"period",label:"Rondines completados",definition:"Rondines completados ÷ (completados + incompletos) × 100, por inicio UTC. Excluye los que siguen en curso; los de turno cerrado se consideran incompletos. Denominador cero: sin datos."})
});
export function validIndicatorCatalog(x){
 const keys=["metric_key","definition_version","source_module","unit","temporal_kind","source_enabled"];
 if(!Array.isArray(x)||x.length!==Object.keys(INDICATOR_DEFINITIONS).length)return false;
 const seen=new Set();
 for(const r of x){
  if(!r||typeof r!=="object"||Array.isArray(r)||Object.keys(r).length!==keys.length||!keys.every(k=>Object.hasOwn(r,k))||typeof r.metric_key!=="string"||!Object.hasOwn(INDICATOR_DEFINITIONS,r.metric_key)||seen.has(r.metric_key))return false;
  const d=INDICATOR_DEFINITIONS[r.metric_key];
  if(r.definition_version!==1||r.source_module!==d.source_module||r.unit!==d.unit||r.temporal_kind!==d.temporal_kind||typeof r.source_enabled!=="boolean")return false;
  seen.add(r.metric_key);
 }
 // Both monitoring definitions must agree in the same database snapshot.
 return x.filter(r=>r.source_module==="monitoring").every(r=>r.source_enabled===x.find(v=>v.source_module==="monitoring").source_enabled);
}

export const indicatorDays=x=>x==="30"||x===30?30:7;
const exact=(x,keys)=>x!==null&&typeof x==="object"&&!Array.isArray(x)&&Object.keys(x).length===keys.length&&keys.every(k=>Object.hasOwn(x,k));
const count=x=>Number.isSafeInteger(x)&&x>=0;
export function validIndicatorSnapshot(x){
 if(!exact(x,["as_of","from_day","to_day","days","rows"])||![7,30].includes(x.days)||typeof x.as_of!=="string"||!Number.isFinite(Date.parse(x.as_of))||!Array.isArray(x.rows))return false;
 const end=new Date(x.as_of);if(x.to_day!==end.toISOString().slice(0,10))return false;
 end.setUTCDate(end.getUTCDate()-x.days+1);if(!Number.isFinite(end.getTime())||x.from_day!==end.toISOString().slice(0,10))return false;
 const keys=["metric_key","definition_version","source_module","unit","temporal_kind","source_enabled","status","value","numerator","denominator"];
 if(!x.rows.every(r=>exact(r,keys)))return false;
 const definitions=x.rows.map(({status,value,numerator,denominator,...d})=>d);
 if(!validIndicatorCatalog(definitions))return false;
 return x.rows.every(r=>{
  if(!r.source_enabled)return r.status==="source_disabled"&&r.value===null&&r.numerator===null&&r.denominator===null;
  if(!count(r.numerator))return false;
  if(r.metric_key==="maintenance_open_count")return r.status==="ok"&&r.denominator===null&&r.value===r.numerator;
  if(!count(r.denominator)||r.numerator>r.denominator)return false;
  if(r.denominator===0)return r.status==="no_data"&&r.value===null;
  if(r.status!=="ok")return false;
  if(r.metric_key==="coverage_gap_posts")return r.value===r.numerator;
  // PostgreSQL numeric rounds half up; use integer arithmetic to avoid binary rounding drift.
  const n=BigInt(r.numerator),d=BigInt(r.denominator);
  return r.value===Number((20000n*n+d)/(2n*d))/100;
 });
}

export function validIndicatorDashboard(x){
 if(!exact(x,["snapshot","patrol_daily"])||!validIndicatorSnapshot(x.snapshot)||!Array.isArray(x.patrol_daily))return false;
 const s=x.snapshot,patrol=s.rows.find(r=>r.metric_key==="patrol_completion_pct");
 if(!patrol.source_enabled)return x.patrol_daily.length===0;
 if(x.patrol_daily.length!==s.days)return false;
 const day=new Date(s.from_day+"T00:00:00Z");if(!Number.isFinite(day.getTime()))return false;
 let n=0n,d=0n;
 for(const r of x.patrol_daily){
  if(!exact(r,["day","numerator","denominator","status","value"])||r.day!==day.toISOString().slice(0,10)||!count(r.numerator)||!count(r.denominator)||r.numerator>r.denominator)return false;
  const a=BigInt(r.numerator),b=BigInt(r.denominator);n+=a;d+=b;
  if(r.denominator===0){if(r.status!=="no_data"||r.value!==null)return false;}
  else if(r.status!=="ok"||r.value!==Number((20000n*a+b)/(2n*b))/100)return false;
  day.setUTCDate(day.getUTCDate()+1);
 }
 return n===BigInt(patrol.numerator)&&d===BigInt(patrol.denominator);
}

export const INDICATOR_PRIVACY_THRESHOLD=5;
export const validIndicatorReportDays=x=>x==="7"||x==="30";
export function validIndicatorReport(x,org,site,days){
 if(!exact(x,["format","privacy_threshold","organization_id","site_id","as_of","from_day","to_day","days","rows"])||x.format!=="vorantheus-indicator-report-v1"||x.privacy_threshold!==INDICATOR_PRIVACY_THRESHOLD||x.organization_id!==org||x.site_id!==site||x.days!==days||![7,30].includes(days)||!Array.isArray(x.rows))return false;
 // Reuse the strict window and catalog validation without inventing values for the protected report.
 if(typeof x.as_of!=="string"||!Number.isFinite(Date.parse(x.as_of)))return false;
 const end=new Date(x.as_of);if(x.to_day!==end.toISOString().slice(0,10))return false;
 end.setUTCDate(end.getUTCDate()-days+1);if(!Number.isFinite(end.getTime())||x.from_day!==end.toISOString().slice(0,10))return false;
 const keys=["metric_key","definition_version","source_module","unit","temporal_kind","source_enabled","status","value","numerator","denominator"];
 if(!x.rows.every(r=>exact(r,keys))||!validIndicatorCatalog(x.rows.map(({status,value,numerator,denominator,...d})=>d)))return false;
 return x.rows.every(r=>{
  const withheld=r.value===null&&r.numerator===null&&r.denominator===null;
  if(!r.source_enabled)return r.status==="source_disabled"&&withheld;
  if(r.status==="suppressed")return withheld;
  if(r.status==="no_data")return r.metric_key!=="maintenance_open_count"&&withheld;
  if(r.status!=="ok"||!count(r.numerator))return false;
  const n=r.numerator,d=r.denominator;
  if(r.metric_key==="maintenance_open_count")return d===null&&r.value===n&&(n===0||n>=INDICATOR_PRIVACY_THRESHOLD);
  if(!count(d)||d<INDICATOR_PRIVACY_THRESHOLD||n>d||(n>0&&n<INDICATOR_PRIVACY_THRESHOLD)||(d-n>0&&d-n<INDICATOR_PRIVACY_THRESHOLD))return false;
  if(r.metric_key==="coverage_gap_posts")return r.value===n;
  const a=BigInt(n),b=BigInt(d);return r.value===Number((20000n*a+b)/(2n*b))/100;
 });
}
