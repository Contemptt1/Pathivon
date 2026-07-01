// Stage 5: Program Review
// Creates and manages review files for extracted draft program records.
// Stores review decisions separately — never modifies raw extraction output.
// Server-side only. Do NOT import in client components.
//
// Invariants:
// - Never sets approved_for_product: true.
// - Never modifies or deletes raw extraction JSON.
// - Never writes to product database.
// - Never marks institution complete.
// - All output is review-prep only, not product approval.

import fs from "fs";
import path from "path";
import crypto from "crypto";
import type { ExtractionOutput } from "./extraction-runner";

// ── Paths ─────────────────────────────────────────────────────────────────────

const CWD = process.cwd();

const DATA_PATH =
  process.env.PATHIVON_DATA_PATH ??
  path.join(CWD, "../../../PathivonData");

const PROGRAMS_BASE_DIR = path.join(DATA_PATH, "research/processed/programs");
const REVIEWS_BASE_DIR = path.join(DATA_PATH, "research/reviews/programs");

export const REVIEWER_VERSION = "1.0.0";

// ── Types ─────────────────────────────────────────────────────────────────────

export type ReviewStatus =
  | "unreviewed"
  | "accepted-for-approval"
  | "needs-correction"
  | "rejected"
  | "duplicate";

export interface RecordReview {
  program_record_id: string;
  program_name: string;
  program_type: string;
  degree_level: string;
  confidence: string;
  extraction_status: string;
  review_status: ReviewStatus;
  reviewer_notes: string;
  evidence: {
    snapshot_path: string;
    source_url: string | null;
    evidence_text: string;
    evidence_file: string;
  } | null;
  missing_fields: string[];
  department: string | null;
  college: string | null;
  updated_at: string;
}

export interface ReviewSummary {
  total: number;
  unreviewed: number;
  accepted_for_approval: number;
  needs_correction: number;
  rejected: number;
  duplicate: number;
  needs_extraction_review: number;
}

export interface ReviewFile {
  review_metadata: {
    review_id: string;
    created_at: string;
    updated_at: string;
    reviewer: string;
    source_extraction_id: string;
    source_extraction_path: string;
    source_snapshot_hash: string;
    extractor_version: string;
    reviewer_version: string;
    stage: 5;
  };
  institution_metadata: {
    institution_name: string;
    unit_id: string;
    catalog_url: string | null;
    catalog_year: string | null;
  };
  review_summary: ReviewSummary;
  approved_for_product: false;
  record_reviews: RecordReview[];
}

export interface InstitutionReviewSummary {
  institution_slug: string;
  institution_name: string;
  unit_id: string;
  total_programs: number;
  has_review: boolean;
  review_file_path: string | null;
  extraction_output_path: string;
  review_summary: ReviewSummary | null;
  latest_extraction_at: string | null;
  latest_review_at: string | null;
}

export interface ReviewQueueStatus {
  total_institutions_with_output: number;
  total_institutions_with_review: number;
  total_programs: number;
  total_unreviewed: number;
  total_accepted_for_approval: number;
  total_needs_correction: number;
  total_rejected: number;
  total_duplicate: number;
  total_needs_extraction_review: number;
  institutions: InstitutionReviewSummary[];
}

// ── Helpers ───────────────────────────────────────────────────────────────────

function computeSummary(records: RecordReview[]): ReviewSummary {
  const s: ReviewSummary = {
    total: records.length,
    unreviewed: 0,
    accepted_for_approval: 0,
    needs_correction: 0,
    rejected: 0,
    duplicate: 0,
    needs_extraction_review: 0,
  };
  for (const r of records) {
    switch (r.review_status) {
      case "unreviewed": s.unreviewed++; break;
      case "accepted-for-approval": s.accepted_for_approval++; break;
      case "needs-correction": s.needs_correction++; break;
      case "rejected": s.rejected++; break;
      case "duplicate": s.duplicate++; break;
    }
    if (r.extraction_status === "needs-review" || r.confidence === "medium" || r.confidence === "low") {
      s.needs_extraction_review++;
    }
  }
  return s;
}

function writeReviewFile(institutionSlug: string, review: ReviewFile): void {
  const dir = path.join(REVIEWS_BASE_DIR, institutionSlug);
  fs.mkdirSync(dir, { recursive: true });

  const latestPath = path.join(dir, "latest.json");
  const content = JSON.stringify(review, null, 2);
  fs.writeFileSync(latestPath, content, "utf-8");

  // Write timestamped file keyed to the snapshot hash (only on first creation)
  const hash = review.review_metadata.source_snapshot_hash.slice(0, 12);
  const date = review.review_metadata.created_at.split("T")[0];
  const namedPath = path.join(dir, `review-${date}-${hash}.json`);
  if (!fs.existsSync(namedPath)) {
    fs.writeFileSync(namedPath, content, "utf-8");
  }
}

// ── Public API ────────────────────────────────────────────────────────────────

export function readReviewFile(institutionSlug: string): ReviewFile | null {
  const latestPath = path.join(REVIEWS_BASE_DIR, institutionSlug, "latest.json");
  if (!fs.existsSync(latestPath)) return null;
  try {
    return JSON.parse(fs.readFileSync(latestPath, "utf-8")) as ReviewFile;
  } catch {
    return null;
  }
}

export function createOrLoadReviewBatch(
  institutionSlug: string
): { review: ReviewFile; created: boolean } {
  const existing = readReviewFile(institutionSlug);
  if (existing) return { review: existing, created: false };

  const latestExtractionPath = path.join(PROGRAMS_BASE_DIR, institutionSlug, "latest.json");
  if (!fs.existsSync(latestExtractionPath)) {
    throw new Error(`No extraction output found for "${institutionSlug}". Run Stage 4 first.`);
  }

  const extraction = JSON.parse(
    fs.readFileSync(latestExtractionPath, "utf-8")
  ) as ExtractionOutput;

  const now = new Date().toISOString();

  const recordReviews: RecordReview[] = extraction.program_records.map((r) => ({
    program_record_id: r.id,
    program_name: r.program_name,
    program_type: r.program_type,
    degree_level: r.degree_level,
    confidence: r.extraction_confidence,
    extraction_status: r.extraction_status,
    review_status: "unreviewed",
    reviewer_notes: "",
    evidence: r.evidence ?? null,
    missing_fields: r.missing_fields ?? [],
    department: r.department,
    college: r.college,
    updated_at: now,
  }));

  const review: ReviewFile = {
    review_metadata: {
      review_id: crypto.randomUUID(),
      created_at: now,
      updated_at: now,
      reviewer: "Luke",
      source_extraction_id: extraction.extraction_metadata.extraction_id,
      source_extraction_path: `research/processed/programs/${institutionSlug}/latest.json`,
      source_snapshot_hash: extraction.extraction_metadata.snapshot_content_hash,
      extractor_version: extraction.extraction_metadata.extractor_version,
      reviewer_version: REVIEWER_VERSION,
      stage: 5,
    },
    institution_metadata: {
      institution_name: extraction.institution_metadata.institution_name,
      unit_id: extraction.institution_metadata.unit_id,
      catalog_url: extraction.institution_metadata.catalog_url,
      catalog_year: extraction.institution_metadata.catalog_year,
    },
    review_summary: computeSummary(recordReviews),
    approved_for_product: false,
    record_reviews: recordReviews,
  };

  writeReviewFile(institutionSlug, review);
  return { review, created: true };
}

export function updateRecordReview(
  institutionSlug: string,
  recordId: string,
  reviewStatus: ReviewStatus,
  reviewerNotes: string
): { success: boolean; error?: string; review?: ReviewFile } {
  const review = readReviewFile(institutionSlug);
  if (!review) {
    return {
      success: false,
      error: `No review file found for "${institutionSlug}". Create a review batch first.`,
    };
  }

  const idx = review.record_reviews.findIndex((r) => r.program_record_id === recordId);
  if (idx === -1) {
    return { success: false, error: `Record "${recordId}" not found in review file.` };
  }

  if (
    !reviewerNotes.trim() &&
    (reviewStatus === "rejected" || reviewStatus === "duplicate" || reviewStatus === "needs-correction")
  ) {
    return {
      success: false,
      error: `Reviewer notes are required when status is "${reviewStatus}".`,
    };
  }

  const now = new Date().toISOString();
  review.record_reviews[idx] = {
    ...review.record_reviews[idx],
    review_status: reviewStatus,
    reviewer_notes: reviewerNotes.trim(),
    updated_at: now,
  };

  review.review_metadata.updated_at = now;
  review.review_summary = computeSummary(review.record_reviews);

  writeReviewFile(institutionSlug, review);
  return { success: true, review };
}

export function getReviewQueueStatus(): ReviewQueueStatus {
  if (!fs.existsSync(PROGRAMS_BASE_DIR)) {
    return {
      total_institutions_with_output: 0,
      total_institutions_with_review: 0,
      total_programs: 0,
      total_unreviewed: 0,
      total_accepted_for_approval: 0,
      total_needs_correction: 0,
      total_rejected: 0,
      total_duplicate: 0,
      total_needs_extraction_review: 0,
      institutions: [],
    };
  }

  const slugs = fs
    .readdirSync(PROGRAMS_BASE_DIR, { withFileTypes: true })
    .filter((d) => d.isDirectory())
    .map((d) => d.name);

  const institutions: InstitutionReviewSummary[] = [];

  for (const slug of slugs) {
    const latestExtractionPath = path.join(PROGRAMS_BASE_DIR, slug, "latest.json");
    if (!fs.existsSync(latestExtractionPath)) continue;

    let institutionName = slug;
    let unitId = "";
    let totalPrograms = 0;
    let latestExtractionAt: string | null = null;

    try {
      const extraction = JSON.parse(
        fs.readFileSync(latestExtractionPath, "utf-8")
      ) as ExtractionOutput;
      institutionName = extraction.institution_metadata.institution_name;
      unitId = extraction.institution_metadata.unit_id;
      totalPrograms = extraction.extraction_statistics.total_programs;
      latestExtractionAt = extraction.extraction_metadata.extracted_at;
    } catch {
      // use defaults if unreadable
    }

    const reviewFile = readReviewFile(slug);

    institutions.push({
      institution_slug: slug,
      institution_name: institutionName,
      unit_id: unitId,
      total_programs: totalPrograms,
      has_review: !!reviewFile,
      review_file_path: reviewFile
        ? `research/reviews/programs/${slug}/latest.json`
        : null,
      extraction_output_path: `research/processed/programs/${slug}/latest.json`,
      review_summary: reviewFile?.review_summary ?? null,
      latest_extraction_at: latestExtractionAt,
      latest_review_at: reviewFile?.review_metadata.updated_at ?? null,
    });
  }

  let totalPrograms = 0,
    totalUnreviewed = 0,
    totalAccepted = 0,
    totalNeedsCorrection = 0,
    totalRejected = 0,
    totalDuplicate = 0,
    totalNeedsExtractionReview = 0,
    totalWithReview = 0;

  for (const inst of institutions) {
    totalPrograms += inst.total_programs;
    if (inst.review_summary) {
      totalWithReview++;
      totalUnreviewed += inst.review_summary.unreviewed;
      totalAccepted += inst.review_summary.accepted_for_approval;
      totalNeedsCorrection += inst.review_summary.needs_correction;
      totalRejected += inst.review_summary.rejected;
      totalDuplicate += inst.review_summary.duplicate;
      totalNeedsExtractionReview += inst.review_summary.needs_extraction_review;
    }
  }

  return {
    total_institutions_with_output: institutions.length,
    total_institutions_with_review: totalWithReview,
    total_programs: totalPrograms,
    total_unreviewed: totalUnreviewed,
    total_accepted_for_approval: totalAccepted,
    total_needs_correction: totalNeedsCorrection,
    total_rejected: totalRejected,
    total_duplicate: totalDuplicate,
    total_needs_extraction_review: totalNeedsExtractionReview,
    institutions,
  };
}
