import { NextRequest, NextResponse } from "next/server";
import { setApprovalDecision } from "@/lib/research/program-promotion";

interface SetDecisionBody {
  institution_slug: string;
  decision: "approved" | "rejected";
  decision_notes?: string;
}

// POST /api/research/program-promotion/set-decision
// Sets the approval decision on an existing promotion approval record.
//
// Safety gates:
// - Requires an existing approval record (create-approval must be called first).
// - Only "approved" or "rejected" are accepted — not "pending".
// - Does NOT export records. Export requires a separate explicit action.
// - Does NOT set approved_for_product: true on the approval record.
export async function POST(req: NextRequest) {
  try {
    const body = (await req.json().catch(() => ({}))) as SetDecisionBody;
    const { institution_slug, decision, decision_notes } = body;

    if (!institution_slug || typeof institution_slug !== "string") {
      return NextResponse.json({ error: "institution_slug is required" }, { status: 400 });
    }

    if (decision !== "approved" && decision !== "rejected") {
      return NextResponse.json(
        { error: 'decision must be "approved" or "rejected"' },
        { status: 400 }
      );
    }

    if (decision_notes !== undefined && typeof decision_notes !== "string") {
      return NextResponse.json({ error: "decision_notes must be a string" }, { status: 400 });
    }

    const result = setApprovalDecision(institution_slug, decision, decision_notes ?? "", "founder");

    if (result.error) {
      return NextResponse.json({ error: result.error }, { status: 400 });
    }

    return NextResponse.json({
      success: true,
      approval_record: result.approval_record,
      message:
        decision === "approved"
          ? `Approval granted for "${institution_slug}". You may now export the approved batch.`
          : `Approval rejected for "${institution_slug}". No export will be produced.`,
    });
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
