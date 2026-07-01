import { NextResponse } from "next/server";
import { readProgramOutputs } from "@/lib/research/extraction-runner";

// GET /api/research/program-extraction/outputs
// Returns a summary of all extracted program output files found in PathivonData.
// Read-only. Never modifies files. No data is approved for product use here.
export async function GET() {
  try {
    const report = readProgramOutputs();
    return NextResponse.json(report);
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
