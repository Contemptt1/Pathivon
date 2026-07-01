import { NextRequest, NextResponse } from "next/server";
import { exportApprovedBatch } from "@/lib/research/program-promotion";

interface ExportBody {
  institution_slug: string;
}

// POST /api/research/program-promotion/export
// Exports the approved promotion batch to a local export file.
//
// Safety gates:
// - Blocked if no approval record exists.
// - Blocked if approval decision is not "approved".
// - Writes only to PathivonData/research/exports/programs/[slug]/ — local filesystem only.
// - Does NOT write to the product database.
// - Does NOT publish data externally.
// - approved_for_product: true is only written inside the export file — never elsewhere.
// - Only candidate records are exported — blocked records are never included.
export async function POST(req: NextRequest) {
  try {
    const body = (await req.json().catch(() => ({}))) as ExportBody;
    const { institution_slug } = body;

    if (!institution_slug || typeof institution_slug !== "string") {
      return NextResponse.json({ error: "institution_slug is required" }, { status: 400 });
    }

    const result = exportApprovedBatch(institution_slug);

    if (result.block_reason) {
      return NextResponse.json(
        { blocked: true, block_reason: result.block_reason },
        { status: 409 }
      );
    }

    if (!result.success || result.error) {
      return NextResponse.json({ error: result.error ?? "Export failed" }, { status: 500 });
    }

    return NextResponse.json({
      success: true,
      export_path: result.export_path,
      exported_count: result.exported_count,
      message: `Exported ${result.exported_count} approved program record${result.exported_count !== 1 ? "s" : ""} for "${institution_slug}" to ${result.export_path}. No product database writes occurred.`,
    });
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
