import test from "node:test";
import assert from "node:assert/strict";
import {validSignatureStrokes,encodeSignatureStrokes,signatureConsent,MAX_SIGNATURE_BYTES} from "../src/handover-signature.mjs";
const valid="100,100;200,200;300,150;400,300";
test("canonical handwritten trace and fixed consent",()=>{
 assert.equal(encodeSignatureStrokes([[{x:100,y:100},{x:200,y:200},{x:300,y:150},{x:400,y:300}]]),valid);
 assert.equal(validSignatureStrokes(valid),true);assert.notEqual(signatureConsent("outgoing"),signatureConsent("incoming"));
});
test("blank, malformed, noncanonical and oversized traces rejected",()=>{
 for(const x of [null,{}, "", "100,100;100,100;100,100;100,100","100,100;100,100|400,400;400,400","100,100;200,200;300,300","100,100;200,200;300,150;1001,300",valid+"|",valid+"\n",valid.replace("100,100","0100,100"),valid.replace("200,200","-200,200"),"x".repeat(MAX_SIGNATURE_BYTES+1),Array(31).fill(valid).join("|"),Array(1201).fill("123,456").join(";")])assert.equal(validSignatureStrokes(x),false,String(x).slice(0,80));
});
