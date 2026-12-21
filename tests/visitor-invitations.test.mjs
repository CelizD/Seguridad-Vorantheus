import {test} from "node:test";
import assert from "node:assert/strict";
import {parseVisitorInvitation,encodeVisitorInvitation} from "../src/visitor-invitations.mjs";
const token="01234567-89ab-4cde-8f01-23456789abcd";
test("strict invite QR domain and canonical UUID v4",()=>{
 assert.equal(parseVisitorInvitation(token.toUpperCase()),token);
 assert.equal(parseVisitorInvitation("SV-VISIT:v1:"+token),token);
 assert.equal(encodeVisitorInvitation(token),"SV-VISIT:v1:"+token);
 for(const x of [null,{}, "https://example.test/"+token, "SV-POINT:v1:"+token, "SV-VISIT:v2:"+token,token+"x","00000000-0000-0000-0000-000000000000","x".repeat(100)])assert.equal(parseVisitorInvitation(x),null);
});
