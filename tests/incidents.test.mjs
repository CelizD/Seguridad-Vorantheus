import test from "node:test";
import assert from "node:assert/strict";
import {validIncident,validIncidentTransition,incidentState} from "../src/incidents.mjs";
test("incident validation",()=>{
 assert.equal(validIncident("access","medium","Title","Description"),true);
 assert.equal(validIncident("unknown","medium","Title","Description"),false);
 assert.equal(validIncident("access","__proto__","Title","Description"),false);
 assert.equal(validIncident("access","low","x".repeat(121),"Description"),false);
 assert.equal(validIncident("access","low","Title","  "),false);
 assert.equal(validIncident("access","low","Title","x".repeat(2001)),false);
 assert.equal(incidentState("resolved"),"resolved");assert.equal(incidentState("other"),"all");
});
test("incident state machine requires sequential transitions and notes",()=>{
 assert.equal(validIncidentTransition("open","in_review","Note"),true);
 assert.equal(validIncidentTransition("in_review","resolved","Note"),true);
 assert.equal(validIncidentTransition("open","resolved","Note"),false);
 assert.equal(validIncidentTransition("resolved","open","Note"),false);
 assert.equal(validIncidentTransition("open","in_review"," "),false);
 assert.equal(validIncidentTransition("open","in_review","x".repeat(1001)),false);
});
