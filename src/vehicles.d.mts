export const VEHICLE_TYPES:Readonly<Record<string,string>>;
export const VEHICLE_USAGES:Readonly<Record<string,string>>;
export const VEHICLE_STATES:readonly string[];
export type VehicleInput={code:string;plate:string;country:string;region:string;type:string;usage:string};
export function normalizeVehicleInput(value:unknown):VehicleInput|null;
export function vehicleState(value:unknown):string|null;

export function normalizeVehiclePlate(plate:unknown,country:unknown,region:unknown):{plate:string;country:string;region:string}|null;
