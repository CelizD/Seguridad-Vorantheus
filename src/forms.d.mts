export type FieldType="text"|"long_text"|"number"|"boolean"|"date"|"select";
export type FormField={key:string;label:string;type:FieldType;required:boolean;min?:number;max?:number;options?:string[]};
export const FIELD_TYPES:readonly FieldType[];
export function validFormFields(value:unknown):value is FormField[];
export function validateFormAnswers(fields:unknown,answers:unknown):boolean;
