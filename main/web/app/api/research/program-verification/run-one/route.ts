import { NextRequest, NextResponse } from "next/server";
import { verifyInstitution, getVerificationQueueStatus } from "@/lib/research/program-verification";

interface RunOneBody {
  institution_slug: string;
}

// POST /api/research/program-verification/run-one
// Runs Stage 5b deterministic verification for one institution.
// Writes verification output and updates the review file.
// Does NOT approve data. Does NOT set approved_for_product.
// Institution-level warnings block automatic accepted-for-approval.
export async function POST(req: NextRequest) {
  try {
    const body = (await req.json().catch(() => ({}))) as RunOneBody;
    const { institution_slug } = body;

    if (!institution_slug || typeof institution_slug !== "string") {
      return NextResponse.json(
        { error: "institution_slug is required" },
        { status: 400 }
      );
    }

    const result = verifyInstitution(institution_slug);

    if (result.status === "failed") {
      return NextResponse.json({ error: result.error ?? "Verification failed" }, { status: 500 });
    }

    const queueStatus = getVerificationQueueStatus();

    return NextResponse.json({
      result,
      queue_status: queueStatus,
      message:
        result.status === "skipped"
          ? `Skipped ${institution_slug}: ${result.skip_reason}`
          : `Verified ${result.institution_name}: ${result.verification_summary?.total ?? 0} records. ` +
            `${result.verification_summary?.accepted_for_approval ?? 0} accepted-for-approval, ` +
            `${result.verification_summary?.agent_verified ?? 0} agent-verified${result.institution_warnings.length > 0 ? " (institution warnings exist)" : ""}, ` +
            `${result.verification_summary?.needs_human_review ?? 0} needs-human-review. ` +
            `Review file ${result.review_updated ? "updated" : "not updated (no review file exists yet)"}.`,
    });
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
