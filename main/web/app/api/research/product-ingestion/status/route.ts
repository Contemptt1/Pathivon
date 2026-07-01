import { NextResponse } from "next/server";
import { getProductIngestionStatus } from "@/lib/research/product-ingestion";

// GET /api/research/product-ingestion/status
// Returns ingestion status for all institutions that have Stage 7 export files.
// Read-only. No files created or modified.
export async function GET() {
  try {
    const status = getProductIngestionStatus();
    return NextResponse.json(status);
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
