import { NextResponse } from "next/server";
import { getReviewQueueStatus } from "@/lib/research/program-review";

// GET /api/research/program-review/status
// Returns review queue status across all institutions that have extraction output.
// Read-only. No review decisions created or modified.
export async function GET() {
  try {
    const status = getReviewQueueStatus();
    return NextResponse.json(status);
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
