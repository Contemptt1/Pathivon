import { NextRequest, NextResponse } from "next/server";
import {
  loadExtractionChecklistEntries,
  extractFromSnapshot,
  checkExtractionEligibility,
  getNextEligibleForExtraction,
} from "@/lib/research/extraction-runner";

interface RunOneBody {
  unit_id?: string;
  force?: boolean;
}

// POST /api/research/program-extraction/run-one
// Extracts programs from exactly one institution's saved snapshot.
// Picks the next eligible partial record unless unit_id is specified.
// Does NOT approve data. Does NOT mark records complete. Does NOT browse the web.
export async function POST(req: NextRequest) {
  try {
    const body = (await req.json().catch(() => ({}))) as RunOneBody;
    const { unit_id, force = false } = body;

    const entries = loadExtractionChecklistEntries();
    let target = null;

    if (unit_id) {
      target = entries.find((e) => e.unit_id === unit_id) ?? null;
      if (!target) {
        return NextResponse.json(
          { error: `Checklist entry for unit_id ${unit_id} not found` },
          { status: 404 }
        );
      }
      const elig = checkExtractionEligibility(target, force);
      if (!elig.eligible) {
        return NextResponse.json(
          {
            error: `Institution ${unit_id} is not eligible for extraction: ${elig.reason}`,
          },
          { status: 400 }
        );
      }
    } else {
      target = getNextEligibleForExtraction(force);
    }

    if (!target) {
      return NextResponse.json({
        result: null,
        message:
          "No eligible institutions found. All partial records either lack snapshots, " +
          "have already been extracted, or are in a non-partial status.",
      });
    }

    const result = await extractFromSnapshot(target, force);
    return NextResponse.json({ result });
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
