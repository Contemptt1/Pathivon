import { NextRequest, NextResponse } from "next/server";
import { ingestApprovedExport } from "@/lib/research/product-ingestion";
import { assertInternalRequest } from "@/lib/security";

interface IngestBody {
  institution_slug: string;
}

// POST /api/research/product-ingestion/ingest
// Creates a product-ready local dataset file from an approved Stage 7 export.
//
// Safety gates:
// - Rejects cross-origin requests (localhost only).
// - Blocked if no export file exists.
// - Blocked unless approved_for_product === true.
// - Blocked unless approval_decision === "approved".
// - Blocked if approval_record_path or source_promotion_file_path are missing.
// - Blocked if any record is missing program_name, program_type, degree_level, source_url, or catalog_year.
// - Blocked if export file contains blocked_records.
// - Blocked if a product dataset already exists for this slug.
// - Writes timestamped file + latest.json to PathivonData/product/programs/[slug]/ only.
// - Does NOT write to production Supabase or any external service.
// - Output carries not_yet_in_product_app: true.
export async function POST(req: NextRequest) {
  if (!assertInternalRequest(req)) {
    return NextResponse.json({ error: "Forbidden" }, { status: 403 });
  }

  try {
    const body = (await req.json().catch(() => ({}))) as IngestBody;
    const { institution_slug } = body;

    if (!institution_slug || typeof institution_slug !== "string") {
      return NextResponse.json(
        { error: "institution_slug is required" },
        { status: 400 }
      );
    }

    const result = ingestApprovedExport(institution_slug);

    if (result.block_reason) {
      return NextResponse.json(
        {
          blocked: true,
          block_reason: result.block_reason,
          block_reasons: result.block_reasons,
          dataset_path: result.dataset_path,
        },
        { status: 409 }
      );
    }

    if (!result.success || result.error) {
      return NextResponse.json(
        { error: result.error ?? "Ingestion failed" },
        { status: 500 }
      );
    }

    return NextResponse.json({
      success: true,
      dataset_path: result.dataset_path,
      latest_path: result.latest_path,
      ingested_count: result.ingested_count,
      message:
        `Ingested ${result.ingested_count} approved record(s) for "${institution_slug}" ` +
        `into product-ready local dataset. Timestamped file: ${result.dataset_path}. ` +
        `Canonical path: ${result.latest_path}. ` +
        `No production database writes occurred. Data is labeled not_yet_in_product_app: true.`,
    });
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
