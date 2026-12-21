import {test} from "node:test";
import assert from "node:assert/strict";
import {canManageInstructions,canReadInstructions,canSuperviseInstructions,validInstructionContent,instructionPage,instructionPriority,instructionState,validInstructionRequest,matchesInstructionReceipt} from "../src/instructions.mjs";
const id=n=>"00000000-0000-4000-8000-"+String(n).padStart(12,"0");
test("instructions have explicit role separation and reject unrelated roles",()=>{
 for(const role of ["owner","admin"]){assert.ok(canManageInstructions(role));assert.ok(canSuperviseInstructions(role));assert.equal(canReadInstructions(role),false);}
 assert.ok(canSuperviseInstructions("supervisor"));assert.ok(canReadInstructions("supervisor"));assert.equal(canManageInstructions("supervisor"),false);
 assert.ok(canReadInstructions("guard"));assert.equal(canSuperviseInstructions("guard"),false);
 for(const role of ["monitor","hr","auditor","operations","superadmin",null]){assert.equal(canManageInstructions(role),false);assert.equal(canSuperviseInstructions(role),false);assert.equal(canReadInstructions(role),false);}
});
test("title, plain text body and priority use bounded inputs",()=>{
 assert.ok(validInstructionContent("Ingreso","Línea uno\nLínea dos","urgent"));
 assert.ok(validInstructionContent("x".repeat(120),"x".repeat(4000),"normal"));
 assert.equal(validInstructionContent("x".repeat(121),"valid","normal"),false);
 assert.equal(validInstructionContent("valid","x".repeat(4001),"normal"),false);
 assert.equal(validInstructionContent("valid"," \n\t","normal"),false);
 assert.equal(validInstructionContent("valid","valid","critical"),false);
 assert.equal(instructionPriority(null),false);assert.equal(instructionState("archived"),true);assert.equal(instructionState("all"),true);assert.equal(instructionState("other"),false);
});
test("paging is bounded and malformed inputs are rejected",()=>{
 assert.equal(instructionPage(undefined),1);assert.equal(instructionPage("0"),1);assert.equal(instructionPage("2"),2);assert.equal(instructionPage("9999"),5001);assert.equal(instructionPage("1.2"),1);assert.equal(instructionPage(["2"]),1);
});
test("reading receipt binds exact organization, actor, instruction and version",()=>{
 const p={organizationId:id(1),userId:id(2),instructionId:id(3),revisionId:id(4)};
 const r={organization_id:id(1),user_id:id(2),instruction_id:id(3),revision_id:id(4),acknowledged_at:"2026-12-20T22:00:00.000Z"};
 assert.ok(validInstructionRequest(p));assert.ok(matchesInstructionReceipt(p,r));
 assert.equal(validInstructionRequest({...p,body:"private"}),false);assert.equal(validInstructionRequest({...p,userId:"bad"}),false);
 for(const k of ["organization_id","user_id","instruction_id","revision_id"])assert.equal(matchesInstructionReceipt(p,{...r,[k]:id(999)}),false);
 assert.equal(matchesInstructionReceipt(p,{...r,acknowledged_at:"garbage"}),false);
});
