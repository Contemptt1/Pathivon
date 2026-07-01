import { NextResponse } from "next/server";

// POST /api/research/catalog-runner/stop
// Signals a stop request. Snapshot runs are synchronous request-response cycles —
// there is no long-running background process to kill. The UI uses this endpoint
// to stop triggering further run-one calls. Returns immediately.
export async function POST() {
  return NextResponse.json({
    status: "stopped",
    message: "Snapshot runner stopped. Current snapshot will complete; no further institutions will run.",
  });
}
