// Pure client-side preview; the PostgreSQL validator remains authoritative.
export const FIELD_TYPES=Object.freeze(["text","long_text","number","boolean","date","select"]);
const ctrl=/[\u0000-\u001f\u007f-\u009f]/u;
const len=s=>Array.from(s).length;
const trimSpace=s=>s.replace(/^ +| +$/g,"");
const object=v=>v!==null&&typeof v==="object"&&!Array.isArray(v)&&[Object.prototype,null].includes(Object.getPrototypeOf(v));
const has=(v,k)=>Object.hasOwn(v,k);
const cleanLabel=(v,max)=>typeof v==="string"&&len(v)>=1&&len(v)<=max&&v===trimSpace(v)&&!ctrl.test(v);
const byteLength=v=>new TextEncoder().encode(JSON.stringify(v)).length;
export function validFormFields(fields){
 if(!Array.isArray(fields)||fields.length<1||fields.length>20)return false;
 const seen=new Set();
 for(const f of fields){
  if(!object(f)||Object.keys(f).some(k=>!["key","label","type","required","min","max","options"].includes(k))||typeof f.key!=="string"||!/^[a-z][a-z0-9_]{0,31}$/.test(f.key)||["constructor","prototype"].includes(f.key)||seen.has(f.key)||!cleanLabel(f.label,100)||!FIELD_TYPES.includes(f.type)||typeof f.required!=="boolean")return false;
  seen.add(f.key);
  if(f.type==="select"){
   if(has(f,"min")||has(f,"max")||!Array.isArray(f.options)||f.options.length<2||f.options.length>20||!f.options.every(o=>cleanLabel(o,80))||new Set(f.options).size!==f.options.length)return false;
  }else if(["text","long_text","number"].includes(f.type)){
   if(has(f,"options")||(has(f,"min")&&!Number.isFinite(f.min))||(has(f,"max")&&!Number.isFinite(f.max)))return false;
   const numeric=f.type==="number",min=f.min??(numeric?-1e9:0),max=f.max??(numeric?1e9:f.type==="text"?120:1000);
   if(min<(numeric?-1e9:0)||max>(numeric?1e9:f.type==="text"?120:1000)||min>max||(!numeric&&(!Number.isInteger(min)||!Number.isInteger(max)||max<1)))return false;
  }else if(has(f,"options")||has(f,"min")||has(f,"max"))return false;
 }
 // The database additionally checks its canonical JSON representation.
 return byteLength(fields)<=24000;
}
function validDate(v){
 if(typeof v!=="string"||!/^\d{4}-\d{2}-\d{2}$/.test(v))return false;
 const [y,m,d]=v.split("-").map(Number);if(y<1900||y>2100||m<1||m>12||d<1||d>31)return false;
 const date=new Date(Date.UTC(y,m-1,d));return date.getUTCFullYear()===y&&date.getUTCMonth()===m-1&&date.getUTCDate()===d;
}
export function validateFormAnswers(fields,answers){
 if(!validFormFields(fields)||!object(answers)||Object.keys(answers).some(k=>!fields.some(f=>f.key===k)))return false;
 for(const f of fields){
  if(!has(answers,f.key)){if(f.required)return false;continue;}
  const v=answers[f.key];
  switch(f.type){
   case "text":case "long_text":
    if(typeof v!=="string"||len(v)<(f.min??0)||len(v)>(f.max??(f.type==="text"?120:1000))||(f.required&&!v.trim())||ctrl.test(f.type==="long_text"?v.replace(/[\n\t]/g,""):v))return false;break;
   case "number":if(!Number.isFinite(v)||v<(f.min??-1e9)||v>(f.max??1e9))return false;break;
   case "boolean":if(typeof v!=="boolean")return false;break;
   case "date":if(!validDate(v))return false;break;
   case "select":if(typeof v!=="string"||!f.options.includes(v))return false;break;
  }
 }
 return byteLength(answers)<=48000;
}
