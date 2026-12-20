export const SHIFT_ZONES=Object.freeze([
 "America/Tijuana","America/Hermosillo","America/Mazatlan","America/Mexico_City","America/Chihuahua","America/Cancun","America/Monterrey","America/Matamoros","America/Ojinaga","America/Ciudad_Juarez","America/Bahia_Banderas","America/Merida","UTC"
]);
export const canManageShifts=role=>["owner","admin"].includes(role);
export const canSuperviseShifts=role=>canManageShifts(role)||role==="supervisor";
export const canMarkAttendance=role=>["guard","supervisor","monitor"].includes(role);
export const SHIFT_STATUS=Object.freeze({scheduled:"Programado",awaiting:"Esperando entrada",late_pending:"Entrada pendiente · retardo",in_progress:"En servicio",checkout_pending:"Salida pendiente",completed:"Concluido",absent:"Sin registro de entrada",cancelled:"Cancelado"});
export const LOCATION_STATUS=Object.freeze({not_configured:"Sin regla de ubicación",missing:"Ubicación no disponible",inside:"Dentro del radio",outside:"Fuera del radio",uncertain:"Ubicación imprecisa"});
export const requiresReview=status=>["missing","outside","uncertain"].includes(status);
export function validDate(value){
 if(typeof value!=="string"||!/^\d{4}-\d{2}-\d{2}$/.test(value))return false;
 const parsed=new Date(value+"T00:00:00Z");
 return Number.isFinite(parsed.getTime())&&parsed.toISOString().slice(0,10)===value&&value.slice(0,4)!=="0000";
}
export function validLocalMinute(value){
 return typeof value==="string"&&/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(value)&&validDate(value.slice(0,10))&&Number(value.slice(11,13))<24&&Number(value.slice(14,16))<60;
}
export function validDateRange(from,to){
 return validDate(from)&&validDate(to)&&from<=to&&(Date.parse(to)-Date.parse(from))/86400000<=62;
}
export function shiftRange(now=new Date()){
 const parts=new Intl.DateTimeFormat("en-CA",{timeZone:"America/Tijuana",year:"numeric",month:"2-digit",day:"2-digit"}).formatToParts(now);
 const d=Object.fromEntries(parts.map(p=>[p.type,p.value]));
 const today=Date.parse(d.year+"-"+d.month+"-"+d.day);
 return {from:new Date(today-7*86400000).toISOString().slice(0,10),to:new Date(today+14*86400000).toISOString().slice(0,10)};
}
export function validGpsSample(sample){
 return Boolean(sample&&typeof sample.latitude==="number"&&Number.isFinite(sample.latitude)&&sample.latitude>=-90&&sample.latitude<=90&&typeof sample.longitude==="number"&&Number.isFinite(sample.longitude)&&sample.longitude>=-180&&sample.longitude<=180&&typeof sample.accuracy==="number"&&Number.isFinite(sample.accuracy)&&sample.accuracy>=0&&sample.accuracy<=100000);
}
export function validSiteLocation(lat,lon,radius){
 return validGpsSample({latitude:lat,longitude:lon,accuracy:0})&&Number.isInteger(radius)&&radius>=25&&radius<=2000;
}
export async function captureAttendanceLocation(geolocation){
 if(!geolocation||typeof geolocation.getCurrentPosition!=="function")return null;
 return new Promise(resolve=>{
  try{geolocation.getCurrentPosition(position=>{
    const sample={latitude:position.coords.latitude,longitude:position.coords.longitude,accuracy:position.coords.accuracy};
    resolve(validGpsSample(sample)?sample:null);
  },()=>resolve(null),{enableHighAccuracy:true,maximumAge:0,timeout:9000});}
  catch{resolve(null);}
 });
}
