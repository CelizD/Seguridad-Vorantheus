import {test} from "node:test";
import assert from "node:assert/strict";
import QRCode from "qrcode";
import sharp from "sharp";
import jsQR from "jsqr";
import {canManagePersonnel,canVerifyPersonnel,isPersonnelRole,normalizeEmployeeNumber,validPersonnelName,credentialPayload,parseCredential} from "../src/personnel.mjs";
import {normalizePersonnelPhoto,MAX_PHOTO_BYTES} from "../src/personnel-image.mjs";
const code="a0000000-0000-4000-8000-000000000001";
test("personnel permissions and minimal normalized profile fields",()=>{
 assert.equal(canManagePersonnel("owner"),true);assert.equal(canManagePersonnel("admin"),true);
 for(const role of ["guard","supervisor","monitor","operations","auditor","hr","staff","unknown",null])assert.equal(canManagePersonnel(role),false);
 assert.equal(canVerifyPersonnel("supervisor"),true);assert.equal(canVerifyPersonnel("guard"),false);
 assert.equal(isPersonnelRole("monitor"),true);assert.equal(isPersonnelRole("owner"),false);
 assert.equal(normalizeEmployeeNumber(" a-012 "),"A-012");assert.equal(normalizeEmployeeNumber("../foo"),null);assert.equal(normalizeEmployeeNumber("a".repeat(33)),null);
 assert.equal(validPersonnelName("   "),false);assert.equal(validPersonnelName("María Pérez"),true);
});
test("opaque QR round trip using actual PNG and scanner",async()=>{
 const payload=credentialPayload(code);
 assert.equal(parseCredential(payload),code);assert.equal(parseCredential(code.toUpperCase()),code);
 for(const bad of ["https://x/"+code,"SV-CRED:v2:"+code,"name:"+code,""])assert.equal(parseCredential(bad),null);
 const qr=await QRCode.toBuffer(payload,{width:272,margin:4,errorCorrectionLevel:"M"});
 const {data,info}=await sharp(qr).ensureAlpha().raw().toBuffer({resolveWithObject:true});
 const decoded=jsQR(new Uint8ClampedArray(data),info.width,info.height);
 assert.equal(decoded?.data,payload);assert.equal(parseCredential(decoded.data),code);
});
test("photo normalization rejects oversized or non-image inputs and strips metadata",async()=>{
 const png=await sharp({create:{width:900,height:600,channels:4,background:{r:0,g:100,b:180,alpha:.6}}}).png().withMetadata({orientation:1}).toBuffer();
 const jpg=await normalizePersonnelPhoto(png),metadata=await sharp(jpg).metadata();
 assert.equal(metadata.format,"jpeg");assert.equal(metadata.width,512);assert.equal(metadata.hasAlpha,false);assert.equal(metadata.exif,undefined);
 assert.ok(jpg.length<=MAX_PHOTO_BYTES);
 await assert.rejects(normalizePersonnelPhoto(Buffer.from("<svg/>")));
 await assert.rejects(normalizePersonnelPhoto(Buffer.alloc(MAX_PHOTO_BYTES+1)));
 await assert.rejects(normalizePersonnelPhoto(await sharp({create:{width:10,height:10,channels:3,background:"red"}}).webp().toBuffer()));
});
