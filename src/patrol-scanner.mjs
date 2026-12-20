// Camera/file decoding stays on device. No image upload, persistent copy or EXIF read.
export async function decodePatrolImage(file,decode){
 if(!file||typeof file.type!=="string"||!file.type.startsWith("image/")||file.size<=0||file.size>10*1024*1024||typeof decode!=="function")return null;
 let bitmap,canvas;
 try{
  bitmap=await createImageBitmap(file,{resizeWidth:1600,resizeQuality:"high"});
  if(bitmap.width<1||bitmap.height<1||bitmap.width>1600||bitmap.height>3200)return null;
  canvas=document.createElement("canvas");canvas.width=bitmap.width;canvas.height=bitmap.height;
  const ctx=canvas.getContext("2d",{willReadFrequently:true});if(!ctx)return null;
  ctx.drawImage(bitmap,0,0);const pixels=ctx.getImageData(0,0,canvas.width,canvas.height);
  const result=decode(pixels.data,pixels.width,pixels.height);
  return typeof result?.data==="string"?result.data:null;
 }catch{return null;}
 finally{bitmap?.close();if(canvas){canvas.width=0;canvas.height=0;}}
}
