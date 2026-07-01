import { NextResponse } from "next/server";
import { stopSweep } from "@/lib/research/national-sweep";

// POST /api/research/national-runner/stop
// Aborts the running sweep. Safe to call when no sweep is active.
export async function POST() {
  try {
    const result = stopSweep();
    if (!result.stopped) {
      return NextResponse.json({ stopped: false, message: result.reason }, { status: 200 });
    }
    return NextResponse.json({ stopped: true, message: "Sweep stopped." });
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
