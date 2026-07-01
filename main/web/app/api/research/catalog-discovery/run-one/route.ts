import { NextRequest, NextResponse } from "next/server";
import {
  loadInstitutionIndex,
  loadChecklistEntries,
  getNextInstitution,
  discoverCatalogUrl,
} from "@/lib/research/catalog-discovery";

interface RunOneBody {
  unit_id?: string;
}

// POST /api/research/catalog-discovery/run-one
// Discovers the catalog URL for exactly one institution.
// If unit_id is provided, runs for that specific institution.
// Otherwise, picks the next eligible institution from the national index.
export async function POST(req: NextRequest) {
  try {
    const body = (await req.json().catch(() => ({}))) as RunOneBody;
    const { unit_id } = body;

    const { institutions } = loadInstitutionIndex();
    const checklistEntries = loadChecklistEntries();

    let target = null;
    if (unit_id) {
      target = institutions.find((i) => i.unit_id === unit_id) ?? null;
      if (!target) {
        return NextResponse.json(
          { error: `Institution ${unit_id} not found in national index` },
          { status: 404 }
        );
      }
    } else {
      target = getNextInstitution(institutions, checklistEntries);
    }

    if (!target) {
      return NextResponse.json({
        result: null,
        message: "No eligible institutions found — all have active checklist entries.",
      });
    }

    const result = await discoverCatalogUrl(target);
    return NextResponse.json({ result });
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
