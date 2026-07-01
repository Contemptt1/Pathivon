// Stage 5b: Program Verification
// Applies deterministic checks to extracted draft program records.
// When AUTOMATION_MODE is true (lib/research/config.ts), the policy is relaxed:
//   - Unknown credential type (program_type "other") does NOT block a record.
//   - Unknown degree level does NOT block a record.
//   - Institution warnings do NOT demote a record from accepted-for-approval to agent-verified.
// When AUTOMATION_MODE is false, the conservative policy applies and those cases block.
// Server-side only. Do NOT import in client components.
//
// Invariants (always):
// - Never sets approved_for_product: true.
// - Never modifies or deletes raw extraction output.
// - Never writes to product database.
// - Duplicate records are always blocked regardless of mode.
// - Records without a source URL are always blocked regardless of mode.

import fs from "fs";
import path from "path";
import crypto from "crypto";
import type { ExtractionOutput, ExtractedProgram } from "./extraction-runner";
import { readReviewFile } from "./program-review";
import { AUTOMATION_MODE } from "./config";

// ── Paths ─────────────────────────────────────────────────────────────────────

const CWD = process.cwd();

const DATA_PATH =
  process.env.PATHIVON_DATA_PATH ??
  path.join(CWD, "../../../PathivonData");

const PROGRAMS_BASE_DIR = path.join(DATA_PATH, "research/processed/programs");
const VERIFICATION_BASE_DIR = path.join(DATA_PATH, "research/verification/programs");
const REVIEWS_BASE_DIR = path.join(DATA_PATH, "research/reviews/programs");

export const VERIFIER_VERSION = "1.1.0";

// ── Types ─────────────────────────────────────────────────────────────────────

export type VerificationStatus =
  | "accepted-for-approval"
  | "agent-verified"
  | "needs-human-review"
  | "needs-correction"
  | "needs-better-source"
  | "duplicate"
  | "rejected";

export type VerificationConfidence = "high" | "medium" | "low";

// ReviewStatus must match program-review.ts ReviewStatus union
type ReviewStatus =
  | "unreviewed"
  | "accepted-for-approval"
  | "needs-correction"
  | "rejected"
  | "duplicate";

export interface VerificationChecks {
  official_source_url_present: boolean;
  evidence_text_present: boolean;
  name_matches_evidence: boolean;
  credential_type_present: boolean;
  degree_level_present: boolean;
  duplicate_candidate: boolean;
  missing_required_fields: string[];
  source_domain_matches_catalog: boolean;
}

export interface VerifiedRecord {
  program_record_id: string;
  program_name: string;
  program_type: string;
  degree_level: string;
  source_url: string | null;
  catalog_year: string | null;
  verification_status: VerificationStatus;
  verification_confidence: VerificationConfidence;
  verification_method: "deterministic";
  checks: VerificationChecks;
  agent_notes: string;
  human_review_reason: string;
  verified_at: string;
}

export interface VerificationSummary {
  total: number;
  accepted_for_approval: number;
  agent_verified: number;
  needs_human_review: number;
  needs_correction: number;
  rejected: number;
  duplicate: number;
  needs_better_source: number;
}

export interface VerificationFile {
  verification_metadata: {
    verification_id: string;
    verified_at: string;
    verifier_version: string;
    verification_method: "deterministic";
    source_extraction_id: string;
    source_extraction_path: string;
    source_snapshot_hash: string;
    institution_warnings: string[];
    stage: "5b";
  };
  institution_metadata: {
    institution_name: string;
    unit_id: string;
    catalog_url: string | null;
    catalog_year: string | null;
  };
  verification_summary: VerificationSummary;
  approved_for_product: false;
  verified_records: VerifiedRecord[];
}

export interface InstitutionVerificationSummary {
  institution_slug: string;
  institution_name: string;
  unit_id: string;
  has_extraction: boolean;
  has_verification: boolean;
  institution_warnings: string[];
  verification_summary: VerificationSummary | null;
  verified_at: string | null;
  source_extraction_id: string | null;
}

export interface VerificationQueueStatus {
  total_institutions_with_extraction: number;
  total_institutions_with_verification: number;
  total_with_warnings: number;
  institutions: InstitutionVerificationSummary[];
}

export interface VerificationRunResult {
  institution_slug: string;
  institution_name: string;
  unit_id: string;
  status: "success" | "skipped" | "failed";
  skip_reason: string | null;
  institution_warnings: string[];
  verification_summary: VerificationSummary | null;
  review_updated: boolean;
  error: string | null;
}

// ── Helpers ───────────────────────────────────────────────────────────────────

function computeSummary(records: VerifiedRecord[]): VerificationSummary {
  const s: VerificationSummary = {
    total: records.length,
    accepted_for_approval: 0,
    agent_verified: 0,
    needs_human_review: 0,
    needs_correction: 0,
    rejected: 0,
    duplicate: 0,
    needs_better_source: 0,
  };
  for (const r of records) {
    switch (r.verification_status) {
      case "accepted-for-approval": s.accepted_for_approval++; break;
      case "agent-verified":        s.agent_verified++;        break;
      case "needs-human-review":    s.needs_human_review++;    break;
      case "needs-correction":      s.needs_correction++;      break;
      case "rejected":              s.rejected++;              break;
      case "duplicate":             s.duplicate++;             break;
      case "needs-better-source":   s.needs_better_source++;   break;
    }
  }
  return s;
}

// Conservative review queue mapping:
// - accepted-for-approval   → accepted-for-approval
// - agent-verified          → unreviewed  (institution warnings present; not auto-accepted)
// - needs-human-review      → unreviewed
// - needs-correction        → needs-correction
// - needs-better-source     → needs-correction
// - duplicate               → duplicate
// - rejected                → rejected
function mapToReviewStatus(vs: VerificationStatus): ReviewStatus {
  switch (vs) {
    case "accepted-for-approval": return "accepted-for-approval";
    case "agent-verified":        return "unreviewed";
    case "needs-human-review":    return "unreviewed";
    case "needs-correction":      return "needs-correction";
    case "needs-better-source":   return "needs-correction";
    case "duplicate":             return "duplicate";
    case "rejected":              return "rejected";
    default:                      return "unreviewed";
  }
}

function readVerificationFile(institutionSlug: string): VerificationFile | null {
  const p = path.join(VERIFICATION_BASE_DIR, institutionSlug, "latest.json");
  if (!fs.existsSync(p)) return null;
  try {
    return JSON.parse(fs.readFileSync(p, "utf-8")) as VerificationFile;
  } catch {
    return null;
  }
}

function writeVerificationFile(institutionSlug: string, vf: VerificationFile): void {
  const dir = path.join(VERIFICATION_BASE_DIR, institutionSlug);
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(path.join(dir, "latest.json"), JSON.stringify(vf, null, 2), "utf-8");
}

// ── Per-record deterministic verification ─────────────────────────────────────

function verifyRecord(
  record: ExtractedProgram,
  catalogUrl: string | null,
  catalogYear: string | null,
  hasInstitutionWarnings: boolean,
  institutionWarnings: string[],
  seenKeys: Set<string>,
  now: string
): VerifiedRecord {
  // Duplicate detection (by name+type+level)
  const dedupKey = `${record.program_name.toLowerCase()}|${record.program_type}|${record.degree_level}`;
  const isDuplicate = seenKeys.has(dedupKey);
  if (!isDuplicate) seenKeys.add(dedupKey);

  const sourceUrl = record.evidence?.source_url ?? null;
  const evidenceText = record.evidence?.evidence_text ?? "";

  const officialSourceUrlPresent = !!(sourceUrl?.trim());
  const evidenceTextPresent = !!(evidenceText?.trim());

  // name matches evidence: at least one word >3 chars from the name appears in URL or evidence text
  const nameWords = record.program_name.toLowerCase().split(/\s+/).filter((w) => w.length > 3);
  const urlLower = (sourceUrl ?? "").toLowerCase();
  const evidenceLower = evidenceText.toLowerCase();
  const nameMatchesEvidence =
    nameWords.length === 0 ||
    nameWords.some((w) => urlLower.includes(w) || evidenceLower.includes(w));

  const credentialTypePresent = !!(record.program_type && record.program_type !== "other");
  const degreeLevelPresent = !!(record.degree_level && record.degree_level !== "unknown");
  const missingRequiredFields = record.missing_fields ?? [];

  let sourceDomainMatchesCatalog = false;
  if (sourceUrl && catalogUrl) {
    try {
      const sh = new URL(sourceUrl).hostname.toLowerCase();
      const ch = new URL(catalogUrl).hostname.toLowerCase();
      sourceDomainMatchesCatalog =
        sh === ch || sh.endsWith("." + ch) || ch.endsWith("." + sh);
    } catch {
      /* leave false */
    }
  }

  const checks: VerificationChecks = {
    official_source_url_present: officialSourceUrlPresent,
    evidence_text_present: evidenceTextPresent,
    name_matches_evidence: nameMatchesEvidence,
    credential_type_present: credentialTypePresent,
    degree_level_present: degreeLevelPresent,
    duplicate_candidate: isDuplicate,
    missing_required_fields: missingRequiredFields,
    source_domain_matches_catalog: sourceDomainMatchesCatalog,
  };

  // ── Policy application ────────────────────────────────────────────────────

  if (isDuplicate) {
    return {
      program_record_id: record.id,
      program_name: record.program_name,
      program_type: record.program_type,
      degree_level: record.degree_level,
      source_url: sourceUrl,
      catalog_year: catalogYear,
      verification_status: "duplicate",
      verification_confidence: "low",
      verification_method: "deterministic",
      checks,
      agent_notes: "Duplicate record: same name/type/level already seen in this extraction.",
      human_review_reason: "Duplicate candidate requires human review.",
      verified_at: now,
    };
  }

  if (!officialSourceUrlPresent) {
    return {
      program_record_id: record.id,
      program_name: record.program_name,
      program_type: record.program_type,
      degree_level: record.degree_level,
      source_url: sourceUrl,
      catalog_year: catalogYear,
      verification_status: "needs-better-source",
      verification_confidence: "low",
      verification_method: "deterministic",
      checks,
      agent_notes: "No official source URL present. Cannot verify without a source.",
      human_review_reason: "Missing official source URL.",
      verified_at: now,
    };
  }

  // In strict mode: extraction_status "needs-review" OR low confidence blocks.
  // In automation mode: only low confidence (genuinely poor extraction) blocks.
  // "needs-review" in automation mode is typically set by the extractor because
  // credential type/degree level is unknown — that's acceptable in auto mode.
  const extractionBlocks = AUTOMATION_MODE
    ? record.extraction_confidence === "low"
    : record.extraction_status === "needs-review" || record.extraction_confidence === "low";

  if (extractionBlocks) {
    return {
      program_record_id: record.id,
      program_name: record.program_name,
      program_type: record.program_type,
      degree_level: record.degree_level,
      source_url: sourceUrl,
      catalog_year: catalogYear,
      verification_status: "needs-human-review",
      verification_confidence: "medium",
      verification_method: "deterministic",
      checks,
      agent_notes: `Extraction flagged for human review: ${record.notes || "low confidence extraction."}`,
      human_review_reason: record.notes || "Extraction flagged for review.",
      verified_at: now,
    };
  }

  // In automation mode, credential-gap fields (program_type_confirmation, degree_level)
  // are not required — we accept programs with unknown credential details.
  // Only structural gaps (program_name missing) are kept as a hard blocker.
  const CREDENTIAL_GAP_FIELDS = new Set([
    "program_type_confirmation",
    "degree_level",
    "credential_type",
  ]);
  const effectiveMissingFields = AUTOMATION_MODE
    ? missingRequiredFields.filter((f) => !CREDENTIAL_GAP_FIELDS.has(f))
    : missingRequiredFields;

  if (effectiveMissingFields.length > 0) {
    return {
      program_record_id: record.id,
      program_name: record.program_name,
      program_type: record.program_type,
      degree_level: record.degree_level,
      source_url: sourceUrl,
      catalog_year: catalogYear,
      verification_status: "needs-correction",
      verification_confidence: "medium",
      verification_method: "deterministic",
      checks,
      agent_notes: `Missing required fields: ${effectiveMissingFields.join(", ")}.`,
      human_review_reason: `Missing: ${effectiveMissingFields.join(", ")}`,
      verified_at: now,
    };
  }

  // In strict mode: unknown degree level or missing evidence text blocks the record.
  // In automation mode: degree level and evidence text are informational; real programs
  // are surfaced even when credential details can't be determined from page text.
  if (!AUTOMATION_MODE && (!degreeLevelPresent || !evidenceTextPresent)) {
    const reasons: string[] = [];
    if (!degreeLevelPresent) reasons.push("degree_level unknown");
    if (!evidenceTextPresent) reasons.push("no evidence text");
    return {
      program_record_id: record.id,
      program_name: record.program_name,
      program_type: record.program_type,
      degree_level: record.degree_level,
      source_url: sourceUrl,
      catalog_year: catalogYear,
      verification_status: "needs-human-review",
      verification_confidence: "medium",
      verification_method: "deterministic",
      checks,
      agent_notes: `Failed critical checks: ${reasons.join("; ")}.`,
      human_review_reason: reasons.join("; "),
      verified_at: now,
    };
  }

  // Name-match and domain-match always block (genuinely wrong data).
  // Credential type ("other") only blocks in strict mode.
  const blockingReasons: string[] = [];
  if (!nameMatchesEvidence) blockingReasons.push("name not found in evidence");
  if (!sourceDomainMatchesCatalog) blockingReasons.push("source domain does not match catalog");
  if (!AUTOMATION_MODE && !credentialTypePresent) blockingReasons.push("program_type is 'other'");

  if (blockingReasons.length > 0) {
    return {
      program_record_id: record.id,
      program_name: record.program_name,
      program_type: record.program_type,
      degree_level: record.degree_level,
      source_url: sourceUrl,
      catalog_year: catalogYear,
      verification_status: "needs-human-review",
      verification_confidence: "medium",
      verification_method: "deterministic",
      checks,
      agent_notes: `Uncertain checks: ${blockingReasons.join("; ")}.`,
      human_review_reason: blockingReasons.join("; "),
      verified_at: now,
    };
  }

  // Institution-warning demotion: only applies in strict mode.
  // In automation mode, warnings are surfaced in institution_warnings but do not
  // demote a clean record to agent-verified.
  if (!AUTOMATION_MODE && hasInstitutionWarnings) {
    const warningText = institutionWarnings.join(" | ");
    return {
      program_record_id: record.id,
      program_name: record.program_name,
      program_type: record.program_type,
      degree_level: record.degree_level,
      source_url: sourceUrl,
      catalog_year: catalogYear,
      verification_status: "agent-verified",
      verification_confidence: "medium",
      verification_method: "deterministic",
      checks,
      agent_notes: `All deterministic checks passed. Blocked from accepted-for-approval: institution has unresolved warnings. ${warningText}`,
      human_review_reason: `Institution warning blocks auto-approval: ${warningText}`,
      verified_at: now,
    };
  }

  // Record passes all active gates → accepted-for-approval
  return {
    program_record_id: record.id,
    program_name: record.program_name,
    program_type: record.program_type,
    degree_level: record.degree_level,
    source_url: sourceUrl,
    catalog_year: catalogYear,
    verification_status: "accepted-for-approval",
    verification_confidence: "high",
    verification_method: "deterministic",
    checks,
    agent_notes: AUTOMATION_MODE
      ? "All deterministic checks passed. Automatically accepted (automation mode)."
      : "All deterministic checks passed. Ready for founder approval review.",
    human_review_reason: "",
    verified_at: now,
  };
}

// ── Update review file from verification results ───────────────────────────────

function updateReviewFileFromVerification(
  institutionSlug: string,
  verifiedRecords: VerifiedRecord[],
  now: string
): boolean {
  const review = readReviewFile(institutionSlug);
  if (!review) return false;

  const verifiedById = new Map<string, VerifiedRecord>();
  for (const v of verifiedRecords) verifiedById.set(v.program_record_id, v);

  let changed = false;

  for (let i = 0; i < review.record_reviews.length; i++) {
    const rr = review.record_reviews[i];
    const verified = verifiedById.get(rr.program_record_id);
    if (!verified) continue;

    const newReviewStatus = mapToReviewStatus(verified.verification_status);
    const newNotes = `[Stage5b] ${verified.verification_status} | ${verified.agent_notes}`;

    // Only overwrite auto-generated Stage5b notes — never clobber human edits
    const isAutoNote =
      rr.reviewer_notes === "" || rr.reviewer_notes.startsWith("[Stage5b]");

    if (isAutoNote && (rr.review_status !== newReviewStatus || rr.reviewer_notes !== newNotes)) {
      review.record_reviews[i] = {
        ...rr,
        confidence: verified.verification_confidence,
        review_status: newReviewStatus,
        reviewer_notes: newNotes,
        updated_at: now,
      };
      changed = true;
    }
  }

  if (!changed) return false;

  // Recompute summary
  let unreviewed = 0, accepted = 0, needs_correction = 0, rejected = 0, duplicate = 0, needs_extraction_review = 0;
  for (const rr of review.record_reviews) {
    switch (rr.review_status) {
      case "unreviewed":            unreviewed++;       break;
      case "accepted-for-approval": accepted++;         break;
      case "needs-correction":      needs_correction++; break;
      case "rejected":              rejected++;         break;
      case "duplicate":             duplicate++;        break;
    }
    if (rr.extraction_status === "needs-review" || rr.confidence === "medium" || rr.confidence === "low") {
      needs_extraction_review++;
    }
  }
  review.review_summary = {
    total: review.record_reviews.length,
    unreviewed,
    accepted_for_approval: accepted,
    needs_correction,
    rejected,
    duplicate,
    needs_extraction_review,
  };
  review.review_metadata.updated_at = now;

  const reviewDir = path.join(REVIEWS_BASE_DIR, institutionSlug);
  fs.mkdirSync(reviewDir, { recursive: true });
  fs.writeFileSync(
    path.join(reviewDir, "latest.json"),
    JSON.stringify(review, null, 2),
    "utf-8"
  );

  return true;
}

// ── Core: verify one institution ──────────────────────────────────────────────

export function verifyInstitution(institutionSlug: string): VerificationRunResult {
  const extractionPath = path.join(PROGRAMS_BASE_DIR, institutionSlug, "latest.json");
  if (!fs.existsSync(extractionPath)) {
    return {
      institution_slug: institutionSlug,
      institution_name: institutionSlug,
      unit_id: "",
      status: "skipped",
      skip_reason: "No extraction output found. Run Stage 4 first.",
      institution_warnings: [],
      verification_summary: null,
      review_updated: false,
      error: null,
    };
  }

  let extraction: ExtractionOutput;
  try {
    extraction = JSON.parse(fs.readFileSync(extractionPath, "utf-8")) as ExtractionOutput;
  } catch (e) {
    return {
      institution_slug: institutionSlug,
      institution_name: institutionSlug,
      unit_id: "",
      status: "failed",
      skip_reason: null,
      institution_warnings: [],
      verification_summary: null,
      review_updated: false,
      error: e instanceof Error ? e.message : "Failed to read extraction output",
    };
  }

  const institutionWarnings = extraction.warnings ?? [];
  const hasInstitutionWarnings = institutionWarnings.length > 0;
  const now = new Date().toISOString();
  const seenKeys = new Set<string>();

  const verifiedRecords: VerifiedRecord[] = extraction.program_records.map((r) =>
    verifyRecord(
      r,
      extraction.institution_metadata.catalog_url,
      extraction.institution_metadata.catalog_year,
      hasInstitutionWarnings,
      institutionWarnings,
      seenKeys,
      now
    )
  );

  const summary = computeSummary(verifiedRecords);

  const vf: VerificationFile = {
    verification_metadata: {
      verification_id: crypto.randomUUID(),
      verified_at: now,
      verifier_version: VERIFIER_VERSION,
      verification_method: "deterministic",
      source_extraction_id: extraction.extraction_metadata.extraction_id,
      source_extraction_path: `research/processed/programs/${institutionSlug}/latest.json`,
      source_snapshot_hash: extraction.extraction_metadata.snapshot_content_hash,
      institution_warnings: institutionWarnings,
      stage: "5b",
    },
    institution_metadata: {
      institution_name: extraction.institution_metadata.institution_name,
      unit_id: extraction.institution_metadata.unit_id,
      catalog_url: extraction.institution_metadata.catalog_url,
      catalog_year: extraction.institution_metadata.catalog_year,
    },
    verification_summary: summary,
    approved_for_product: false,
    verified_records: verifiedRecords,
  };

  writeVerificationFile(institutionSlug, vf);

  const reviewUpdated = updateReviewFileFromVerification(institutionSlug, verifiedRecords, now);

  return {
    institution_slug: institutionSlug,
    institution_name: extraction.institution_metadata.institution_name,
    unit_id: extraction.institution_metadata.unit_id,
    status: "success",
    skip_reason: null,
    institution_warnings: institutionWarnings,
    verification_summary: summary,
    review_updated: reviewUpdated,
    error: null,
  };
}

// ── Status / queue reporting ──────────────────────────────────────────────────

export function getVerificationQueueStatus(): VerificationQueueStatus {
  if (!fs.existsSync(PROGRAMS_BASE_DIR)) {
    return {
      total_institutions_with_extraction: 0,
      total_institutions_with_verification: 0,
      total_with_warnings: 0,
      institutions: [],
    };
  }

  const slugs = fs
    .readdirSync(PROGRAMS_BASE_DIR, { withFileTypes: true })
    .filter((d) => d.isDirectory())
    .map((d) => d.name);

  const institutions: InstitutionVerificationSummary[] = [];

  for (const slug of slugs) {
    const extractionPath = path.join(PROGRAMS_BASE_DIR, slug, "latest.json");
    if (!fs.existsSync(extractionPath)) continue;

    let institutionName = slug;
    let unitId = "";
    let extractionId: string | null = null;
    let institutionWarnings: string[] = [];

    try {
      const ex = JSON.parse(fs.readFileSync(extractionPath, "utf-8")) as ExtractionOutput;
      institutionName = ex.institution_metadata.institution_name;
      unitId = ex.institution_metadata.unit_id;
      extractionId = ex.extraction_metadata.extraction_id;
      institutionWarnings = ex.warnings ?? [];
    } catch {
      /* use defaults */
    }

    const vf = readVerificationFile(slug);

    institutions.push({
      institution_slug: slug,
      institution_name: institutionName,
      unit_id: unitId,
      has_extraction: true,
      has_verification: !!vf,
      institution_warnings: institutionWarnings,
      verification_summary: vf?.verification_summary ?? null,
      verified_at: vf?.verification_metadata.verified_at ?? null,
      source_extraction_id: extractionId,
    });
  }

  return {
    total_institutions_with_extraction: institutions.length,
    total_institutions_with_verification: institutions.filter((i) => i.has_verification).length,
    total_with_warnings: institutions.filter((i) => i.institution_warnings.length > 0).length,
    institutions,
  };
}
