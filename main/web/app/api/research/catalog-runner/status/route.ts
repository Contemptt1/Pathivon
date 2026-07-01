import { NextResponse } from "next/server";
import { getSnapshotSummary } from "@/lib/research/snapshot-runner";

// GET /api/research/catalog-runner/status
// Returns current checklist state: queued/partial/needs-review/blocked counts
// and which institutions are eligible for snapshot.
export async function GET() {
  try {
    const summary = getSnapshotSummary();
    return NextResponse.json(summary);
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
