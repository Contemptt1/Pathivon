import { NextRequest, NextResponse } from "next/server";
import {
  loadInstitutionIndex,
  loadChecklistEntries,
  getNextInstitution,
  getNextInstitutions,
  discoverCatalogUrl,
  DISCOVERY_BATCH_SIZE,
} from "@/lib/research/catalog-discovery";
import type { CatalogDiscoveryRunResult } from "@/lib/research/types";

interface RunRequestBody {
  mode: "one" | "batch";
  unit_id?: string;
}

// POST /api/research/catalog-discovery/run
// General-purpose discovery runner. mode=one runs one institution; mode=batch runs up to DISCOVERY_BATCH_SIZE.
export async function POST(req: NextRequest) {
  try {
    const body = (await req.json()) as RunRequestBody;
    const { mode, unit_id } = body;

    if (mode !== "one" && mode !== "batch") {
      return NextResponse.json(
        { error: "mode must be 'one' or 'batch'" },
        { status: 400 }
      );
    }

    const { institutions } = loadInstitutionIndex();
    const checklistEntries = loadChecklistEntries();
    let targets: typeof institutions = [];

    if (mode === "one") {
      if (unit_id) {
        const inst = institutions.find((i) => i.unit_id === unit_id);
        if (!inst) {
          return NextResponse.json(
            { error: `Institution ${unit_id} not found in index` },
            { status: 404 }
          );
        }
        targets = [inst];
      } else {
        const next = getNextInstitution(institutions, checklistEntries);
        if (!next) {
          return NextResponse.json({
            results: [],
            message: "No eligible institutions found.",
          });
        }
        targets = [next];
      }
    } else {
      targets = getNextInstitutions(institutions, checklistEntries, DISCOVERY_BATCH_SIZE);
      if (targets.length === 0) {
        return NextResponse.json({
          results: [],
          message: "No eligible institutions found for batch.",
        });
      }
    }

    const results: CatalogDiscoveryRunResult[] = [];
    for (const inst of targets) {
      results.push(await discoverCatalogUrl(inst));
    }

    return NextResponse.json({ results });
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
