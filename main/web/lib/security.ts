// Minimal internal-origin guard for Ops Console mutation API routes.
// These routes write to local disk only — no production database — but we still
// reject cross-origin requests to prevent CSRF from external pages.
//
// Only requests from localhost are permitted. This is consistent with the Ops
// Console being a local-only tool accessible only to the founder on their machine.

import { type NextRequest } from "next/server";

export function assertInternalRequest(req: NextRequest): boolean {
  const origin = req.headers.get("origin");

  // No Origin header: same-origin browser navigation or direct server-to-server call.
  if (!origin) return true;

  try {
    const { hostname } = new URL(origin);
    return hostname === "localhost" || hostname === "127.0.0.1";
  } catch {
    return false;
  }
}
