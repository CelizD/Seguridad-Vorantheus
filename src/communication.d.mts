export const CHANNEL_KINDS: Readonly<Record<string,string>>;
export function canManageChannels(role:unknown):boolean;
export function canReadChannels(role:unknown):boolean;
export function validChannelCode(x:unknown):x is string;
export function normalizeChannel(code:unknown,kind:unknown):{code:string;kind:string}|null;
export function canPostMessage(role:unknown,kind:unknown):boolean;
export function normalizeMessage(value:unknown):string|null;
export function pendingReadLabel(count:unknown):string|null;
