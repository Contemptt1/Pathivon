import { NextRequest, NextResponse } from "next/server";
import {
  loadExtractionChecklistEntries,
  extractFromSnapshot,
  checkExtractionEligibility,
  EXTRACTION_BATCH_SIZE,
} from "@/lib/research/extraction-runner";
import type { ExtractionRunResult } from "@/lib/research/extraction-runner";

interface StartBody {
  batch_size?: number;
  force?: boolean;
}

// POST /api/research/program-extraction/start
// Runs a small controlled extraction batch.
// Capped at EXTRACTION_BATCH_SIZE (currently 3). No full national run.
// Does NOT approve data. Does NOT mark records complete.
export async function POST(req: NextRequest) {
  try {
    const body = (await req.json().catch(() => ({}))) as StartBody;
    const requested =
      typeof body.batch_size === "number" ? body.batch_size : EXTRACTION_BATCH_SIZE;
    const batchSize = Math.min(Math.max(1, requested), EXTRACTION_BATCH_SIZE);
    const force = body.force === true;

    const entries = loadExtractionChecklistEntries();
    const targets = entries
      .filter((e) => checkExtractionEligibility(e, force).eligible)
      .slice(0, batchSize);

    if (targets.length === 0) {
      return NextResponse.json({
        results: [],
        batch_size: 0,
        message:
          "No eligible records found. All partial institutions either lack snapshots " +
          "or have already been extracted.",
      });
    }

    const results: ExtractionRunResult[] = [];
    for (const entry of targets) {
      results.push(await extractFromSnapshot(entry, force));
    }

    const successes = results.filter((r) => r.status === "success").length;
    const failures = results.filter((r) => r.status === "failed").length;
    const skipped = results.filter((r) => r.status === "skipped").length;
    const totalPrograms = results.reduce((acc, r) => acc + r.programs_found, 0);

    return NextResponse.json({
      results,
      batch_size: results.length,
      total_programs_extracted: totalPrograms,
      message: `Extraction batch complete. ${successes} succeeded, ${failures} failed, ${skipped} skipped. ${totalPrograms} total programs extracted.`,
    });
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
