import { NextResponse } from "next/server";
import { getPromotionQueueStatus } from "@/lib/research/program-promotion";

// GET /api/research/program-promotion/status
// Returns promotion queue status for all institutions that have Stage 6 output.
// Read-only. No approval records created or modified.
export async function GET() {
  try {
    const status = getPromotionQueueStatus();
    return NextResponse.json(status);
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
