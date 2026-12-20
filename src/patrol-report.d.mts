export function digestBytes(bytes:Uint8Array):string;
export function signEvidence(key:unknown,message:string):string;
export function normalizePatrolEvidence(input:Buffer):Promise<Buffer>;
export function buildPatrolPdf(manifest:unknown):Promise<{bytes:Buffer;imageCount:number;pageCount:number}>;
