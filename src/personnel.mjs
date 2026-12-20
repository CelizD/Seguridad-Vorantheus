import { isUuid } from "./identity.mjs";
export const isPersonnelRole=role=>["guard","supervisor","monitor"].includes(role);
export const canManagePersonnel=role=>["owner","admin"].includes(role);
export const canVerifyPersonnel=role=>["owner","admin","supervisor"].includes(role);
export const normalizeEmployeeNumber=value=>typeof value==="string"&&/^[A-Z0-9-]{1,32}$/.test(value.trim().toUpperCase())?value.trim().toUpperCase():null;
export const validPersonnelName=value=>typeof value==="string"&&value.trim().length>=1&&value.trim().length<=120;
export function credentialPayload(code){if(!isUuid(code))throw new Error("Invalid credential");return "SV-CRED:v1:"+code.toLowerCase();}
export function parseCredential(value){
  if(typeof value!=="string"||value.length>80)return null;
  const code=value.trim().replace(/^SV-CRED:v1:/,"").toLowerCase();
  return isUuid(code)?code:null;
}
