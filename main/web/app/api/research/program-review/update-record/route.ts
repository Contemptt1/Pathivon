import { NextRequest, NextResponse } from "next/server";
import { updateRecordReview } from "@/lib/research/program-review";
import type { ReviewStatus } from "@/lib/research/program-review";

interface UpdateRecordBody {
  institution_slug: string;
  record_id: string;
  review_status: ReviewStatus;
  reviewer_notes: string;
}

const VALID_STATUSES: ReviewStatus[] = [
  "unreviewed",
  "accepted-for-approval",
  "needs-correction",
  "rejected",
  "duplicate",
];

// POST /api/research/program-review/update-record
// Updates the review status and notes for a single program record.
// Writes to the review file only — never modifies raw extraction output.
// Never sets approved_for_product: true.
// Requires notes for rejected, duplicate, and needs-correction statuses.
export async function POST(req: NextRequest) {
  try {
    const body = (await req.json().catch(() => ({}))) as UpdateRecordBody;
    const { institution_slug, record_id, review_status, reviewer_notes = "" } = body;

    if (!institution_slug || typeof institution_slug !== "string") {
      return NextResponse.json({ error: "institution_slug is required" }, { status: 400 });
    }
    if (!record_id || typeof record_id !== "string") {
      return NextResponse.json({ error: "record_id is required" }, { status: 400 });
    }
    if (!review_status || !VALID_STATUSES.includes(review_status)) {
      return NextResponse.json(
        {
          error: `review_status must be one of: ${VALID_STATUSES.join(", ")}`,
        },
        { status: 400 }
      );
    }

    const result = updateRecordReview(institution_slug, record_id, review_status, reviewer_notes);

    if (!result.success) {
      return NextResponse.json({ error: result.error }, { status: 400 });
    }

    return NextResponse.json({
      success: true,
      institution_slug,
      record_id,
      review_status,
      review_summary: result.review?.review_summary,
      approved_for_product: false,
    });
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
