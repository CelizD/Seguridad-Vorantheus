import {createClient} from "@supabase/supabase-js";
import {validEvidenceKey} from "../src/patrol-evidence.mjs";
const {SUPABASE_URL:url,SUPABASE_SERVICE_ROLE_KEY:service,PATROL_EVIDENCE_SERVER_KEY:key}=process.env;
if(process.argv[2]!=="--approved"||!url?.startsWith("https://")||!service||!validEvidenceKey(key)){
 console.error("Usage: trusted shell with SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY and PATROL_EVIDENCE_SERVER_KEY (64 lower-case hex chars): npm run configure:evidence -- --approved");process.exit(2);
}
const client=createClient(url,service,{auth:{persistSession:false,autoRefreshToken:false}});
const {error}=await client.rpc("configure_patrol_evidence_key",{p_key:key});
if(error){console.error("Evidence key configuration failed. Check privileged access and migration 010.");process.exit(1);}
console.log("Evidence key configured. Set the same dedicated key in the web server environment (never NEXT_PUBLIC).");
