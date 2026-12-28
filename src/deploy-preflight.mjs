import { stagingErrors } from "./staging-preflight.mjs";

// Static check only. Without DEPLOY_TARGET the staging rules apply, exactly as before.
export function deployErrors(env) {
  const target = env.DEPLOY_TARGET || "staging";
  if (target === "staging") return stagingErrors(env);
  if (target !== "production") return ["DEPLOY_TARGET must be staging or production."];
  // Production obeys the same technical rules, with its own separately confirmed identifiers.
  const errors = stagingErrors({ ...env,
    STAGING_SUPABASE_PROJECT_REF: env.PRODUCTION_SUPABASE_PROJECT_REF,
    STAGING_APP_HOST: env.PRODUCTION_APP_HOST,
    STAGING_CONFIRMED: env.PRODUCTION_CONFIRMED,
  }).map(error => error.replace("non-production by setting STAGING_CONFIRMED", "production by setting PRODUCTION_CONFIRMED").replaceAll("staging", "production"));
  if (env.STAGING_CONFIRMED) errors.push("Remove STAGING_CONFIRMED from the production environment.");
  if (env.STAGING_SUPABASE_PROJECT_REF && env.STAGING_SUPABASE_PROJECT_REF === env.PRODUCTION_SUPABASE_PROJECT_REF)
    errors.push("Production must not reuse the staging Supabase project.");
  if (env.VERCEL_ENV === "preview") errors.push("Preview deployments must not use production settings.");
  return errors;
}
