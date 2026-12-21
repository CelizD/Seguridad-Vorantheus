export type MasterMeta={handover_id:string;sha256:string;size_bytes:number;generated_at:string};
export function validMasterMeta(value:unknown,id:string):value is MasterMeta;
