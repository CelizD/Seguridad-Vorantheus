import type { NextConfig } from "next";
const dev = process.env.NODE_ENV === "development";
// 'unsafe-inline' is required by Next's inline bootstrap scripts until nonces are adopted.
const csp = [
  "default-src 'self'",
  `script-src 'self' 'unsafe-inline'${dev ? " 'unsafe-eval'" : ""}`,
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' data: blob:",
  "media-src 'self' blob:",
  `connect-src 'self'${dev ? " ws:" : ""}`,
  "worker-src 'self'",
  "frame-ancestors 'none'", "base-uri 'self'", "object-src 'none'", "form-action 'self'",
].join("; ");
const nextConfig: NextConfig = {
  poweredByHeader: false,
  async headers() {
    return [
      { source: "/:path*", headers: [
          { key: "X-Content-Type-Options", value: "nosniff" },
          { key: "X-Frame-Options", value: "DENY" },
          { key: "Referrer-Policy", value: "no-referrer" },
      ]},
      // The printable label sheet sends its own, stricter policy.
      { source: "/((?!account/patrols/print/sheet).*)", headers: [{ key: "Content-Security-Policy", value: csp }] },
      { source: "/guard-sw.js", headers: [{key:"Cache-Control",value:"no-cache, no-store, must-revalidate"}] },
      { source: "/:path*", has: [{ type:"header", key:"next-action" }], headers: [{key:"Cache-Control",value:"private, no-store, max-age=0"}] },
    ];
  },
};
export default nextConfig;
