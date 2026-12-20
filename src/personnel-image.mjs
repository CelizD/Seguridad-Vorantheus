import sharp from "sharp";
export const MAX_PHOTO_BYTES=512*1024;
export async function normalizePersonnelPhoto(bytes){
  if(!bytes?.byteLength||bytes.byteLength>MAX_PHOTO_BYTES)throw new Error("Invalid file size");
  const image=sharp(bytes,{limitInputPixels:12_000_000,failOn:"error",animated:false});
  const metadata=await image.metadata();
  if(!["jpeg","png"].includes(metadata.format)||!metadata.width||!metadata.height||(metadata.pages??1)>1)throw new Error("Invalid image");
  const output=await image.rotate().resize(512,512,{fit:"inside",withoutEnlargement:true}).flatten({background:"#fff"}).jpeg({quality:80}).toBuffer();
  if(output.byteLength>MAX_PHOTO_BYTES)throw new Error("Image too large");
  return output;
}
