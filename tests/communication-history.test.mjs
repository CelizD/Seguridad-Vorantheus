import {test} from "node:test";
import assert from "node:assert/strict";
import {validCommunicationHistoryFilters,validCommunicationHistory,defaultCommunicationHistoryRange} from "../src/communication-history.mjs";
const org="00000000-0000-4000-8000-000000000001",site="00000000-0000-4000-8000-000000000002",id="00000000-0000-4000-8000-000000000003",channel="00000000-0000-4000-8000-000000000004";
const from="2026-12-01",until="2026-12-22";
test("Historial: roles, filtros y fechas limitadas",()=>{
 assert.equal(validCommunicationHistoryFilters("guard",from,until,null,"active","personal",null),true);
 assert.equal(validCommunicationHistoryFilters("owner",from,until,"operations","all","site",id),true);
 for(const role of ["guard","monitor","supervisor"]){
  for(const [state,scope] of [["all","personal"],["archived","personal"],["active","site"]])assert.equal(validCommunicationHistoryFilters(role,from,until,null,state,scope,null),false);
 }
 for(const role of ["auditor","hr","operations","support",null])assert.equal(validCommunicationHistoryFilters(role,from,until,null,"active","personal",null),false);
 for(const [start,end] of [["2026-02-30",until],[from,"2027-01-10"],[from,from],[until,from]])assert.equal(validCommunicationHistoryFilters("owner",start,end,null,"active","personal",null),false);
 assert.equal(validCommunicationHistoryFilters("owner",from,until,"__proto__","active","site",null),false);
 assert.equal(validCommunicationHistoryFilters("owner",from,until,null,"active","site","bad"),false);
 assert.deepEqual(defaultCommunicationHistoryRange(Date.parse("2026-12-21T15:00:00Z")),{from:"2026-12-15",until:"2026-12-22"});
});
const row=()=>({message_id:id,channel_id:channel,channel_code:"OPS",channel_kind:"operations",archived:false,sent_at:"2026-12-21T15:00:00Z",mine:false,acknowledged_at:"2026-12-21T16:00:00Z"});
const report=()=>({format:"vorantheus-communication-history-v1",organization_id:org,site_id:site,scope:"personal",state:"active",kind:null,from,until,as_of:"2026-12-21T17:00:00Z",rows:[row()]});
const valid=data=>validCommunicationHistory(data,org,site,from,until,null,"active","personal");
test("Proyección de historial acepta sólo metadatos esperados",()=>{
 assert.equal(valid(report()),true);
 for(const key of ["body","sender_user_id","reader_user_id","reader_role","request_id","acknowledgment_count"]){
  const d=report();d.rows[0][key]="private";assert.equal(valid(d),false);
 }
 for(const patch of [{archived:true},{acknowledged_at:null},{acknowledged_at:"2026-12-21T14:00:00Z"},{mine:true},{sent_at:until+"T00:00:00Z"},{channel_kind:"unknown"},{channel_code:"<script>"}]){
  const d=report();Object.assign(d.rows[0],patch);assert.equal(valid(d),false);
 }
 const dup=report();dup.rows.push(row());assert.equal(valid(dup),false);
 const foreign=report();foreign.site_id=org;assert.equal(valid(foreign),false);
 const extra=report();extra.body="private";assert.equal(valid(extra),false);
});
