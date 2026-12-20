import "server-only";
import { createServerClient } from "@supabase/ssr";
import { cookies } from "next/headers";
import { authConfig, authCookieOptions, supabaseCookieOptions } from "./config";
export async function serverSupabase() {
  const config = authConfig();
  if (!config) throw new Error("Supabase Auth configuration required");
  const jar = await cookies();
  return createServerClient(config.url, config.key, {
    cookieOptions: supabaseCookieOptions,
    global: { fetch: (url, options) => fetch(url, { ...options, cache: "no-store" }) },
    cookies: {
      getAll: () => jar.getAll(),
      setAll: (values) => {
        // In Server Components cookies are read-only; proxy refreshes first.
        // In Server Actions cookie mutations are supported.
        for (const { name, value, options } of values) {
          try { jar.set(name, value, { ...options, ...authCookieOptions }); }
          catch { /* read-only server component */ }
        }
      },
    },
  });
}
