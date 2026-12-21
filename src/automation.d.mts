export const AUTOMATION_EVENTS:Readonly<Record<string,string>>;
export const AUTOMATION_ACTIONS:Readonly<Record<string,string>>;
export function canManageRules(role:unknown):boolean;
export function canReadRules(role:unknown):boolean;
export function validRuleCode(x:unknown):x is string;
export function normalizeRule(code:unknown,event:unknown,threshold:unknown,action:unknown,mode:unknown):{code:string;event:string;threshold:number;action:string;mode:string}|null;
