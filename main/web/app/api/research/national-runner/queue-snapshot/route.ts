import { NextResponse } from "next/server";
import { getQueueSnapshot } from "@/lib/research/national-runner";

// GET /api/research/national-runner/queue-snapshot
// Returns the current national runner queue snapshot.
// Read-only. No state changes.
export async function GET() {
  try {
    const snapshot = getQueueSnapshot();
    if (!snapshot) {
      return NextResponse.json({
        snapshot: null,
        message: "No queue snapshot found. Run at least one institution to generate the snapshot.",
      });
    }
    return NextResponse.json({ snapshot });
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
