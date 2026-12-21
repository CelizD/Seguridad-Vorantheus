import test from "node:test";
import assert from "node:assert/strict";
import {validVisitor,visitorState,preregistrationState} from "../src/visitors.mjs";
test("minimal visitor capture and closed purpose catalogue",()=>{
 assert.equal(validVisitor("Visitante ficticio","delivery"),true);
 assert.equal(validVisitor("","delivery"),false);
 assert.equal(validVisitor("x".repeat(121),"meeting"),false);
 assert.equal(validVisitor("Visitante","__proto__"),false);
 assert.equal(validVisitor("Visitante","arbitrary"),false);
 assert.equal(visitorState("open"),"open");
 assert.equal(visitorState("arbitrary"),"all");
});

test('arrival filter',()=>assert.equal(preregistrationState('arrived'),'arrived'));
