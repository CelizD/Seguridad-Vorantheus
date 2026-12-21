export const CHANNEL_KINDS=Object.freeze({operations:"Operaciones",handover:"Relevos",announcements:"Comunicados"});
export const canManageChannels=role=>["owner","admin"].includes(role);
export const canReadChannels=role=>canManageChannels(role)||["supervisor","monitor","guard"].includes(role);
export const validChannelCode=x=>typeof x==="string"&&/^[A-Z0-9][A-Z0-9-]{0,31}$/.test(x);
export function normalizeChannel(code,kind){
 if(typeof code!=="string"||code.length>64||typeof kind!=="string"||!Object.hasOwn(CHANNEL_KINDS,kind))return null;
 const raw=code.replace(/^ +| +$/g,"");
 if(!/^[A-Za-z0-9][A-Za-z0-9-]{0,31}$/.test(raw))return null;
 return {code:raw.toUpperCase(),kind};
}

export const canPostMessage=(role,kind)=>canReadChannels(role)&&(["operations","handover"].includes(kind)||(kind==="announcements"&&canManageChannels(role)));
export function normalizeMessage(value){
 if(typeof value!=="string"||new TextEncoder().encode(value).length>4000)return null;
 const body=value.replace(/\r\n/g,"\n").replace(/^[ \n]+|[ \n]+$/g,"");
 if(!body||Array.from(body).length>1000||/[\u0000-\u0009\u000b-\u001f\u007f-\u009f]/u.test(body))return null;
 return body;
}

export const pendingReadLabel=count=>Number.isInteger(count)&&count>=0&&count<=101?(count===101?"100+":String(count)):null;
