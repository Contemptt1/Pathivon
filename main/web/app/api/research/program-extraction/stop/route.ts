import { NextResponse } from "next/server";

// POST /api/research/program-extraction/stop
// Best-effort stop signal. Current extraction will complete; no further runs will start.
// The actual stop is enforced client-side via the stopRef flag.
export async function POST() {
  return NextResponse.json({
    message:
      "Stop signal received. Current extraction will complete; no further institutions will run.",
  });
}
