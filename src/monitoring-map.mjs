// Relative coordinate plot without network calls, not a navigation or street map.
export const SAMPLE_LABELS=Object.freeze({recent:"Lectura reciente",no_scan:"Sin rondín registrado",deferred_or_legacy:"Lectura diferida o sin origen verificable",no_gps:"Sin GPS en última lectura",stale:"Lectura antigua",imprecise:"Precisión insuficiente"});
export function plotSamples(rows){
 const groups=new Map();
 rows.forEach((r,i)=>{
  if(r.sample_state!=="recent"||!Number.isFinite(r.latitude)||!Number.isFinite(r.longitude)||Math.abs(r.latitude)>90||Math.abs(r.longitude)>180)return;
  const key=r.latitude+","+r.longitude;
  const group=groups.get(key)??{lat:r.latitude,lon:r.longitude,indices:[]};group.indices.push(i+1);groups.set(key,group);
 });
 const points=[...groups.values()];if(!points.length)return null;
 const minLat=Math.min(...points.map(p=>p.lat)),maxLat=Math.max(...points.map(p=>p.lat));
 const minLon=Math.min(...points.map(p=>p.lon)),maxLon=Math.max(...points.map(p=>p.lon));
 const spanLat=Math.max(.004,maxLat-minLat),spanLon=Math.max(.004,maxLon-minLon);
 const centerLat=(minLat+maxLat)/2,centerLon=(minLon+maxLon)/2;
 return {points:points.map(p=>({...p,x:50+(p.lon-centerLon)*80/spanLon,y:50-(p.lat-centerLat)*80/spanLat})),minLat,maxLat,minLon,maxLon};
}
