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

export type ParcelCustodyState="received"|"authorized"|"expired"|"delivered";
export type ParcelDeliveryPreview={authorization_id:string;receipt_id:string;parcel_kind:ParcelKind;observed_condition:ParcelCondition;destination_code:string;expires_at:string};
export type ParcelCustody={receipt_id:string;post_name:string;parcel_kind:ParcelKind;observed_condition:ParcelCondition;destination_code:string;recorded_at:string;state:ParcelCustodyState;authorization_id:string|null;expires_at:string|null;delivery_id:string|null;delivered_at:string|null};
export const parcelCustodyLabels:Readonly<Record<ParcelCustodyState,string>>;
export function validParcelDeliveryPreview(x:unknown):x is ParcelDeliveryPreview;
export function validParcelCustody(x:unknown):x is ParcelCustody;
export function validParcelAuthorizationMinutes(x:unknown):x is string;

export type ParcelHistoryKind="received"|"delivered";
export type ParcelHistory={receipt_id:string;event_kind:ParcelHistoryKind;event_at:string;parcel_kind:ParcelKind};
export const parcelHistoryLabels:Readonly<Record<ParcelHistoryKind,string>>;
export function validParcelHistory(x:unknown):x is ParcelHistory;
export type ParcelReportKey="authorization_delivered"|"authorization_expired"|"authorization_revoked"|"authorization_valid"|"delivered"|"received";
export type ParcelReport={format:"vorantheus-parcel-report-v1";privacy_threshold:5;organization_id:string;site_id:string;days:7|30;from_day:string;to_day:string;as_of:string;rows:{key:ParcelReportKey;status:"ok"|"suppressed";count:number|null}[]};
export const parcelReportKeys:readonly ParcelReportKey[];
export function validParcelReportDays(x:unknown):x is "7"|"30";
export function validParcelReport(x:unknown,org:string,site:string,days:number):x is ParcelReport;
