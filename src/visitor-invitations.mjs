// The opaque reference is never a URL, is not a grant of admission and is never persisted on device.
export const INVITATION_PREFIX="SV-VISIT:v1:";
const uuid4=/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
export function parseVisitorInvitation(value){
 if(typeof value!=="string"||value.length>90)return null;
 const s=value.trim(),token=s.startsWith(INVITATION_PREFIX)?s.slice(INVITATION_PREFIX.length):s;
 return uuid4.test(token)?token.toLowerCase():null;
}
export function encodeVisitorInvitation(value){
 const token=parseVisitorInvitation(value);return token?INVITATION_PREFIX+token:null;
}
