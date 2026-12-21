export type EmergencyPoint={point_id:string;post_id:string;post_name:string;created_at:string;retired_at:string|null};
export const emergencyPointStates:readonly ("all"|"active"|"retired")[];
export function canReadEmergencyPoints(role:unknown):boolean;
export function canManageEmergencyPoints(role:unknown):boolean;
export function validEmergencyPoint(x:unknown):x is EmergencyPoint;

