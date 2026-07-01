import { NextRequest, NextResponse } from "next/server";
import { runNationalBatch } from "@/lib/research/national-runner";

interface RunOneBody {
  unit_id: string;
  dry_run?: boolean;
}

// POST /api/research/national-runner/run-one
// Runs the full research pipeline for a single institution (Stages 3–6).
// Stops at promotion_candidate_ready — promotion requires founder approval.
// Does NOT approve candidates. Does NOT set approved_for_product.
// Returns final_state derived from eligible_candidates count.
export async function POST(req: NextRequest) {
  try {
    const body = (await req.json().catch(() => ({}))) as RunOneBody;
    const { unit_id, dry_run = false } = body;

    if (!unit_id || typeof unit_id !== "string") {
      return NextResponse.json(
        { error: "unit_id is required (string, IPEDS UNITID)" },
        { status: 400 }
      );
    }

    const result = await runNationalBatch(unit_id, { dryRun: dry_run });

    const statusCode =
      result.run_status === "failed" ? 500 :
      result.run_status === "blocked" ? 422 :
      200;

    return NextResponse.json({ result }, { status: statusCode });
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
