import test from "node:test";
import assert from "node:assert/strict";
import { stagingErrors } from "../src/staging-preflight.mjs";
const ref = "abcdefghijklmnopqrst";
const base = { STAGING_SUPABASE_PROJECT_REF: ref, SUPABASE_URL: "https://"+ref+".supabase.co",
  STAGING_APP_HOST:"staging.example.test", GUARD_APP_ORIGIN:"https://staging.example.test",
  SUPABASE_PUBLISHABLE_KEY:"sb_publishable_synthetic", PATROL_EVIDENCE_SERVER_KEY:"a".repeat(64), STAGING_CONFIRMED:"1" };
const jwt = (role, project) => ["e30",Buffer.from(JSON.stringify({role,ref:project})).toString("base64url"),"synthetic"].join(".");
test("valid static staging settings",()=>assert.deepEqual(stagingErrors(base),[]));
test("empty or mismatched project, domain, confirmation fails",()=>{
  for (const override of [{SUPABASE_URL:"https://other.supabase.co"},{GUARD_APP_ORIGIN:"https://staging.example.test/"},{STAGING_CONFIRMED:"0"},{STAGING_SUPABASE_PROJECT_REF:""},{STAGING_APP_HOST:"bad_host"}]) assert.ok(stagingErrors({...base,...override}).length);
});
test("only public keys; matching legacy anon accepted",()=>{
  assert.deepEqual(stagingErrors({...base,SUPABASE_PUBLISHABLE_KEY:jwt("anon",ref)}),[]);
  for(const key of ["", "sb_secret_synthetic", jwt("service_role",ref), jwt("anon","anotherproject")]) assert.ok(stagingErrors({...base,SUPABASE_PUBLISHABLE_KEY:key}).length);
});
test("reject privileged vars, bad evidence key and leak no values",()=>{
  for(const name of ["SUPABASE_SERVICE_ROLE_KEY","DATABASE_URL","NEXT_PUBLIC_PATROL_EVIDENCE_SERVER_KEY","SUPABASE_SECRET_KEY"]) {
    const errors=stagingErrors({...base,[name]:"fake-secret-value"});
    assert.ok(errors.length);assert.ok(!JSON.stringify(errors).includes("fake-secret-value"));
  }
  assert.ok(stagingErrors({...base,PATROL_EVIDENCE_SERVER_KEY:"xyz"}).length);
});
