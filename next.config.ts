import type { NextConfig } from "next";
const nextConfig: NextConfig = {
  poweredByHeader: false,
  async headers() {
    return [
      { source: "/:path*", headers: [
          { key: "X-Content-Type-Options", value: "nosniff" },
          { key: "X-Frame-Options", value: "DENY" },
          { key: "Referrer-Policy", value: "no-referrer" },
          { key: "Content-Security-Policy", value: "frame-ancestors 'none'; base-uri 'self'; object-src 'none'; form-action 'self'" },
      ]},
      { source: "/guard-sw.js", headers: [{key:"Cache-Control",value:"no-cache, no-store, must-revalidate"}] },
      { source: "/:path*", has: [{ type:"header", key:"next-action" }], headers: [{key:"Cache-Control",value:"private, no-store, max-age=0"}] },
    ];
  },
};
export default nextConfig;
