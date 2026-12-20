import { createClient } from "@supabase/supabase-js";
import { isUuid } from "../src/identity.mjs";
// Callable only by an authorized Vorantheus operator using a trusted server shell.
const [approved,approvalId,userId,...nameParts] = process.argv.slice(2);
const name = nameParts.join(" ").trim();
if (approved !== "--approved" || !isUuid(approvalId) || !isUuid(userId) || !name || name.length > 160) {
  console.error("Usage: npm run provision -- --approved APPROVAL_UUID OWNER_USER_UUID \"Company name\"");
  process.exit(2);
}
const url = process.env.SUPABASE_URL, key=process.env.SUPABASE_SERVICE_ROLE_KEY;
if (!url || !key || !url.startsWith("https://")) {
  console.error("Configure the trusted server URL and service credential."); process.exit(2);
}
const client = createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false}});
const {data,error} = await client.rpc("provision_organization",{p_approval_id:approvalId,p_name:name,p_owner_user_id:userId});
if (error || !isUuid(data)) { console.error("Provisioning failed. Verify the approved request, verified owner and server configuration."); process.exit(1); }
console.log("Organization ID:",data);
