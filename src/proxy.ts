import { createServerClient } from "@supabase/ssr";
import { NextRequest, NextResponse } from "next/server";
import { authConfig, authCookieOptions, supabaseCookieOptions } from "./lib/config";
export async function proxy(request: NextRequest) {
  const config = authConfig();
  let response = NextResponse.next({ request });
  if (config) {
    const supabase = createServerClient(config.url, config.key, {
      cookieOptions: supabaseCookieOptions,
    global: { fetch: (url, options) => fetch(url, { ...options, cache: "no-store" }) },
      cookies: {
        getAll: () => request.cookies.getAll(),
        setAll: (values, headers) => {
          for (const { name, value } of values) request.cookies.set(name, value);
          // Preserve previously emitted cookies and auth cache headers on repeated callbacks.
          const previous = response;
          response = NextResponse.next({ request });
          for (const cookie of previous.cookies.getAll()) response.cookies.set(cookie);
          for (const { name, value, options } of values) {
            response.cookies.set(name, value, { ...options, ...authCookieOptions });
          }
          for (const [key, value] of Object.entries(headers)) response.headers.set(key, value);
        },
      },
    });
    // Refresh per request; pages/actions independently revalidate identity and membership.
    await supabase.auth.getUser();
  }
  response.headers.set("cache-control", "private, no-store, max-age=0");
  response.headers.set("expires", "0");
  response.headers.set("pragma", "no-cache");
  return response;
}
export const config = { matcher: ["/", "/account/:path*", "/client/:path*", "/auth/:path*", "/staff/:path*", "/guard/:path*", "/api/guard/:path*", "/api/personnel/:path*"] };
