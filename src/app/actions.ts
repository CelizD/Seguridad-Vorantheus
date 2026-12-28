"use server";
import { cookies } from "next/headers";
import { redirect } from "next/navigation";
import { revalidatePath } from "next/cache";
import { authConfig, authCookieOptions, selectedOrganizationCookie } from "../lib/config";
import { serverSupabase } from "../lib/supabase";
import { loadContext, requireIdentity } from "../lib/context";
import { normalizeEmail, isEmail, isUuid, isInvitationCode, isInviteRole, validSignupPassword, selectMembership } from "../identity.mjs";
import { isTokenHash, resetPassword } from "../password-recovery.mjs";

function input(form: FormData, key: string) {
  const value = form.get(key);
  return typeof value === "string" ? value : "";
}
async function setSelection(id: string) {
  (await cookies()).set(selectedOrganizationCookie, id, { ...authCookieOptions, maxAge: 60 * 60 * 24 * 7 });
}
async function clearSelection() {
  (await cookies()).set(selectedOrganizationCookie, "", { ...authCookieOptions, maxAge: 0 });
}
export async function login(form: FormData) {
  if (!authConfig()) redirect("/?status=config");
  const email = normalizeEmail(input(form, "email"));
  const password = input(form, "password");
  if (!isEmail(email) || !password || password.length > 128) redirect("/?status=login");
  const supabase = await serverSupabase();
  const { data, error } = await supabase.auth.signInWithPassword({ email, password });
  if (error || !data.user?.email_confirmed_at) {
    if (data.session) await supabase.auth.signOut({ scope: "local" });
    redirect("/?status=login");
  }
  await clearSelection();
  redirect("/account");
}
export async function signUp(form: FormData) {
  if (!authConfig()) redirect("/?status=config");
  const email = normalizeEmail(input(form, "email"));
  const password = input(form, "password");
  if (!isEmail(email) || !validSignupPassword(password)) redirect("/?status=signup");
  const supabase = await serverSupabase();
  const { data, error } = await supabase.auth.signUp({ email, password });
  // Do not disclose whether a registered address already exists.
  if (data.session) await supabase.auth.signOut({ scope: "local" });
  await clearSelection();
  if (error && error.status && error.status >= 500) redirect("/?status=unavailable");
  redirect("/?status=check-email");
}
export async function confirmEmail(form: FormData) {
  if (!authConfig()) redirect("/?status=config");
  const token_hash = input(form,"token_hash");
  if (!token_hash || token_hash.length > 512 || !/^[a-zA-Z0-9_-]+$/.test(token_hash)) redirect("/?status=confirm");
  const supabase = await serverSupabase();
  const { error } = await supabase.auth.verifyOtp({ token_hash, type: "email" });
  if (error) redirect("/?status=confirm");
  await clearSelection();
  redirect("/account");
}
export async function requestPasswordReset(form: FormData) {
  if (!authConfig()) redirect("/?status=config");
  const email = normalizeEmail(input(form, "email"));
  if (!isEmail(email)) redirect("/auth/recover?status=email");
  const supabase = await serverSupabase();
  // Same answer for every address: errors here could disclose whether an account exists.
  await supabase.auth.resetPasswordForEmail(email);
  redirect("/auth/recover?status=sent");
}
export async function completePasswordReset(form: FormData) {
  if (!authConfig()) redirect("/?status=config");
  const tokenHash = input(form, "token_hash");
  const supabase = await serverSupabase();
  const result = await resetPassword(supabase.auth, { tokenHash, password: input(form, "password"), confirmation: input(form, "confirmation") });
  // The token is still unused after a local validation error, so keep it in the form.
  if ((result === "weak" || result === "mismatch") && isTokenHash(tokenHash))
    redirect(`/auth/reset?token_hash=${tokenHash}&type=recovery&status=${result}`);
  if (result !== "updated") redirect(`/auth/recover?status=${result === "rejected" ? "rejected" : "link"}`);
  await clearSelection();
  redirect("/?status=password-updated");
}
export async function logout() {
  if (authConfig()) {
    const supabase = await serverSupabase();
    // On network failure explicitly remove this app's auth chunks, not just the selection.
    const jar = await cookies();
    try { await supabase.auth.signOut({ scope: "local" }); }
    catch { /* local cleanup still takes place */ }
    finally {
      for (const { name } of jar.getAll()) {
        if (/^sv_auth_token(?:-code-verifier)?(?:\.\d+)?$/.test(name)) jar.set(name,"",{...authCookieOptions,maxAge:0});
      }
      await clearSelection();
    }
  } else await clearSelection();
  redirect("/");
}
export async function chooseOrganization(form: FormData) {
  const { memberships } = await loadContext();
  const id = input(form, "organization");
  if (!selectMembership(memberships, id)) redirect("/account?status=selection");
  await setSelection(id);
  redirect("/account");
}
export async function acceptInvitation(form: FormData) {
  const { supabase } = await requireIdentity();
  const code = input(form,"code").trim().toLowerCase();
  if (!isInvitationCode(code)) redirect("/account?status=invite");
  const { data, error } = await supabase.rpc("accept_organization_invitation", { p_code: code });
  if (error || !isUuid(data)) redirect("/account?status=invite");
  await setSelection(data);
  redirect("/account?status=accepted");
}
export type InviteState = { error?: string; code?: string; expiresAt?: string };
export async function createInvitation(_previous: InviteState, form: FormData): Promise<InviteState> {
  const { supabase, selected } = await loadContext();
  if (!selected || selected.role !== "owner" || input(form,"organization") !== selected.id) return { error: "No tienes permiso para generar invitaciones." };
  const email = normalizeEmail(input(form,"email"));
  const role = input(form,"role");
  if (!isEmail(email) || !isInviteRole(role)) return { error: "Revisa el correo y el rol." };
  const { data, error } = await supabase.rpc("create_organization_invitation", { p_org: selected.id, p_email: email, p_role: role });
  const row = data?.[0];
  if (error || !row || !isInvitationCode(row.code)) return { error: "No se pudo generar la invitación. Comprueba que esa cuenta no pertenezca a la empresa." };
  revalidatePath("/account");
  return { code: row.code, expiresAt: row.expires_at };
}
export async function revokeInvitation(form: FormData) {
  const { supabase, selected } = await loadContext();
  const id = input(form,"invitation");
  if (!selected || selected.role !== "owner" || input(form,"organization") !== selected.id || !isUuid(id)) redirect("/account?status=revoke");
  const { data, error } = await supabase.rpc("revoke_organization_invitation", { p_org: selected.id, p_invitation_id: id });
  redirect(error || !data ? "/account?status=revoke" : "/account?status=revoked");
}
