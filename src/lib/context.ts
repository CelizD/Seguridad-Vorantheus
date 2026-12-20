import "server-only";
import { cookies } from "next/headers";
import { redirect } from "next/navigation";
import { serverSupabase } from "./supabase";
import { selectedOrganizationCookie } from "./config";
import { isUuid, selectMembership } from "../identity.mjs";
export type Membership = { id: string; name: string; role: string; status: string };
export async function requireIdentity() {
  const supabase = await serverSupabase();
  const { data: { user }, error } = await supabase.auth.getUser();
  if (error || !user || !user.email || !user.email_confirmed_at) return redirect("/?status=session");
  return { supabase, user };
}
export async function loadContext() {
  const { supabase, user } = await requireIdentity();
  // Both queries use the authenticated user's token and database RLS.
  const [orgs, members] = await Promise.all([
    supabase.from("organizations").select("id,name"),
    supabase.from("organization_members").select("organization_id,role,status").eq("user_id", user.id).eq("status","active"),
  ]);
  if (orgs.error || members.error) throw new Error("Could not load account");
  const roles = new Map((members.data ?? []).map(item => [item.organization_id, item]));
  const memberships: Membership[] = (orgs.data ?? []).flatMap(org => {
    const member = roles.get(org.id);
    return member && isUuid(org.id) ? [{ id: org.id, name: org.name, role: member.role, status: member.status }] : [];
  });
  memberships.sort((a,b) => a.name.localeCompare(b.name, "es"));
  const selected = selectMembership(memberships, (await cookies()).get(selectedOrganizationCookie)?.value);
  return { supabase, user, memberships, selected };
}
