// Static check only; no network calls, writes or secret output.
export function stagingErrors(env) {
  const errors = [];
  const ref = env.STAGING_SUPABASE_PROJECT_REF ?? "";
  const host = env.STAGING_APP_HOST ?? "";
  if (!/^[a-z0-9]{20}$/.test(ref)) errors.push("Set the independently verified staging project reference.");
  if (env.SUPABASE_URL !== "https://" + ref + ".supabase.co") errors.push("Supabase URL must match the staging project reference exactly.");
  if (!/^(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$/.test(host))
    errors.push("Set the independently verified staging hostname.");
  if (env.GUARD_APP_ORIGIN !== "https://" + host) errors.push("Set the exact staging HTTPS origin (no path or trailing slash).");
  const key = env.SUPABASE_PUBLISHABLE_KEY ?? "";
  let publicKey = /^sb_publishable_[A-Za-z0-9_-]+$/.test(key);
  if (!publicKey) {
    try {
      const parts = key.split(".");
      if (parts.length !== 3 || parts.some(p => !/^[A-Za-z0-9_-]+$/.test(p))) throw new Error();
      const payload = JSON.parse(Buffer.from(parts[1], "base64url").toString());
      publicKey = payload.role === "anon" && payload.ref === ref;
    } catch { publicKey = false; }
  }
  if (!publicKey) errors.push("Web requires a publishable key or matching legacy anon JWT, not a privileged key.");
  if (!/^[a-f0-9]{64}$/.test(env.PATROL_EVIDENCE_SERVER_KEY ?? "")) errors.push("Configure the 32-byte dedicated evidence key.");
  for (const name of Object.keys(env)) {
    if (!env[name]) continue;
    if (/SERVICE_ROLE|SUPABASE_SECRET|DATABASE_URL|POSTGRES_PASSWORD/.test(name)
        || (name.startsWith("NEXT_PUBLIC_") && /EVIDENCE|SECRET|PRIVATE|PASSWORD|TOKEN/.test(name)))
      errors.push("Privileged or sensitive environment variable present in web environment.");
  }
  if (env.STAGING_CONFIRMED !== "1") errors.push("Confirm the project and hostname are non-production by setting STAGING_CONFIRMED=1.");
  return [...new Set(errors)];
}
