// F17.01: fixed, versioned definitions. No values, personal records or predictions.
export const canReadIndicators=role=>role==="owner"||role==="admin";
export const INDICATOR_DEFINITIONS=Object.freeze({
 coverage_gap_posts:Object.freeze({source_module:"monitoring",unit:"count",temporal_kind:"snapshot",label:"Puestos con cobertura insuficiente",definition:"Cantidad de puestos con dotación mínima configurada y cobertura confirmada inferior al objetivo en el instante de consulta."}),
 maintenance_open_count:Object.freeze({source_module:"equipment",unit:"count",temporal_kind:"snapshot",label:"Mantenimientos abiertos",definition:"Cantidad de registros de mantenimiento iniciados y no finalizados en el instante de consulta."}),
 patrol_completion_pct:Object.freeze({source_module:"monitoring",unit:"percent",temporal_kind:"period",label:"Rondines completados",definition:"Rondines completados ÷ (completados + incompletos) × 100, agrupados por inicio UTC; en curso excluidos. Denominador cero: sin datos."})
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
