import "server-only";
import { redirect } from "next/navigation";
import { authConfig } from "./config";
import { requireIdentity } from "./context";
import { isStaffRole } from "../administration.mjs";
import type { SupabaseClient } from "@supabase/supabase-js";
export async function staffRole(supabase:SupabaseClient) {
  const { data,error }=await supabase.rpc("my_staff_role");
  if(error) throw new Error("Could not resolve platform permissions");
  return isStaffRole(data) ? data : null;
}
export async function requireStaff() {
  if(!authConfig()) redirect("/?status=config");
  const {supabase,user}=await requireIdentity();
  const role=await staffRole(supabase);
  if(!role) redirect("/account?status=forbidden");
  return {supabase,user,role};
}
