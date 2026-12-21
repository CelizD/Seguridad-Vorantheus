export const SIGNATURE_VERSION:"handover-v1",MAX_SIGNATURE_BYTES:number,MAX_SIGNATURE_POINTS:number,MAX_SIGNATURE_STROKES:number;
export type SignaturePoint={x:number;y:number};
export function signatureConsent(side:"outgoing"|"incoming"):string;
export function validSignatureStrokes(value:unknown):value is string;
export function encodeSignatureStrokes(strokes:SignaturePoint[][]):string;
