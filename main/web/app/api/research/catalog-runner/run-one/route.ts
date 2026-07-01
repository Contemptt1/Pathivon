import { NextRequest, NextResponse } from "next/server";
import {
  loadFullChecklistEntries,
  runSnapshot,
  checkEligibility,
  getNextEligibleEntry,
} from "@/lib/research/snapshot-runner";

interface RunOneBody {
  unit_id?: string;
}

// POST /api/research/catalog-runner/run-one
// Snapshots exactly one institution.
// If unit_id is provided, runs for that specific checklist entry.
// Otherwise picks the next eligible queued record.
// Does NOT extract programs. Does NOT mark any record complete.
export async function POST(req: NextRequest) {
  try {
    const body = (await req.json().catch(() => ({}))) as RunOneBody;
    const { unit_id } = body;

    const entries = loadFullChecklistEntries();

    let target = null;
    if (unit_id) {
      target = entries.find((e) => e.unit_id === unit_id) ?? null;
      if (!target) {
        return NextResponse.json(
          { error: `Checklist entry for unit_id ${unit_id} not found` },
          { status: 404 }
        );
      }
      const elig = checkEligibility(target);
      if (!elig.eligible) {
        return NextResponse.json(
          { error: `Institution ${unit_id} is not eligible for snapshot: ${elig.reason}` },
          { status: 400 }
        );
      }
    } else {
      target = getNextEligibleEntry();
    }

    if (!target) {
      return NextResponse.json({
        result: null,
        message: "No eligible records found — all queued records have been snapshotted or none exist.",
      });
    }

    const result = await runSnapshot(target);
    return NextResponse.json({ result });
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
