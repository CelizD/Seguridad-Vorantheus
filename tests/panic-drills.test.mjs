import assert from "node:assert/strict";
import {test} from "node:test";
import {canHandlePanicDrill,validDrillStatus,validDrillTransition} from "../src/panic-drills.mjs";
test("only scoped handler roles",()=>{
 for(const role of ["owner","admin","supervisor","monitor"])assert.equal(canHandlePanicDrill(role),true);
 for(const role of ["guard","hr","auditor","operations",null,"unknown"])assert.equal(canHandlePanicDrill(role),false);
});
test("only forward, acknowledged simulation transitions with explicit outcomes",()=>{
 assert.equal(validDrillTransition("pending","acknowledged",""),true);
 for(const result of ["completed","needs_review"])assert.equal(validDrillTransition("acknowledged","closed",result),true);
 for(const args of [["pending","closed","completed"],["closed","pending",""],["pending","acknowledged","completed"],["acknowledged","closed",""],["acknowledged","closed","__proto__"],["closed","closed","completed"]])assert.equal(validDrillTransition(...args),false);
 for(const state of ["all","pending","acknowledged","closed"])assert.equal(validDrillStatus(state),true);
 for(const state of ["live","__proto__",null])assert.equal(validDrillStatus(state),false);
});
