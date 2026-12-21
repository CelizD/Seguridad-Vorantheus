// Canonical normalized coordinate trace. No timing, force, or biometric processing.
export const SIGNATURE_VERSION="handover-v1",MAX_SIGNATURE_BYTES=16000,MAX_SIGNATURE_POINTS=1200,MAX_SIGNATURE_STROKES=30;
export const signatureConsent=side=>side==="outgoing"?"Confirmo la entrega del registro preliminar de mi turno y mi fotografía de relevo.":"Confirmo la recepción del registro preliminar del relevo y mi fotografía.";
export function validSignatureStrokes(value){
 if(typeof value!=="string"||value.length<7||value.length>MAX_SIGNATURE_BYTES)return false;
 const lines=value.split("|");if(lines.length>MAX_SIGNATURE_STROKES)return false;
 let count=0,distance=0,minX=1001,maxX=-1,minY=1001,maxY=-1;
 for(const line of lines){
  const points=line.split(";");if(points.length<2)return false;
  let prev=null;
  for(const point of points){
   if(!/^(0|[1-9][0-9]{0,3}),(0|[1-9][0-9]{0,3})$/.test(point)||/\s/.test(point))return false;
   const [x,y]=point.split(",").map(Number);
   if(x>1000||y>1000||++count>MAX_SIGNATURE_POINTS)return false;
   if(prev)distance+=Math.abs(x-prev[0])+Math.abs(y-prev[1]);prev=[x,y];
   minX=Math.min(minX,x);maxX=Math.max(maxX,x);minY=Math.min(minY,y);maxY=Math.max(maxY,y);
  }
 }
 return count>=4&&distance>=60&&maxX-minX>=30&&maxY-minY>=30;
}
export function encodeSignatureStrokes(strokes){return strokes.map(line=>line.map(({x,y})=>x+","+y).join(";")).join("|");}
