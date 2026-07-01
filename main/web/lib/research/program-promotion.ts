// Stage 7: Program Promotion Approval
// Reads Stage 6 promotion candidate files and supports founder-gated approval and local export.
// Server-side only. Do NOT import in client components.
//
// Invariants:
// - Never self-approves or auto-approves any record.
// - Never writes approved_for_product: true to an approval record.
// - approved_for_product: true is only written to export files, and only after
//   an explicit approved decision exists in the approval record.
// - Never writes to the product database.
// - Never deletes or modifies promotion candidate files.
// - Institution warnings block create-approval unless an explicit override_reason is provided.
// - Export is blocked unless the approval record exists and decision === "approved".
// - All exports are local only: PathivonData/research/exports/programs/[slug]/

import fs from "fs";
import path from "path";
import crypto from "crypto";

// ── Paths ─────────────────────────────────────────────────────────────────────

const CWD = process.cwd();

const DATA_PATH =
  process.env.PATHIVON_DATA_PATH ??
  path.join(CWD, "../../../PathivonData");

const PROMOTION_BASE_DIR = path.join(DATA_PATH, "research/promotion/programs");
const APPROVALS_BASE_DIR = path.join(DATA_PATH, "research/approvals/programs");
const EXPORTS_BASE_DIR = path.join(DATA_PATH, "research/exports/programs");

// ── Promotion file types (Stage 6 output) ────────────────────────────────────

export interface PromotionMetadata {
  promotion_id: string;
  created_at: string;
  stage: 6;
  source_extraction_path: string;
  source_review_path: string;
  source_verification_path: string;
  source_snapshot_hash: string;
  promotion_policy_version: string;
  approval_required: true;
  approved_for_product: false;
}

export interface PromotionInstitutionMetadata {
  institution_name: string;
  unit_id: string;
  catalog_url: string | null;
  catalog_year: string | null;
  institution_warnings: string[];
}

export interface PromotionSummary {
  total_extracted: number;
  total_verified: number;
  total_reviewed: number;
  eligible_candidates: number;
  blocked_records: number;
  blocked_by_warning: number;
  blocked_by_review_status: number;
  blocked_by_verification_status: number;
  blocked_by_missing_source: number;
  blocked_by_duplicate: number;
  blocked_by_rejection: number;
  // Records blocked because credential type or degree level is unknown.
  // When > 0 and eligible_candidates === 0, the pipeline state is
  // "credential_evidence_needed" rather than "no_candidates".
  blocked_by_credential_evidence: number;
}

export interface CandidateRecord {
  program_record_id: string;
  program_name: string;
  program_type: string;
  degree_level: string;
  department: string | null;
  college: string | null;
  source_url: string | null;
  evidence_text: string | null;
  evidence_file: string | null;
  catalog_year: string | null;
  extraction_id: string | null;
  verification_status: string;
  review_status: string;
  promotion_status: string;
  promotion_blockers: unknown[];
}

export interface BlockedRecord {
  program_record_id: string;
  program_name: string;
  blockers: { code: string; reason: string }[];
  review_status: string;
  verification_status: string;
  source_url: string | null;
}

export interface PromotionFile {
  promotion_metadata: PromotionMetadata;
  institution_metadata: PromotionInstitutionMetadata;
  promotion_summary: PromotionSummary;
  approved_for_product: false;
  records: CandidateRecord[];
  blocked_records: BlockedRecord[];
}

// ── Approval record types (Stage 7) ──────────────────────────────────────────

export type ApprovalDecision = "pending" | "approved" | "rejected";

export interface PromotionApprovalRecord {
  type: "approval";
  approval_domain: "research-program-promotion";
  approval_id: string;
  stage: 7;
  institution_slug: string;
  institution_name: string;
  unit_id: string;
  candidate_count: number;
  blocked_count: number;
  source_promotion_file_path: string;
  source_extraction_path: string;
  source_review_path: string;
  source_verification_path: string;
  institution_warnings: string[];
  unresolved_warnings: string[];
  override_reason: string | null;
  decision: ApprovalDecision;
  decision_notes: string;
  decision_at: string | null;
  approved_by: string | null;
  created_at: string;
  approved_for_product: false;
  record_ids: string[];
}

// ── Export file types ─────────────────────────────────────────────────────────

export interface ExportMetadata {
  export_id: string;
  exported_at: string;
  stage: 7;
  institution_slug: string;
  source_promotion_file_path: string;
  approval_record_path: string;
  approval_id: string;
  approval_decision: "approved";
  approved_for_product: true;
}

export interface ExportFile {
  export_metadata: ExportMetadata;
  institution_metadata: PromotionInstitutionMetadata;
  export_summary: {
    total_exported: number;
  };
  approved_for_product: true;
  records: CandidateRecord[];
}

// ── Queue status types ────────────────────────────────────────────────────────

export interface InstitutionPromotionStatus {
  institution_slug: string;
  institution_name: string;
  unit_id: string;
  promotion_file_path: string;
  promotion_created_at: string;
  promotion_summary: PromotionSummary;
  institution_warnings: string[];
  has_approval_record: boolean;
  approval_decision: ApprovalDecision | null;
  approval_id: string | null;
  approval_created_at: string | null;
  approval_decision_at: string | null;
  has_export: boolean;
  export_path: string | null;
  exported_at: string | null;
  can_create_approval: boolean;
  can_export: boolean;
  block_reason: string | null;
}

export interface PromotionQueueStatus {
  total_institutions: number;
  total_candidates: number;
  pending_approval: number;
  approved: number;
  rejected: number;
  exported: number;
  institutions: InstitutionPromotionStatus[];
}

// ── File I/O helpers ──────────────────────────────────────────────────────────

export function readPromotionFile(institutionSlug: string): PromotionFile | null {
  const p = path.join(PROMOTION_BASE_DIR, institutionSlug, "latest.json");
  if (!fs.existsSync(p)) return null;
  try {
    return JSON.parse(fs.readFileSync(p, "utf-8")) as PromotionFile;
  } catch {
    return null;
  }
}

export function readApprovalRecord(institutionSlug: string): PromotionApprovalRecord | null {
  const p = path.join(APPROVALS_BASE_DIR, institutionSlug, "latest.json");
  if (!fs.existsSync(p)) return null;
  try {
    return JSON.parse(fs.readFileSync(p, "utf-8")) as PromotionApprovalRecord;
  } catch {
    return null;
  }
}

function writeApprovalRecord(institutionSlug: string, record: PromotionApprovalRecord): void {
  const dir = path.join(APPROVALS_BASE_DIR, institutionSlug);
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(path.join(dir, "latest.json"), JSON.stringify(record, null, 2), "utf-8");
}

function readExportFile(institutionSlug: string): ExportFile | null {
  const dir = path.join(EXPORTS_BASE_DIR, institutionSlug);
  if (!fs.existsSync(dir)) return null;
  const entries = fs.readdirSync(dir).filter((f) => f.endsWith(".json")).sort().reverse();
  if (entries.length === 0) return null;
  try {
    return JSON.parse(fs.readFileSync(path.join(dir, entries[0]), "utf-8")) as ExportFile;
  } catch {
    return null;
  }
}

// ── Status / queue ────────────────────────────────────────────────────────────

export function getPromotionQueueStatus(): PromotionQueueStatus {
  if (!fs.existsSync(PROMOTION_BASE_DIR)) {
    return {
      total_institutions: 0,
      total_candidates: 0,
      pending_approval: 0,
      approved: 0,
      rejected: 0,
      exported: 0,
      institutions: [],
    };
  }

  const slugs = fs
    .readdirSync(PROMOTION_BASE_DIR, { withFileTypes: true })
    .filter((d) => d.isDirectory())
    .map((d) => d.name);

  const institutions: InstitutionPromotionStatus[] = [];
  let totalCandidates = 0;
  let pendingApproval = 0;
  let approvedCount = 0;
  let rejectedCount = 0;
  let exportedCount = 0;

  for (const slug of slugs) {
    const pf = readPromotionFile(slug);
    if (!pf) continue;

    const ar = readApprovalRecord(slug);
    const ef = readExportFile(slug);

    const hasWarnings = pf.institution_metadata.institution_warnings.length > 0;
    const candidateCount = pf.promotion_summary.eligible_candidates;
    totalCandidates += candidateCount;

    const decision = ar?.decision ?? null;
    const hasExport = !!ef;
    const hasApproval = !!ar;

    let blockReason: string | null = null;
    let canCreateApproval = true;
    let canExport = false;

    if (candidateCount === 0) {
      blockReason = "No eligible promotion candidates — all records are blocked.";
      canCreateApproval = false;
    } else if (hasWarnings && !ar?.override_reason) {
      blockReason =
        "Institution has unresolved warnings. An override reason is required to create an approval request.";
    }

    if (decision === "approved" && !hasExport) {
      canExport = true;
    }

    if (decision === "pending" || (!decision && candidateCount > 0)) pendingApproval++;
    if (decision === "approved") approvedCount++;
    if (decision === "rejected") rejectedCount++;
    if (hasExport) exportedCount++;

    let exportPath: string | null = null;
    let exportedAt: string | null = null;
    if (ef) {
      const dir = path.join(EXPORTS_BASE_DIR, slug);
      const entries = fs.readdirSync(dir).filter((f) => f.endsWith(".json")).sort().reverse();
      if (entries.length > 0) exportPath = `research/exports/programs/${slug}/${entries[0]}`;
      exportedAt = ef.export_metadata.exported_at;
    }

    institutions.push({
      institution_slug: slug,
      institution_name: pf.institution_metadata.institution_name,
      unit_id: pf.institution_metadata.unit_id,
      promotion_file_path: `research/promotion/programs/${slug}/latest.json`,
      promotion_created_at: pf.promotion_metadata.created_at,
      promotion_summary: pf.promotion_summary,
      institution_warnings: pf.institution_metadata.institution_warnings,
      has_approval_record: hasApproval,
      approval_decision: decision,
      approval_id: ar?.approval_id ?? null,
      approval_created_at: ar?.created_at ?? null,
      approval_decision_at: ar?.decision_at ?? null,
      has_export: hasExport,
      export_path: exportPath,
      exported_at: exportedAt,
      can_create_approval: canCreateApproval,
      can_export: canExport,
      block_reason: blockReason,
    });
  }

  return {
    total_institutions: institutions.length,
    total_candidates: totalCandidates,
    pending_approval: pendingApproval,
    approved: approvedCount,
    rejected: rejectedCount,
    exported: exportedCount,
    institutions,
  };
}

// ── Create approval record ────────────────────────────────────────────────────

export interface CreateApprovalResult {
  success: boolean;
  approval_record: PromotionApprovalRecord | null;
  error: string | null;
  block_reason: string | null;
}

export function createApprovalRecord(
  institutionSlug: string,
  overrideReason?: string
): CreateApprovalResult {
  const pf = readPromotionFile(institutionSlug);
  if (!pf) {
    return {
      success: false,
      approval_record: null,
      error: null,
      block_reason: `No promotion candidate file found for "${institutionSlug}". Run Stage 6 first.`,
    };
  }

  const candidateCount = pf.promotion_summary.eligible_candidates;
  if (candidateCount === 0) {
    return {
      success: false,
      approval_record: null,
      error: null,
      block_reason: "No eligible promotion candidates. All records are blocked — resolve blocking issues before requesting approval.",
    };
  }

  const warnings = pf.institution_metadata.institution_warnings;
  if (warnings.length > 0 && !overrideReason?.trim()) {
    return {
      success: false,
      approval_record: null,
      error: null,
      block_reason:
        "Institution has unresolved warnings. An explicit override reason is required to proceed. " +
        "Warnings: " + warnings.join("; "),
    };
  }

  const existing = readApprovalRecord(institutionSlug);
  if (existing) {
    return {
      success: false,
      approval_record: existing,
      error: null,
      block_reason: `An approval record already exists (decision: ${existing.decision}). Use the decision controls to approve or reject it.`,
    };
  }

  const now = new Date().toISOString();
  const record: PromotionApprovalRecord = {
    type: "approval",
    approval_domain: "research-program-promotion",
    approval_id: crypto.randomUUID(),
    stage: 7,
    institution_slug: institutionSlug,
    institution_name: pf.institution_metadata.institution_name,
    unit_id: pf.institution_metadata.unit_id,
    candidate_count: candidateCount,
    blocked_count: pf.promotion_summary.blocked_records,
    source_promotion_file_path: `research/promotion/programs/${institutionSlug}/latest.json`,
    source_extraction_path: pf.promotion_metadata.source_extraction_path,
    source_review_path: pf.promotion_metadata.source_review_path,
    source_verification_path: pf.promotion_metadata.source_verification_path,
    institution_warnings: warnings,
    unresolved_warnings: warnings,
    override_reason: overrideReason?.trim() || null,
    decision: "pending",
    decision_notes: "",
    decision_at: null,
    approved_by: null,
    created_at: now,
    approved_for_product: false,
    record_ids: pf.records.map((r) => r.program_record_id),
  };

  writeApprovalRecord(institutionSlug, record);

  return {
    success: true,
    approval_record: record,
    error: null,
    block_reason: null,
  };
}

// ── Set approval decision ─────────────────────────────────────────────────────

export interface SetDecisionResult {
  success: boolean;
  approval_record: PromotionApprovalRecord | null;
  error: string | null;
}

export function setApprovalDecision(
  institutionSlug: string,
  decision: "approved" | "rejected",
  notes: string,
  decidedBy: string = "founder"
): SetDecisionResult {
  const existing = readApprovalRecord(institutionSlug);
  if (!existing) {
    return {
      success: false,
      approval_record: null,
      error: "No approval record exists. Create an approval request first.",
    };
  }

  if (existing.decision === decision) {
    return {
      success: false,
      approval_record: existing,
      error: `Decision is already "${decision}".`,
    };
  }

  const now = new Date().toISOString();
  const updated: PromotionApprovalRecord = {
    ...existing,
    decision,
    decision_notes: notes,
    decision_at: now,
    approved_by: decidedBy,
    approved_for_product: false,
  };

  writeApprovalRecord(institutionSlug, updated);

  return {
    success: true,
    approval_record: updated,
    error: null,
  };
}

// ── Export approved batch ─────────────────────────────────────────────────────

export interface ExportResult {
  success: boolean;
  export_path: string | null;
  exported_count: number;
  error: string | null;
  block_reason: string | null;
}

export function exportApprovedBatch(institutionSlug: string): ExportResult {
  const ar = readApprovalRecord(institutionSlug);
  if (!ar) {
    return {
      success: false,
      export_path: null,
      exported_count: 0,
      error: null,
      block_reason: "No approval record exists. Create and approve an approval request first.",
    };
  }

  if (ar.decision !== "approved") {
    return {
      success: false,
      export_path: null,
      exported_count: 0,
      error: null,
      block_reason: `Export blocked: approval decision is "${ar.decision}". Only approved batches can be exported.`,
    };
  }

  const pf = readPromotionFile(institutionSlug);
  if (!pf) {
    return {
      success: false,
      export_path: null,
      exported_count: 0,
      error: `Cannot read promotion file for "${institutionSlug}".`,
      block_reason: null,
    };
  }

  const approvedIds = new Set(ar.record_ids);
  const exportRecords = pf.records.filter((r) => approvedIds.has(r.program_record_id));

  if (exportRecords.length === 0) {
    return {
      success: false,
      export_path: null,
      exported_count: 0,
      error: null,
      block_reason: "No matching candidate records found for the approved record IDs.",
    };
  }

  const now = new Date().toISOString();
  const exportId = crypto.randomUUID();
  const approvalRecordPath = `research/approvals/programs/${institutionSlug}/latest.json`;

  const exportFile: ExportFile = {
    export_metadata: {
      export_id: exportId,
      exported_at: now,
      stage: 7,
      institution_slug: institutionSlug,
      source_promotion_file_path: ar.source_promotion_file_path,
      approval_record_path: approvalRecordPath,
      approval_id: ar.approval_id,
      approval_decision: "approved",
      approved_for_product: true,
    },
    institution_metadata: pf.institution_metadata,
    export_summary: {
      total_exported: exportRecords.length,
    },
    approved_for_product: true,
    records: exportRecords,
  };

  const timestamp = now.replace(/[:.]/g, "-").slice(0, 19);
  const fileName = `${timestamp}-export.json`;
  const dir = path.join(EXPORTS_BASE_DIR, institutionSlug);
  fs.mkdirSync(dir, { recursive: true });
  const filePath = path.join(dir, fileName);
  fs.writeFileSync(filePath, JSON.stringify(exportFile, null, 2), "utf-8");

  const relativePath = `research/exports/programs/${institutionSlug}/${fileName}`;

  return {
    success: true,
    export_path: relativePath,
    exported_count: exportRecords.length,
    error: null,
    block_reason: null,
  };
}
