export type GoodsKind="asset"|"merchandise";
export type GoodsUnit="piece"|"box"|"pallet";
export type GoodsState="all"|"active"|"retired";
export type GoodsItem={item_id:string;item_code:string;item_label:string;item_kind:GoodsKind;unit:GoodsUnit;created_at:string;retired_at:string|null};
export const goodsKinds:readonly GoodsKind[];
export const goodsUnits:readonly GoodsUnit[];
export const goodsStates:readonly GoodsState[];
export function canReadGoodsCatalog(role:unknown):boolean;
export function canManageGoodsCatalog(role:unknown):boolean;
export function validGoodsCode(x:unknown):x is string;
export function normalizeGoodsItem(code:unknown,label:unknown,kind:unknown,unit:unknown):{code:string;label:string;kind:GoodsKind;unit:GoodsUnit}|null;
export function validGoodsItem(x:unknown):x is GoodsItem;

export type GoodsDirection="entry"|"exit";
export type GoodsDocumentKind="none"|"delivery_note"|"dispatch_note"|"internal_pass";
export type GoodsMovement={movement_id:string;item_code:string;item_label:string;item_kind:GoodsKind;unit:GoodsUnit;direction:GoodsDirection;quantity:number;document_kind:GoodsDocumentKind;document_ref:string|null;recorded_at:string};
export const movementDirections:readonly GoodsDirection[];
export const movementDocumentKinds:readonly GoodsDocumentKind[];
export const movementDirectionLabels:Readonly<Record<GoodsDirection,string>>;
export const movementDocumentLabels:Readonly<Record<GoodsDocumentKind,string>>;
export function normalizeGoodsMovement(code:unknown,direction:unknown,quantity:unknown,documentKind:unknown,documentRef:unknown):{code:string;direction:GoodsDirection;quantity:number;documentKind:GoodsDocumentKind;documentRef:string|null}|null;
export function validGoodsMovement(x:unknown):x is GoodsMovement;

export type GoodsAuthorizationPreview={authorization_id:string;item_code:string;item_label:string;item_kind:GoodsKind;unit:GoodsUnit;direction:GoodsDirection;quantity:number;document_kind:Exclude<GoodsDocumentKind,"none">;document_ref:string;expires_at:string};
export type GoodsAuthorization=GoodsAuthorizationPreview&{post_name:string;created_at:string;state:"available"|"expired"|"revoked"|"consumed"|"unavailable";movement_id:string|null};
export type GoodsMovementAccess=GoodsMovement&{authorization_id:string|null};
export function normalizeGoodsAuthorization(code:unknown,direction:unknown,quantity:unknown,kind:unknown,ref:unknown,minutes:unknown):{code:string;direction:GoodsDirection;quantity:number;documentKind:Exclude<GoodsDocumentKind,"none">;documentRef:string;minutes:number}|null;
export function validGoodsAuthorizationPreview(x:unknown):x is GoodsAuthorizationPreview;
export function validGoodsAuthorization(x:unknown):x is GoodsAuthorization;
export function validGoodsMovementAccess(x:unknown):x is GoodsMovementAccess;

export type GoodsHistory=Omit<GoodsMovement,"document_kind"|"document_ref">&{linked:boolean};
export type GoodsReportKey="available"|"consumed"|"entry_linked"|"entry_unlinked"|"exit_linked"|"exit_unlinked"|"expired"|"revoked"|"unavailable";
export type GoodsReport={format:"vorantheus-goods-report-v1";privacy_threshold:5;organization_id:string;site_id:string;days:7|30;from_day:string;to_day:string;as_of:string;rows:{key:GoodsReportKey;status:"ok"|"suppressed";count:number|null}[]};
export const goodsReportKeys:readonly GoodsReportKey[];
export function validGoodsReportDays(x:unknown):x is "7"|"30";
export function validGoodsHistory(x:unknown):x is GoodsHistory;
export function validGoodsReport(x:unknown,org:string,site:string,days:number):x is GoodsReport;
