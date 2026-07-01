import { NextResponse } from "next/server";

// POST /api/research/catalog-discovery/stop
// Signals a stop request. Because discovery runs are synchronous request-response cycles
// (each institution completes before the next starts), there is no long-running background
// process to kill. The UI uses this to stop triggering further run-one calls in sequence.
// Returns immediately so the client can display "stopped" state.
export async function POST() {
  return NextResponse.json({
    status: "stopped",
    message: "Discovery stopped. Current run will not start another institution.",
  });
}
