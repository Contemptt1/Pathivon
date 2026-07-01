import { NextResponse } from "next/server";
import { getAttemptsState, getQueueSnapshot } from "@/lib/research/national-runner";

// GET /api/research/national-runner/status
// Returns attempts counts and queue snapshot summary.
// Read-only. No state changes.
export async function GET() {
  try {
    const attempts = getAttemptsState();
    const snapshot = getQueueSnapshot();

    return NextResponse.json({
      attempts,
      queue_summary: snapshot?.summary ?? null,
      states: snapshot?.states ?? [],
      generated_at: snapshot?.generated_at ?? null,
    });
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
