export function canManageIntegrationDrafts(role:unknown):boolean;
export function canReadIntegrationDrafts(role:unknown):boolean;
export function validIntegrationCode(x:unknown):x is string;
export function normalizeIntegrationDraft(code:unknown,provider:unknown,purpose:unknown,mode:unknown):{code:string;provider:"qss";purpose:"maintenance_reference";mode:"sandbox"}|null;
export type IntegrationDraft={draft_id:string;integration_code:string;provider:"qss";purpose:"maintenance_reference";mode:"sandbox";connection_state:"not_connected";created_at:string;archived_at:string|null};
export function validIntegrationDraft(x:unknown):x is IntegrationDraft;

export function validPlantRef(x:unknown):x is string;
export function validAssetRef(x:unknown):x is string;
export function normalizeLocalAssetCode(x:unknown):string|null;
export type MaintenanceReference={schema_version:1;mode:"sandbox";operation:"maintenance_reference";plant_ref:string;asset_ref:string};
export function buildMaintenanceReference(plantRef:unknown,assetRef:unknown):MaintenanceReference|null;
export function validMaintenanceReference(x:unknown):x is MaintenanceReference;
export type IntegrationMappings={draft_id:string;draft_code:string;archived:boolean;connection_state:"not_connected";equipment_enabled:boolean;site_mapping:{mapping_id:string;plant_ref:string;contract_version:1;created_at:string}|null;assets:Array<{mapping_id:string;asset_code:string;asset_ref:string;contract_version:1;created_at:string;retired:boolean}>};
export function validIntegrationMappings(x:unknown):x is IntegrationMappings;

export function buildReconciliationBatch(plantRef:unknown,lines:unknown):MaintenanceReference[]|null;
export type ReconciliationReceipt={run_id:string;evaluated_at:string;contract_version:1;local_count:number;input_count:number;matched_count:number;retired_count:number;missing_count:number;unknown_count:number;status:"no_data"|"matched"|"differences";mode:"sandbox";effect:"none"};
export type ReconciliationState={error?:string;receipt?:ReconciliationReceipt};
export function validReconciliationReceipt(x:unknown):x is ReconciliationReceipt;

export function validReconciliationStatus(x:unknown):x is ReconciliationReceipt["status"];
export function validReconciliationHistory(x:unknown):x is ReconciliationReceipt[];
