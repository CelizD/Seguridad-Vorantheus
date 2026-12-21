export type ParcelPoint={point_id:string;post_id:string;post_name:string;created_at:string;retired_at:string|null};
export const parcelPointStates:readonly ("all"|"active"|"retired")[];
export function canReadParcelPoints(role:unknown):boolean;
export function canManageParcelPoints(role:unknown):boolean;
export function validParcelPoint(x:unknown):x is ParcelPoint;
