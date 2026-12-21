export function canManageIntegrationDrafts(role:unknown):boolean;
export function canReadIntegrationDrafts(role:unknown):boolean;
export function validIntegrationCode(x:unknown):x is string;
export function normalizeIntegrationDraft(code:unknown,provider:unknown,purpose:unknown,mode:unknown):{code:string;provider:"qss";purpose:"maintenance_reference";mode:"sandbox"}|null;
export type IntegrationDraft={draft_id:string;integration_code:string;provider:"qss";purpose:"maintenance_reference";mode:"sandbox";connection_state:"not_connected";created_at:string;archived_at:string|null};
export function validIntegrationDraft(x:unknown):x is IntegrationDraft;
