export const VEHICLE_TYPES=Object.freeze({car:"Automóvil",motorcycle:"Motocicleta",van:"Van",pickup:"Pickup",truck:"Camión",bus:"Autobús",other:"Otro"});
export const VEHICLE_USAGES=Object.freeze({company:"Empresa",employee:"Empleado",visitor:"Visitante",supplier:"Proveedor",contractor:"Contratista",other:"Otro"});
export const VEHICLE_STATES=Object.freeze(["active","retired","all"]);
const trim=v=>v.replace(/^ +| +$/g,"");
export function normalizeVehiclePlate(plate,country,region){
 if(typeof plate!=="string"||plate.length>24||!/^[A-Za-z0-9 -]+$/.test(trim(plate))||
 typeof country!=="string"||country.length>8||!/^[A-Za-z]{2}$/.test(trim(country))||
 typeof region!=="string"||region.length>24||!/^[A-Za-z0-9-]{1,12}$/.test(trim(region))||!/[A-Za-z0-9]/.test(region))return null;
 const normalized=trim(plate).replace(/[ -]/g,"").toUpperCase();
 if(!/^[A-Z0-9]{1,12}$/.test(normalized))return null;
 return {plate:normalized,country:trim(country).toUpperCase(),region:trim(region).toUpperCase()};
}
export function normalizeVehicleInput(v){
 if(!v||typeof v!=="object")return null;
 const {code,plate,country,region,type,usage}=v;
 if(typeof code!=="string"||code.length>64||!/^[A-Za-z0-9-]{1,32}$/.test(trim(code))||!/[A-Za-z0-9]/.test(code)||
 typeof type!=="string"||!Object.hasOwn(VEHICLE_TYPES,type)||typeof usage!=="string"||!Object.hasOwn(VEHICLE_USAGES,usage))return null;
 const p=normalizeVehiclePlate(plate,country,region);
 return p?{code:trim(code).toUpperCase(),...p,type,usage}:null;
}
export function vehicleState(v){return typeof v==="string"&&VEHICLE_STATES.includes(v)?v:null;}
