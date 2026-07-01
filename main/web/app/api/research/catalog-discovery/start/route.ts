import { NextRequest, NextResponse } from "next/server";
import {
  loadInstitutionIndex,
  loadChecklistEntries,
  getNextInstitutions,
  discoverCatalogUrl,
  DISCOVERY_BATCH_SIZE,
} from "@/lib/research/catalog-discovery";
import type { CatalogDiscoveryRunResult } from "@/lib/research/types";

interface StartBody {
  batch_size?: number;
}

// POST /api/research/catalog-discovery/start
// Starts a conservative discovery batch.
// Batch is capped at DISCOVERY_BATCH_SIZE (3). No full-national run is possible.
export async function POST(req: NextRequest) {
  try {
    const body = (await req.json().catch(() => ({}))) as StartBody;
    // Honour caller's batch_size but never exceed the policy cap
    const requestedSize = typeof body.batch_size === "number" ? body.batch_size : DISCOVERY_BATCH_SIZE;
    const batchSize = Math.min(Math.max(1, requestedSize), DISCOVERY_BATCH_SIZE);

    const { institutions } = loadInstitutionIndex();
    const checklistEntries = loadChecklistEntries();
    const targets = getNextInstitutions(institutions, checklistEntries, batchSize);

    if (targets.length === 0) {
      return NextResponse.json({
        results: [],
        message: "No eligible institutions found — all have active checklist entries.",
        batch_size: 0,
      });
    }

    const results: CatalogDiscoveryRunResult[] = [];
    for (const inst of targets) {
      results.push(await discoverCatalogUrl(inst));
    }

    return NextResponse.json({
      results,
      batch_size: results.length,
      message: `Discovery batch complete. Processed ${results.length} institution${results.length !== 1 ? "s" : ""}.`,
    });
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
