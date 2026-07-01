import { NextResponse } from "next/server";
import { getVerificationQueueStatus } from "@/lib/research/program-verification";

// GET /api/research/program-verification/status
// Returns verification status for all institutions that have extraction output.
// Read-only. No verification decisions created or modified.
export async function GET() {
  try {
    const status = getVerificationQueueStatus();
    return NextResponse.json(status);
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
