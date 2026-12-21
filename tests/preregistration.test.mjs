import {test} from "node:test";
import assert from "node:assert/strict";
import {validPreregistrationName,preregistrationState,PREREGISTRATION_STATES} from "../src/visitors.mjs";
test("preregistration uses bounded declared names and known purposes",()=>{
 assert.ok(validPreregistrationName("Ana Pérez","meeting"));
 assert.ok(validPreregistrationName("A".repeat(120),"delivery"));
 for(const n of ["","  ","A".repeat(121),"Ana\nPérez","Ana\x00",null])assert.equal(validPreregistrationName(n,"meeting"),false);
 assert.equal(validPreregistrationName("Ana","unknown"),false);
});
test("bounded preregistration status filter",()=>{
 for(const x of PREREGISTRATION_STATES)assert.equal(preregistrationState(x),x);
 for(const x of [null,"admitted","constructor",{}])assert.equal(preregistrationState(x),"all");
});
