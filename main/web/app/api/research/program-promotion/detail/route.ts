import { NextRequest, NextResponse } from "next/server";
import { readPromotionFile, readApprovalRecord } from "@/lib/research/program-promotion";

// GET /api/research/program-promotion/detail?slug=...
// Returns the full promotion file contents (candidate records, blocked records)
// and the approval record for one institution.
// Read-only. No records created or modified.
export async function GET(req: NextRequest) {
  try {
    const { searchParams } = new URL(req.url);
    const slug = searchParams.get("slug");

    if (!slug) {
      return NextResponse.json({ error: "slug query parameter is required" }, { status: 400 });
    }

    const pf = readPromotionFile(slug);
    if (!pf) {
      return NextResponse.json(
        { error: `No promotion file found for "${slug}". Run Stage 6 first.` },
        { status: 404 }
      );
    }

    const ar = readApprovalRecord(slug);

    return NextResponse.json({
      institution_metadata: pf.institution_metadata,
      promotion_metadata: pf.promotion_metadata,
      promotion_summary: pf.promotion_summary,
      candidates: pf.records,
      blocked_records: pf.blocked_records,
      approval_record: ar ?? null,
    });
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
