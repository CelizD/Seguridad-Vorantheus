import test from "node:test";
import assert from "node:assert/strict";
import { deployErrors } from "../src/deploy-preflight.mjs";

const ref = "abcdefghijklmnopqrst";
const common = { SUPABASE_URL: `https://${ref}.supabase.co`, GUARD_APP_ORIGIN: "https://app.example.test",
  SUPABASE_PUBLISHABLE_KEY: "sb_publishable_synthetic", PATROL_EVIDENCE_SERVER_KEY: "a".repeat(64) };
const staging = { ...common, STAGING_SUPABASE_PROJECT_REF: ref, STAGING_APP_HOST: "app.example.test", STAGING_CONFIRMED: "1" };
const production = { ...common, DEPLOY_TARGET: "production", PRODUCTION_SUPABASE_PROJECT_REF: ref,
  PRODUCTION_APP_HOST: "app.example.test", PRODUCTION_CONFIRMED: "1" };

test("staging stays the default", () => assert.deepEqual(deployErrors(staging), []));
test("a confirmed production configuration passes", () => assert.deepEqual(deployErrors(production), []));
test("production needs its own confirmation and project", () => {
  for (const override of [{ PRODUCTION_CONFIRMED: "" }, { PRODUCTION_SUPABASE_PROJECT_REF: "" }, { STAGING_CONFIRMED: "1" },
    { STAGING_SUPABASE_PROJECT_REF: ref }, { VERCEL_ENV: "preview" }, { SUPABASE_SERVICE_ROLE_KEY: "synthetic" }, { DEPLOY_TARGET: "prod" }])
    assert.ok(deployErrors({ ...production, ...override }).length, JSON.stringify(override));
});
test("staging variables alone never authorize production", () =>
  assert.ok(deployErrors({ ...staging, DEPLOY_TARGET: "production" }).length));
