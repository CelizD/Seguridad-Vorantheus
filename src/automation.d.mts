export const AUTOMATION_EVENTS:Readonly<Record<string,string>>;
export const AUTOMATION_ACTIONS:Readonly<Record<string,string>>;
export function canManageRules(role:unknown):boolean;
export function canReadRules(role:unknown):boolean;
export function validRuleCode(x:unknown):x is string;
export function normalizeRule(code:unknown,event:unknown,threshold:unknown,action:unknown,mode:unknown):{code:string;event:string;threshold:number;action:string;mode:string}|null;

export type SimulationReceipt={run_id:string;evaluated_at:string;examined_count:number;matched_count:number;status:"no_data"|"not_matched"|"matched";mode:"simulation";effect:"none"};
export type EvaluationState={error?:string;receipt?:SimulationReceipt};
export function validSimulationReceipt(x:unknown):x is SimulationReceipt;

export const REVIEW_DECISIONS:Readonly<Record<string,string>>;
export function validReviewDecision(x:unknown):x is "acknowledged"|"dismissed";
export type SimulationResult=SimulationReceipt & ({review_id:null;decision:null;reviewed_at:null}|{review_id:string;decision:"acknowledged"|"dismissed";reviewed_at:string});
export function validSimulationResult(x:unknown):x is SimulationResult;

export function validHistoryRange(from:unknown,through:unknown):boolean;
export function validHistoryEvent(x:unknown):x is string;
export type AutomationHistory={summary:{total:number;matched:number;not_matched:number;no_data:number;pending:number;acknowledged:number;dismissed:number};rows:Array<SimulationReceipt & {rule_id:string;rule_code:string;event_kind:string;decision:"acknowledged"|"dismissed"|null;reviewed_at:string|null}>};
export function validAutomationHistory(x:unknown):x is AutomationHistory;
