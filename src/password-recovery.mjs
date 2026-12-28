import { validSignupPassword } from "./identity.mjs";

export const isTokenHash = value => typeof value === "string" && value.length > 0 && value.length <= 512 && /^[a-zA-Z0-9_-]+$/.test(value);

// Validates everything local before verifyOtp, which consumes the single-use token.
export async function resetPassword(auth, { tokenHash, password, confirmation }) {
  if (!isTokenHash(tokenHash)) return "link";
  if (!validSignupPassword(password)) return "weak";
  if (password !== confirmation) return "mismatch";
  const verified = await auth.verifyOtp({ token_hash: tokenHash, type: "recovery" });
  if (verified.error) return "link";
  const updated = await auth.updateUser({ password });
  // Never keep the recovery session. After a change, revoke every session of the account.
  await auth.signOut({ scope: updated.error ? "local" : "global" });
  return updated.error ? "rejected" : "updated";
}
