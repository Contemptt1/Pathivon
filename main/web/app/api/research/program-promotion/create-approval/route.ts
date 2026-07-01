import { NextRequest, NextResponse } from "next/server";
import { createApprovalRecord } from "@/lib/research/program-promotion";

interface CreateApprovalBody {
  institution_slug: string;
  override_reason?: string;
}

// POST /api/research/program-promotion/create-approval
// Creates a Stage 7 promotion approval record for one institution.
//
// Safety gates:
// - Blocked if no eligible candidates exist.
// - Blocked if institution has warnings and no override_reason is provided.
// - Blocked if an approval record already exists.
// - Does NOT approve the batch. Sets decision: "pending".
// - Does NOT set approved_for_product: true anywhere.
// - Does NOT export records.
export async function POST(req: NextRequest) {
  try {
    const body = (await req.json().catch(() => ({}))) as CreateApprovalBody;
    const { institution_slug, override_reason } = body;

    if (!institution_slug || typeof institution_slug !== "string") {
      return NextResponse.json(
        { error: "institution_slug is required" },
        { status: 400 }
      );
    }

    if (override_reason !== undefined && typeof override_reason !== "string") {
      return NextResponse.json(
        { error: "override_reason must be a string" },
        { status: 400 }
      );
    }

    const result = createApprovalRecord(institution_slug, override_reason);

    if (result.block_reason) {
      return NextResponse.json(
        { blocked: true, block_reason: result.block_reason, approval_record: result.approval_record },
        { status: 409 }
      );
    }

    if (!result.success || result.error) {
      return NextResponse.json({ error: result.error ?? "Failed to create approval record" }, { status: 500 });
    }

    return NextResponse.json({
      success: true,
      approval_record: result.approval_record,
      message: `Approval request created for "${institution_slug}". Decision is pending — use the approval controls to approve or reject.`,
    });
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
