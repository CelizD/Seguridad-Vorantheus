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
 end.setUTCDate(end.getUTCDate()-x.days+1);if(x.from_day!==end.toISOString().slice(0,10))return false;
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
