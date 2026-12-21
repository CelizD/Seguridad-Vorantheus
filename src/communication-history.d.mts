export const HISTORY_STATES:Readonly<Record<string,string>>;
export const HISTORY_SCOPES:Readonly<Record<string,string>>;
export function defaultCommunicationHistoryRange(now?:number):{from:string;until:string};
export type CommunicationHistoryRow={message_id:string;channel_id:string;channel_code:string;channel_kind:string;archived:boolean;sent_at:string;mine:boolean;acknowledged_at:string|null};
export type CommunicationHistory={format:string;organization_id:string;site_id:string;scope:string;state:string;kind:string|null;from:string;until:string;as_of:string;rows:CommunicationHistoryRow[]};
export function validCommunicationHistoryFilters(role:unknown,from:unknown,until:unknown,kind:unknown,state:unknown,scope:unknown,before:unknown):boolean;
export function validCommunicationHistory(data:unknown,org:unknown,site:unknown,from:unknown,until:unknown,kind:unknown,state:unknown,scope:unknown):data is CommunicationHistory;
