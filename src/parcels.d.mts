export type ParcelPoint={point_id:string;post_id:string;post_name:string;created_at:string;retired_at:string|null};
export const parcelPointStates:readonly ("all"|"active"|"retired")[];
export function canReadParcelPoints(role:unknown):boolean;
export function canManageParcelPoints(role:unknown):boolean;
export function validParcelPoint(x:unknown):x is ParcelPoint;

export type ParcelKind="envelope"|"box"|"bag"|"other";
export type ParcelCondition="intact"|"damaged"|"unknown";
export type ParcelDocumentKind="none"|"carrier_label"|"delivery_note";
export type ParcelReceipt={receipt_id:string;parcel_kind:ParcelKind;observed_condition:ParcelCondition;destination_code:string;document_kind:ParcelDocumentKind;document_ref:string|null;recorded_at:string};
export const parcelKinds:readonly ParcelKind[];
export const parcelConditions:readonly ParcelCondition[];
export const parcelDocumentKinds:readonly ParcelDocumentKind[];
export const parcelKindLabels:Readonly<Record<ParcelKind,string>>;
export const parcelConditionLabels:Readonly<Record<ParcelCondition,string>>;
export const parcelDocumentLabels:Readonly<Record<ParcelDocumentKind,string>>;
export function normalizeParcelReceipt(kind:unknown,condition:unknown,destination:unknown,documentKind:unknown,documentRef:unknown):{kind:ParcelKind;condition:ParcelCondition;destination:string;documentKind:ParcelDocumentKind;documentRef:string|null}|null;
export function validParcelReceipt(x:unknown):x is ParcelReceipt;
