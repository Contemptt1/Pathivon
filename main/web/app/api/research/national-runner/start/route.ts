import { NextResponse } from "next/server";
import { startSweep } from "@/lib/research/national-sweep";

// POST /api/research/national-runner/start
// Kicks off the full national sweep in the background.
// Returns 409 if a sweep is already running.
export async function POST() {
  try {
    const result = await startSweep();
    if (!result.started) {
      return NextResponse.json({ error: result.reason }, { status: 409 });
    }
    return NextResponse.json({ started: true, message: "Sweep started in background." });
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
