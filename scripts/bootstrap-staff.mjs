import { createClient } from "@supabase/supabase-js";
import { isUuid } from "../src/identity.mjs";
const [approved,userId,...extra]=process.argv.slice(2);
const url=process.env.SUPABASE_URL,key=process.env.SUPABASE_SERVICE_ROLE_KEY;
if(approved!=="--approved"||!isUuid(userId)||extra.length||!url?.startsWith("https://")||!key){
  console.error("Usage in a trusted server shell: npm run bootstrap:staff -- --approved VERIFIED_USER_UUID");
  process.exit(2);
}
const supabase=createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false}});
const {data,error}=await supabase.rpc("bootstrap_platform_staff",{p_user_id:userId.toLowerCase()});
if(error||data!==userId.toLowerCase()){console.error("Bootstrap failed. Confirm that the verified account is approved and Staff has not already been initialized.");process.exit(1);}
console.log("Staff superadministrator initialized:",data);
