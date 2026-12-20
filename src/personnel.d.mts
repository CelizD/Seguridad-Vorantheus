export function isPersonnelRole(role:unknown):boolean;
export function canManagePersonnel(role:unknown):boolean;
export function canVerifyPersonnel(role:unknown):boolean;
export function normalizeEmployeeNumber(value:unknown):string|null;
export function validPersonnelName(value:unknown):value is string;
export function credentialPayload(code:string):string;
export function parseCredential(value:unknown):string|null;
