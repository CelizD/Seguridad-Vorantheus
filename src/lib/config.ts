export function authConfig() {
  const url = process.env.SUPABASE_URL;
  const key = process.env.SUPABASE_PUBLISHABLE_KEY;
  if (!url || !key) return null;
  try {
    const parsed = new URL(url);
    if (parsed.username || parsed.password || parsed.search || parsed.hash) return null;
    if (parsed.protocol !== "https:" &&
      !(process.env.NODE_ENV !== "production" && parsed.protocol === "http:" && ["localhost", "127.0.0.1"].includes(parsed.hostname))) return null;
    if (!key.startsWith("sb_publishable_") && key.split(".").length !== 3) return null;
    // Reject accidentally configured legacy service_role JWTs.
    if (key.split(".").length === 3) {
      const claims = JSON.parse(Buffer.from(key.split(".")[1], "base64url").toString());
      if (claims.role !== "anon") return null;
    }
    return { url, key };
  } catch { return null; }
}
export const authCookieOptions = {
  httpOnly: true, secure: process.env.NODE_ENV === "production", sameSite: "lax" as const, path: "/",
};
export const supabaseCookieOptions = { ...authCookieOptions, name: "sv_auth_token" };
export const selectedOrganizationCookie = "sv_selected_organization";
