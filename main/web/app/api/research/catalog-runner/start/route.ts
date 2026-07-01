import { NextRequest, NextResponse } from "next/server";
import {
  loadFullChecklistEntries,
  runSnapshot,
  checkEligibility,
  SNAPSHOT_BATCH_SIZE,
} from "@/lib/research/snapshot-runner";
import type { SnapshotRunResult } from "@/lib/research/snapshot-runner";

interface StartBody {
  batch_size?: number;
}

// POST /api/research/catalog-runner/start
// Runs a conservative snapshot batch.
// Batch is capped at SNAPSHOT_BATCH_SIZE (currently 1).
// No full-national run is possible.
// Does NOT extract programs. Does NOT mark any record complete.
export async function POST(req: NextRequest) {
  try {
    const body = (await req.json().catch(() => ({}))) as StartBody;
    const requestedSize =
      typeof body.batch_size === "number" ? body.batch_size : SNAPSHOT_BATCH_SIZE;
    const batchSize = Math.min(Math.max(1, requestedSize), SNAPSHOT_BATCH_SIZE);

    const entries = loadFullChecklistEntries();
    const targets = entries.filter((e) => checkEligibility(e).eligible).slice(0, batchSize);

    if (targets.length === 0) {
      return NextResponse.json({
        results: [],
        batch_size: 0,
        message:
          "No eligible records found — all queued records have been snapshotted, or none exist yet. Run Catalog Discovery first.",
      });
    }

    const results: SnapshotRunResult[] = [];
    for (const entry of targets) {
      results.push(await runSnapshot(entry));
    }

    const successes = results.filter((r) => r.status === "success").length;
    const failures = results.filter((r) => r.status === "failed").length;
    const skipped = results.filter((r) => r.status === "skipped").length;

    return NextResponse.json({
      results,
      batch_size: results.length,
      message: `Snapshot batch complete. ${successes} succeeded, ${failures} failed, ${skipped} skipped.`,
    });
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
