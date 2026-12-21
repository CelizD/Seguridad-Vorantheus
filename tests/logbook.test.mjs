import test from "node:test";
import assert from "node:assert/strict";
import {canWriteLogbook,canViewTeamLogbook,validLogbookContent} from "../src/logbook.mjs";
test("logbook roles are fixed",()=>{
 for(const role of ["guard","supervisor"])assert.equal(canWriteLogbook(role),true);
 for(const role of ["owner","admin","supervisor"])assert.equal(canViewTeamLogbook(role),true);
 for(const role of ["client","auditor","staff","hr","reception",null]){assert.equal(canWriteLogbook(role),false);assert.equal(canViewTeamLogbook(role),false);}
 assert.equal(canViewTeamLogbook("guard"),false);assert.equal(canWriteLogbook("owner"),false);
});
test("logbook validates categories and bounded nonempty text",()=>{
 assert.equal(validLogbookContent("routine","Nota"),true);
 assert.equal(validLogbookContent("handover_note","😀".repeat(2000)),true);
 assert.equal(validLogbookContent("observation"," ".repeat(200)),false);
 assert.equal(validLogbookContent("routine","x".repeat(2001)),false);
 assert.equal(validLogbookContent("incident","Nota"),false);
 assert.equal(validLogbookContent("__proto__","Nota"),false);
});
