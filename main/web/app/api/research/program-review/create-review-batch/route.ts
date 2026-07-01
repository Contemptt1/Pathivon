import { NextRequest, NextResponse } from "next/server";
import { createOrLoadReviewBatch } from "@/lib/research/program-review";

interface CreateReviewBatchBody {
  institution_slug: string;
}

// POST /api/research/program-review/create-review-batch
// Creates a new review file for an institution from its Stage 4 extraction output.
// If a review file already exists for this institution, returns it without overwriting.
// Returns the full review file including all record_reviews.
// Does NOT modify the raw extraction output.
// Does NOT approve or promote any data.
export async function POST(req: NextRequest) {
  try {
    const body = (await req.json().catch(() => ({}))) as CreateReviewBatchBody;
    const { institution_slug } = body;

    if (!institution_slug || typeof institution_slug !== "string") {
      return NextResponse.json(
        { error: "institution_slug is required" },
        { status: 400 }
      );
    }

    const { review, created } = createOrLoadReviewBatch(institution_slug);

    return NextResponse.json({
      created,
      institution_slug,
      message: created
        ? `Review batch created for ${review.institution_metadata.institution_name} — ${review.review_summary.total} records ready for review.`
        : `Review batch loaded for ${review.institution_metadata.institution_name} — ${review.review_summary.unreviewed} records still unreviewed.`,
      review,
    });
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
