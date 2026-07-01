import { NextResponse } from "next/server";
import { getExtractionSummary } from "@/lib/research/extraction-runner";

// GET /api/research/program-extraction/status
// Returns extraction pipeline summary: counts by status, next eligible institution.
// Read-only. No extraction performed.
export async function GET() {
  try {
    const summary = getExtractionSummary();
    return NextResponse.json(summary);
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
