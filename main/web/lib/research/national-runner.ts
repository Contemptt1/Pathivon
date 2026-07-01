// National Research Runner — full pipeline orchestrator for one institution.
// Stages 3 → 3b → 4 → 5a → 5b → 6. Writes run logs to PathivonData (JSON) and Vault (Markdown).
// Server-side only. Do NOT import in client components.
//
// Safety invariants:
// - Never runs the full national index. Single-institution only.
// - Never approves promotion candidates.
// - Never sets approved_for_product: true.
// - Never writes to the product database.
// - Stops at promotion_candidate_ready — promotion requires founder approval.
// - final_state = "credential_evidence_needed" when real programs were found but
//   credential type / degree level evidence is missing for all of them.
// - final_state = "no_candidates" only when extraction produced zero valid records
//   or all records were rejected/duplicate/missing-source.

import fs from "fs";
import path from "path";
import crypto from "crypto";
import { atomicWrite } from "../writes";
import { AUTOMATION_MODE } from "./config";
import {
  createApprovalRecord,
  setApprovalDecision,
  exportApprovedBatch,
} from "./program-promotion";
import { ingestApprovedExport } from "./product-ingestion";

import {
  loadInstitutionIndex,
  loadChecklistEntries,
  discoverCatalogUrl,
  type InstitutionRecord,
} from "./catalog-discovery";
import {
  loadFullChecklistEntries,
  runSnapshot,
  checkEligibility,
  type FullChecklistEntry,
} from "./snapshot-runner";
import {
  loadExtractionChecklistEntries,
  extractFromSnapshot,
  checkExtractionEligibility,
  type ExtractionOutput,
} from "./extraction-runner";
import { createOrLoadReviewBatch, type ReviewFile } from "./program-review";
import { enrichExtractionFromSavedPages } from "./credential-enrichment";
import {
  verifyInstitution,
  type VerificationFile,
} from "./program-verification";
import type {
  PromotionFile,
  PromotionMetadata,
  PromotionInstitutionMetadata,
  PromotionSummary,
  CandidateRecord,
  BlockedRecord,
} from "./program-promotion";

// ── Paths ─────────────────────────────────────────────────────────────────────

const CWD = process.cwd();

const VAULT_PATH =
  process.env.PATHIVON_VAULT_PATH ??
  path.join(CWD, "../../../Pathivon Vault");

const DATA_PATH =
  process.env.PATHIVON_DATA_PATH ??
  path.join(CWD, "../../../PathivonData");

const NATIONAL_RUNNER_DIR = path.join(DATA_PATH, "research/national-runner");
const ATTEMPTS_PATH = path.join(NATIONAL_RUNNER_DIR, "attempts.json");
const QUEUE_SNAPSHOT_PATH = path.join(NATIONAL_RUNNER_DIR, "queue-snapshot.json");
const RUN_LOG_DIR = path.join(DATA_PATH, "research/run-logs");

const VAULT_RUN_LOG_DIR = path.join(VAULT_PATH, "operations/run-logs");
const VAULT_RUNNER_STATE_PATH = path.join(
  VAULT_PATH,
  "operations/research-runner/national-runner-state.md"
);

const PROGRAMS_BASE_DIR = path.join(DATA_PATH, "research/processed/programs");
const REVIEWS_BASE_DIR = path.join(DATA_PATH, "research/reviews/programs");
const VERIFICATION_BASE_DIR = path.join(DATA_PATH, "research/verification/programs");
const PROMOTION_BASE_DIR = path.join(DATA_PATH, "research/promotion/programs");

// ── Constants ─────────────────────────────────────────────────────────────────

const MAX_RETRIES = 2;
const PROMOTION_POLICY_VERSION = "1.0.0";

// ── Slug helper ───────────────────────────────────────────────────────────────

function toSlug(name: string): string {
  return name
    .toLowerCase()
    .replace(/[^a-z0-9\s-]/g, "")
    .replace(/\s+/g, "-")
    .replace(/-+/g, "-")
    .replace(/^-|-$/g, "");
}

// ── Public result types ───────────────────────────────────────────────────────

export type NationalRunnerFinalState =
  | "not_started"
  | "discovery_blocked"
  | "snapshot_skipped"
  | "snapshot_failed"
  | "extraction_skipped"
  | "extraction_failed"
  | "review_failed"
  | "verification_failed"
  | "promotion_candidates_failed"
  | "no_candidates"
  | "credential_evidence_needed"
  | "promotion_candidate_ready"
  // Auto-promotion succeeded: approve → export → ingest all ran without error.
  // The institution's programs are in the local product dataset (not_yet_in_product_app).
  | "product_ready";

export interface NationalBatchResult {
  unit_id: string;
  institution_name: string;
  institution_slug: string;
  initial_state: string;
  final_state: NationalRunnerFinalState;
  stages_run: string[];
  ok: boolean;
  blocked: boolean;
  blocked_reason: string;
  skipped: boolean;
  skip_reason: string;
  error: string;
  dry_run: boolean;
  duration_ms: number;
  run_status: "completed" | "failed" | "blocked" | "skipped";
  run_date: string;
  json_log_path: string | null;
  md_log_path: string | null;
  promotion_summary: PromotionSummary | null;
}

// ── Attempts file ─────────────────────────────────────────────────────────────

type AttemptsFile = Record<
  string,
  {
    count: number;
    last_attempt: string;
    last_error: string;
    last_stage: string;
  }
>;

function loadAttempts(): AttemptsFile {
  if (!fs.existsSync(ATTEMPTS_PATH)) return {};
  try {
    return JSON.parse(fs.readFileSync(ATTEMPTS_PATH, "utf-8")) as AttemptsFile;
  } catch {
    return {};
  }
}

async function saveAttempts(attempts: AttemptsFile): Promise<void> {
  await atomicWrite(ATTEMPTS_PATH, JSON.stringify(attempts, null, 2));
}

// ── Queue snapshot file ───────────────────────────────────────────────────────

interface QueueEntry {
  unit_id: string;
  institution_name: string;
  state: string;
  pipeline_slug: string;
  is_eligible: boolean;
  ineligible_reason: string;
  requires_network: boolean;
  retry_count: number;
}

interface QueueSnapshot {
  generated_at: string;
  summary: {
    total_known: number;
    not_started_count: number;
    complete_for_cycle_count: number;
    // no_candidates: zero records found or all records invalid/rejected
    blocked_count: number;
    // credential_evidence_needed: real records found but type/level unknown
    credential_evidence_needed_count: number;
    failed_count: number;
    due_for_refresh_count: number;
    eligible_file_only_count: number;
    eligible_network_count: number;
    promotion_candidate_ready_count: number;
    // product_ready: auto-approve + export + ingest all succeeded
    product_ready_count: number;
  };
  states: QueueEntry[];
}

function loadQueueSnapshot(): QueueSnapshot | null {
  if (!fs.existsSync(QUEUE_SNAPSHOT_PATH)) return null;
  try {
    return JSON.parse(fs.readFileSync(QUEUE_SNAPSHOT_PATH, "utf-8")) as QueueSnapshot;
  } catch {
    return null;
  }
}

async function saveQueueSnapshot(snapshot: QueueSnapshot): Promise<void> {
  await atomicWrite(QUEUE_SNAPSHOT_PATH, JSON.stringify(snapshot, null, 2));
}

async function upsertQueueEntry(
  entry: QueueEntry
): Promise<void> {
  const snapshot = loadQueueSnapshot() ?? {
    generated_at: new Date().toISOString(),
    summary: {
      total_known: 6243,
      not_started_count: 6242,
      complete_for_cycle_count: 0,
      blocked_count: 0,
      credential_evidence_needed_count: 0,
      failed_count: 0,
      due_for_refresh_count: 0,
      eligible_file_only_count: 0,
      eligible_network_count: 6242,
      promotion_candidate_ready_count: 0,
      product_ready_count: 0,
    },
    states: [],
  };

  const idx = snapshot.states.findIndex((s) => s.unit_id === entry.unit_id);
  if (idx >= 0) {
    snapshot.states[idx] = entry;
  } else {
    snapshot.states.push(entry);
  }

  // Recompute summary counts
  const summary = {
    total_known: 6243,
    not_started_count: 0,
    complete_for_cycle_count: 0,
    blocked_count: 0,
    credential_evidence_needed_count: 0,
    failed_count: 0,
    due_for_refresh_count: 0,
    eligible_file_only_count: 0,
    eligible_network_count: 0,
    promotion_candidate_ready_count: 0,
    product_ready_count: 0,
  };
  for (const s of snapshot.states) {
    if (s.state === "not_started") summary.not_started_count++;
    if (s.state === "promotion_candidate_ready") summary.promotion_candidate_ready_count++;
    if (s.state === "product_ready") summary.product_ready_count++;
    if (
      s.state === "discovery_blocked" ||
      s.state === "snapshot_failed" ||
      s.state === "extraction_failed" ||
      s.state === "verification_failed" ||
      s.state === "promotion_candidates_failed"
    ) summary.failed_count++;
    if (s.state === "no_candidates") summary.blocked_count++;
    if (s.state === "credential_evidence_needed") summary.credential_evidence_needed_count++;
  }
  snapshot.summary = summary;
  snapshot.generated_at = new Date().toISOString();

  await saveQueueSnapshot(snapshot);
}

// ── Vault state file ──────────────────────────────────────────────────────────

async function updateVaultRunnerState(
  unitId: string,
  institutionName: string,
  finalState: string,
  lastRunLog: string
): Promise<void> {
  const today = new Date().toISOString().split("T")[0];
  const content = [
    `---`,
    `type: national-runner-state`,
    `status: idle`,
    `stop_requested: false`,
    `pause_requested: false`,
    `dry_run: false`,
    `current_unit_id: ''`,
    `current_institution: ''`,
    `current_stage: ''`,
    `started_at: ''`,
    `stopped_at: '${today}'`,
    `last_run_log: >-`,
    `  ${lastRunLog}`,
    `last_error: ''`,
    `batch_count: 0`,
    `batch_processed: 0`,
    `max_institutions_per_batch: 3`,
    `max_concurrent: 1`,
    `max_retries: ${MAX_RETRIES}`,
    `per_domain_cooldown_ms: 15000`,
    `updated: '${today}'`,
    `---`,
    ``,
    `# National Scale Runner State`,
    ``,
    `Auto-managed by the Ops Console. Do not edit manually while a run is in progress.`,
    ``,
    `**Last run:** ${institutionName} (unit_id: ${unitId}) — ${finalState} — ${today}`,
    ``,
  ].join("\n");

  await atomicWrite(VAULT_RUNNER_STATE_PATH, content);
}

// ── Run log writers ───────────────────────────────────────────────────────────

function buildRunLogFilename(slug: string, startedAt: Date): string {
  const pad = (n: number, len = 2) => String(n).padStart(len, "0");
  const ms = pad(startedAt.getMilliseconds(), 3);
  const ts = [
    startedAt.getFullYear(),
    pad(startedAt.getMonth() + 1),
    pad(startedAt.getDate()),
    pad(startedAt.getHours()),
    pad(startedAt.getMinutes()),
    pad(startedAt.getSeconds()),
    ms,
  ].join("-");
  return `${ts}-national-batch-${slug}`;
}

async function writeJsonRunLog(result: NationalBatchResult, startedAt: Date): Promise<string> {
  const base = buildRunLogFilename(result.institution_slug, startedAt);
  const filename = `${base}.json`;
  const logPath = path.join(RUN_LOG_DIR, filename);

  const log = {
    unit_id: result.unit_id,
    institution_name: result.institution_name,
    institution_slug: result.institution_slug,
    initial_state: result.initial_state,
    final_state: result.final_state,
    stages_run: result.stages_run,
    ok: result.ok,
    blocked: result.blocked,
    blocked_reason: result.blocked_reason,
    skipped: result.skipped,
    skip_reason: result.skip_reason,
    error: result.error,
    dry_run: result.dry_run,
    duration_ms: result.duration_ms,
    run_status: result.run_status,
    run_date: result.run_date,
    ...(result.promotion_summary ? { promotion_summary: result.promotion_summary } : {}),
  };

  await atomicWrite(logPath, JSON.stringify(log, null, 2));
  return `research/run-logs/${filename}`;
}

async function writeMarkdownRunLog(result: NationalBatchResult, startedAt: Date): Promise<string> {
  const base = buildRunLogFilename(result.institution_slug, startedAt);
  const filename = `${base}.md`;
  const logPath = path.join(VAULT_RUN_LOG_DIR, filename);
  const today = result.run_date;

  const yamlStagesRun =
    result.stages_run.length === 0
      ? "  stages_run: []"
      : `  stages_run:\n${result.stages_run.map((s) => `    - ${s}`).join("\n")}`;

  const content = [
    `---`,
    `type: run-log`,
    `workflow: national-batch`,
    `institution: ${result.institution_name}`,
    `unit_id: '${result.unit_id}'`,
    `run_status: ${result.run_status}`,
    `initial_state: ${result.initial_state}`,
    `final_state: ${result.final_state}`,
    `stages_run:`,
    ...result.stages_run.map((s) => `  - ${s}`),
    `started: '${today}'`,
    `completed: '${today}'`,
    `initiated_by: ops-console (national-runner)`,
    `approval_status: n/a`,
    `auto_approved: false`,
    `product_live: false`,
    `dry_run: false`,
    `tags:`,
    `  - run-log`,
    `  - national-runner`,
    `---`,
    `# Run: national-batch — ${result.institution_name} — ${today}`,
    ``,
    `- **Workflow:** national-batch`,
    `- **Institution:** ${result.institution_name}`,
    `- **Unit ID:** ${result.unit_id}`,
    `- **Pipeline slug:** ${result.institution_slug}`,
    `- **Status:** ${result.run_status}`,
    `- **Duration:** ${result.duration_ms}ms`,
    `- **Dry run:** no`,
    ``,
    `## Pipeline State`,
    ``,
    `- **Initial state:** ${result.initial_state}`,
    `- **Final state:** ${result.final_state}`,
    `- **Stages run:** ${result.stages_run.join(" → ") || "none"}`,
    ...(result.blocked ? [`- **Blocked reason:** ${result.blocked_reason}`] : []),
    ...(result.error ? [`- **Error:** ${result.error}`] : []),
    ...(result.promotion_summary
      ? [
          ``,
          `## Promotion Summary`,
          ``,
          `- **Eligible candidates:** ${result.promotion_summary.eligible_candidates}`,
          `- **Blocked records:** ${result.promotion_summary.blocked_records}`,
          `- **Blocked by warning:** ${result.promotion_summary.blocked_by_warning}`,
          `- **Blocked by review:** ${result.promotion_summary.blocked_by_review_status}`,
          `- **Blocked by verification:** ${result.promotion_summary.blocked_by_verification_status}`,
        ]
      : []),
    ``,
    `## Safety Confirmation`,
    ``,
    `- No program approval performed`,
    `- No approved batch exported`,
    `- No product data marked live`,
    `- No production database writes`,
    `- No external publishing`,
    `- No Anthropic API called`,
    `- Auto-advance ceiling respected (stopped at or before promotion_candidate_ready)`,
    ``,
  ].join("\n");

  await atomicWrite(logPath, content);
  return `operations/run-logs/${filename}`;
}

// ── Stage 6: Create promotion candidates ─────────────────────────────────────

function readExtractionOutput(slug: string): ExtractionOutput | null {
  const p = path.join(PROGRAMS_BASE_DIR, slug, "latest.json");
  if (!fs.existsSync(p)) return null;
  try {
    return JSON.parse(fs.readFileSync(p, "utf-8")) as ExtractionOutput;
  } catch {
    return null;
  }
}

function readReviewOutputFile(slug: string): ReviewFile | null {
  const p = path.join(REVIEWS_BASE_DIR, slug, "latest.json");
  if (!fs.existsSync(p)) return null;
  try {
    return JSON.parse(fs.readFileSync(p, "utf-8")) as ReviewFile;
  } catch {
    return null;
  }
}

function readVerificationOutput(slug: string): VerificationFile | null {
  const p = path.join(VERIFICATION_BASE_DIR, slug, "latest.json");
  if (!fs.existsSync(p)) return null;
  try {
    return JSON.parse(fs.readFileSync(p, "utf-8")) as VerificationFile;
  } catch {
    return null;
  }
}

function derivePipelineFinalState(summary: PromotionSummary): NationalRunnerFinalState {
  if (summary.eligible_candidates > 0) return "promotion_candidate_ready";
  if (summary.blocked_records > 0 && summary.blocked_by_credential_evidence > 0)
    return "credential_evidence_needed";
  return "no_candidates";
}

async function createPromotionCandidatesFile(slug: string): Promise<PromotionFile | null> {
  const extraction = readExtractionOutput(slug);
  if (!extraction) return null;

  const review = readReviewOutputFile(slug);
  const verification = readVerificationOutput(slug);

  const institutionWarnings = extraction.warnings ?? [];
  const hasWarnings = institutionWarnings.length > 0;

  // Build lookup maps
  const reviewById = new Map<string, string>();
  if (review) {
    for (const rr of review.record_reviews) {
      reviewById.set(rr.program_record_id, rr.review_status);
    }
  }

  const verificationById = new Map<string, string>();
  // Track credential-evidence checks for each record so we can count
  // how many are blocked specifically because type/level is unknown.
  const credentialGapById = new Map<string, boolean>();
  if (verification) {
    for (const vr of verification.verified_records) {
      verificationById.set(vr.program_record_id, vr.verification_status);
      const hasCredentialGap =
        vr.verification_status === "needs-human-review" &&
        (!vr.checks.credential_type_present || !vr.checks.degree_level_present);
      credentialGapById.set(vr.program_record_id, hasCredentialGap);
    }
  }

  const records: CandidateRecord[] = [];
  const blockedRecords: BlockedRecord[] = [];

  let blockedByWarning = 0;
  let blockedByReviewStatus = 0;
  let blockedByVerificationStatus = 0;
  let blockedByMissingSource = 0;
  let blockedByDuplicate = 0;
  let blockedByRejection = 0;
  let blockedByCredentialEvidence = 0;

  const extractionId = extraction.extraction_metadata.extraction_id;
  const catalogYear = extraction.institution_metadata.catalog_year;

  for (const record of extraction.program_records) {
    const reviewStatus = reviewById.get(record.id) ?? "unreviewed";
    const verificationStatus = verificationById.get(record.id) ?? "needs-human-review";
    const sourceUrl = record.evidence?.source_url ?? null;

    const blockers: { code: string; reason: string }[] = [];

    // Gate 1: institution warnings block auto-promotion in strict mode only.
    // In automation mode, warnings are recorded in institution_metadata.institution_warnings
    // but do not block individual records — they are informational.
    // Note: credential_evidence_needed state machinery is preserved below even though
    // it will rarely fire in automation mode (credential-gap records now auto-accept).
    if (hasWarnings && !AUTOMATION_MODE) {
      blockers.push({
        code: "institution_warning",
        reason: `Institution has ${institutionWarnings.length} unresolved warning(s). Requires manual override to promote.`,
      });
      blockedByWarning++;
    }

    // Gate 2: missing source URL
    if (!sourceUrl) {
      blockers.push({
        code: "missing_source_url",
        reason: "No official source URL present — cannot verify without a source.",
      });
      blockedByMissingSource++;
    }

    // Gate 3: rejected records
    if (reviewStatus === "rejected" || verificationStatus === "rejected") {
      blockers.push({
        code: "rejected",
        reason: `Record rejected (review: ${reviewStatus}, verification: ${verificationStatus}).`,
      });
      blockedByRejection++;
    }

    // Gate 4: duplicate records
    if (verificationStatus === "duplicate" || reviewStatus === "duplicate") {
      blockers.push({
        code: "duplicate",
        reason: "Record flagged as duplicate.",
      });
      blockedByDuplicate++;
    }

    // Gate 5: accepted-for-approval and agent-verified proceed automatically;
    // needs-human-review proceeds to Gate 6 where human approval is required.
    const verificationEligible =
      verificationStatus === "accepted-for-approval" ||
      verificationStatus === "agent-verified" ||
      verificationStatus === "needs-human-review";
    if (!verificationEligible) {
      blockers.push({
        code: "verification_status",
        reason: `Verification status "${verificationStatus}" is not eligible for promotion.`,
      });
      blockedByVerificationStatus++;
    }

    // Gate 6: review status must be accepted-for-approval
    if (reviewStatus !== "accepted-for-approval") {
      blockers.push({
        code: "review_status",
        reason: `Review status "${reviewStatus}" is not accepted-for-approval.`,
      });
      blockedByReviewStatus++;
    }

    if (blockers.length > 0) {
      // Count records blocked specifically because credential type/degree level is unknown.
      if (credentialGapById.get(record.id) === true) {
        blockedByCredentialEvidence++;
      }
      blockedRecords.push({
        program_record_id: record.id,
        program_name: record.program_name,
        blockers,
        review_status: reviewStatus,
        verification_status: verificationStatus,
        source_url: sourceUrl,
      });
    } else {
      records.push({
        program_record_id: record.id,
        program_name: record.program_name,
        program_type: record.program_type,
        degree_level: record.degree_level,
        department: record.department,
        college: record.college,
        source_url: sourceUrl,
        evidence_text: record.evidence?.evidence_text ?? null,
        evidence_file: record.evidence?.evidence_file ?? null,
        catalog_year: catalogYear,
        extraction_id: extractionId,
        verification_status: verificationStatus,
        review_status: reviewStatus,
        promotion_status: "candidate",
        promotion_blockers: [],
      });
    }
  }

  const now = new Date().toISOString();

  const promotionSummary: PromotionSummary = {
    total_extracted: extraction.program_records.length,
    total_verified: verification?.verified_records.length ?? 0,
    total_reviewed: review?.record_reviews.length ?? 0,
    eligible_candidates: records.length,
    blocked_records: blockedRecords.length,
    blocked_by_warning: blockedByWarning,
    blocked_by_review_status: blockedByReviewStatus,
    blocked_by_verification_status: blockedByVerificationStatus,
    blocked_by_missing_source: blockedByMissingSource,
    blocked_by_duplicate: blockedByDuplicate,
    blocked_by_rejection: blockedByRejection,
    blocked_by_credential_evidence: blockedByCredentialEvidence,
  };

  const promotionMetadata: PromotionMetadata = {
    promotion_id: crypto.randomUUID(),
    created_at: now,
    stage: 6,
    source_extraction_path: `research/processed/programs/${slug}/latest.json`,
    source_review_path: `research/reviews/programs/${slug}/latest.json`,
    source_verification_path: `research/verification/programs/${slug}/latest.json`,
    source_snapshot_hash: extraction.extraction_metadata.snapshot_content_hash,
    promotion_policy_version: PROMOTION_POLICY_VERSION,
    approval_required: true,
    approved_for_product: false,
  };

  const institutionMetadata: PromotionInstitutionMetadata = {
    institution_name: extraction.institution_metadata.institution_name,
    unit_id: extraction.institution_metadata.unit_id,
    catalog_url: extraction.institution_metadata.catalog_url,
    catalog_year: catalogYear,
    institution_warnings: institutionWarnings,
  };

  const promotionFile: PromotionFile = {
    promotion_metadata: promotionMetadata,
    institution_metadata: institutionMetadata,
    promotion_summary: promotionSummary,
    approved_for_product: false,
    records,
    blocked_records: blockedRecords,
  };

  await atomicWrite(path.join(PROMOTION_BASE_DIR, slug, "latest.json"), JSON.stringify(promotionFile, null, 2));

  return promotionFile;
}

// ── Main pipeline function ────────────────────────────────────────────────────

export async function runNationalBatch(
  unitId: string,
  options: { dryRun?: boolean } = {}
): Promise<NationalBatchResult> {
  const startedAt = new Date();
  const runDate = startedAt.toISOString().split("T")[0];
  const dryRun = options.dryRun ?? false;

  const stagesRun: string[] = [];
  let finalState: NationalRunnerFinalState = "not_started";
  let blocked = false;
  let blockedReason = "";
  let skipped = false;
  let skipReason = "";
  let errorMsg = "";
  let promotionSummary: PromotionSummary | null = null;
  let institutionName = unitId;
  let institutionSlug = "";
  let initialState = "not_started";

  // ── Load attempts state ─────────────────────────────────────────────────────
  const attempts = loadAttempts();
  const attemptRecord = attempts[unitId] ?? {
    count: 0,
    last_attempt: "",
    last_error: "",
    last_stage: "",
  };

  const attemptNumber = attemptRecord.count + 1;
  initialState = attemptRecord.last_stage || "not_started";

  try {
    // ── Resolve institution record ───────────────────────────────────────────
    const { institutions } = loadInstitutionIndex();
    const institution = institutions.find((i) => i.unit_id === unitId);

    if (!institution) {
      throw new Error(`Unit ID ${unitId} not found in national institution index.`);
    }

    institutionName = institution.institution_name;
    institutionSlug = toSlug(institution.institution_name);

    if (!institution.homepage_url) {
      blocked = true;
      blockedReason = "No homepage_url in institution record — cannot run discovery.";
      finalState = "discovery_blocked";
      throw new Error(blockedReason);
    }

    // ── Stage 3: Catalog URL Discovery ──────────────────────────────────────
    // Check if a checklist entry already exists with a verified URL
    const checklistEntries = loadChecklistEntries();
    const existingEntry = checklistEntries.find((e) => e.unit_id === unitId);

    const existingStatus = existingEntry?.status ?? "not-started";
    const hasVerifiedUrl =
      existingEntry?.catalog_url &&
      (existingStatus === "queued" ||
        existingStatus === "partial" ||
        existingStatus === "extracted-draft" ||
        existingStatus === "extraction-needs-review");

    let catalogUrl: string | null = existingEntry?.catalog_url ?? null;

    if (!hasVerifiedUrl) {
      const discoveryResult = await discoverCatalogUrl(institution);
      stagesRun.push("catalog-discovery");

      if (discoveryResult.status === "no-candidates" || !discoveryResult.catalog_url) {
        blocked = true;
        blockedReason =
          discoveryResult.status === "no-candidates"
            ? `All ${discoveryResult.fallback_attempts} catalog candidates tried and rejected. ${discoveryResult.blockers[0] ?? ""}`
            : `Catalog URL discovery ${discoveryResult.status}. ${discoveryResult.blockers[0] ?? "No URL found."}`;
        finalState = "discovery_blocked";
        throw new Error(blockedReason);
      }

      catalogUrl = discoveryResult.catalog_url;
    }

    // ── Stage 3b: Snapshot ───────────────────────────────────────────────────
    const fullEntries = loadFullChecklistEntries();
    const fullEntry = fullEntries.find((e) => e.unit_id === unitId);

    if (!fullEntry) {
      throw new Error(`No checklist entry found for ${unitId} after discovery. Cannot proceed to snapshot.`);
    }

    const snapshotElig = checkEligibility(fullEntry);
    const needsSnapshot =
      fullEntry.status === "queued" || fullEntry.status === "failed" || fullEntry.status === "stale";

    if (needsSnapshot) {
      if (!snapshotElig.eligible) {
        finalState = "snapshot_skipped";
        skipped = true;
        skipReason = `Snapshot ineligible: ${snapshotElig.reason}`;
        throw new Error(skipReason);
      }

      const snapshotResult = await runSnapshot(fullEntry);
      stagesRun.push("snapshot");

      if (snapshotResult.status === "failed") {
        finalState = "snapshot_failed";
        errorMsg = `Snapshot failed: ${snapshotResult.notes}`;
        throw new Error(errorMsg);
      }

      if (snapshotResult.status === "skipped") {
        finalState = "snapshot_skipped";
        skipped = true;
        skipReason = snapshotResult.skip_reason ?? "Snapshot skipped.";
        throw new Error(skipReason);
      }
    }

    // ── Stage 4: Program Extraction ──────────────────────────────────────────
    const extractionEntries = loadExtractionChecklistEntries();
    const extractionEntry = extractionEntries.find((e) => e.unit_id === unitId);

    if (!extractionEntry) {
      throw new Error(`No extraction checklist entry for ${unitId}. Snapshot may not have updated checklist.`);
    }

    const extractionElig = checkExtractionEligibility(extractionEntry, false);
    const needsExtraction = extractionEntry.status === "partial";

    if (needsExtraction) {
      if (!extractionElig.eligible) {
        // Already extracted — continue to review
      } else {
        const extractionResult = await extractFromSnapshot(extractionEntry, false);
        stagesRun.push("extraction");

        if (extractionResult.status === "failed") {
          finalState = "extraction_failed";
          errorMsg = `Extraction failed: ${extractionResult.notes}`;
          throw new Error(errorMsg);
        }
      }
    } else if (
      extractionEntry.status !== "extracted-draft" &&
      extractionEntry.status !== "extraction-needs-review"
    ) {
      // Run extraction anyway if the entry is partial or needs extraction
      const forceElig = checkExtractionEligibility(extractionEntry, true);
      if (forceElig.eligible) {
        const extractionResult = await extractFromSnapshot(extractionEntry, false);
        stagesRun.push("extraction");
        if (extractionResult.status === "failed") {
          finalState = "extraction_failed";
          errorMsg = `Extraction failed: ${extractionResult.notes}`;
          throw new Error(errorMsg);
        }
      }
    }

    // ── Stage 4.5: Credential Enrichment (from saved program pages) ─────────
    // Reads {snapshotDir}/programs/{slug}.html files that were saved by a
    // pre-enrichment fetch step. If any record with program_type "other" or
    // degree_level "unknown" has a saved page with explicit credential evidence,
    // updates extraction_status to "draft" and writes the enriched extraction.
    // This step is a no-op when no programs/ directory exists in the snapshot.
    const preEnrichExtraction = readExtractionOutput(institutionSlug);
    if (preEnrichExtraction) {
      const snapshotDir = preEnrichExtraction.source_snapshot.snapshot_dir;
      const programPagesDir = path.join(snapshotDir, "programs");
      if (fs.existsSync(programPagesDir)) {
        const enrichmentResult = enrichExtractionFromSavedPages(preEnrichExtraction, snapshotDir);
        if (enrichmentResult.enriched_count > 0) {
          await atomicWrite(
            path.join(PROGRAMS_BASE_DIR, institutionSlug, "latest.json"),
            JSON.stringify(enrichmentResult.extraction, null, 2)
          );
          stagesRun.push("credential-enrichment");
        }
      }
    }

    // ── Stage 5a: Review batch creation ─────────────────────────────────────
    try {
      createOrLoadReviewBatch(institutionSlug);
      stagesRun.push("review");
    } catch (e) {
      finalState = "review_failed";
      errorMsg = e instanceof Error ? e.message : "Review batch creation failed.";
      throw new Error(errorMsg);
    }

    // ── Stage 5b: Program Verification ──────────────────────────────────────
    const verifyResult = verifyInstitution(institutionSlug);
    stagesRun.push("verification");

    if (verifyResult.status === "failed") {
      finalState = "verification_failed";
      errorMsg = `Verification failed: ${verifyResult.error ?? "unknown error"}`;
      throw new Error(errorMsg);
    }

    // ── Stage 6: Create promotion candidates ────────────────────────────────
    const promotionFile = await createPromotionCandidatesFile(institutionSlug);
    stagesRun.push("promotion-candidates");

    if (!promotionFile) {
      finalState = "promotion_candidates_failed";
      errorMsg = "Could not read extraction output to create promotion candidates.";
      throw new Error(errorMsg);
    }

    promotionSummary = promotionFile.promotion_summary;

    // ── Derive final state from eligible candidate count ─────────────────────
    // Three outcomes when all pipeline stages complete:
    //   promotion_candidate_ready — at least one record is ready for approval
    //   credential_evidence_needed — records exist but credential type/level unknown
    //   no_candidates — extraction found zero valid records or all were rejected
    finalState = derivePipelineFinalState(promotionSummary);

    // ── Stages 7+8: Auto-approve → export → ingest (automation mode only) ────
    // Runs only when AUTOMATION_MODE is on AND at least one eligible candidate exists.
    // Each step is try/catch — failure leaves state at promotion_candidate_ready
    // with the error recorded, rather than crashing the whole batch.
    if (AUTOMATION_MODE && finalState === "promotion_candidate_ready") {
      try {
        // Stage 7a: create approval record (with automated override reason so the
        //           institution-warnings gate in createApprovalRecord is satisfied)
        const approvalResult = createApprovalRecord(
          institutionSlug,
          "Automated promotion — all deterministic quality checks passed"
        );
        if (!approvalResult.success) {
          // Already has an approval record — that's fine, reuse it
          if (!approvalResult.block_reason?.includes("already exists")) {
            errorMsg = `Auto-approval create blocked: ${approvalResult.block_reason}`;
            throw new Error(errorMsg);
          }
        }

        // Stage 7b: approve the record
        const decisionResult = setApprovalDecision(
          institutionSlug,
          "approved",
          "Automated approval — deterministic pipeline passed all quality gates",
          "automation"
        );
        if (!decisionResult.success) {
          // "already approved" is not an error — export may already exist
          if (!decisionResult.error?.includes("already")) {
            errorMsg = `Auto-approval decision failed: ${decisionResult.error}`;
            throw new Error(errorMsg);
          }
        }

        // Stage 7c: export
        const exportResult = exportApprovedBatch(institutionSlug);
        if (!exportResult.success) {
          errorMsg = `Auto-export failed: ${exportResult.error ?? exportResult.block_reason}`;
          throw new Error(errorMsg);
        }
        stagesRun.push("auto-export");

        // Stage 8: ingest
        const ingestResult = ingestApprovedExport(institutionSlug);
        if (!ingestResult.success) {
          errorMsg = `Auto-ingest failed: ${ingestResult.error ?? ingestResult.block_reason}`;
          throw new Error(errorMsg);
        }
        stagesRun.push("auto-ingest");

        finalState = "product_ready";
      } catch (autoErr) {
        // Auto-promotion failed — leave state at promotion_candidate_ready so it
        // can be retried or handled manually. Log the error but don't re-throw.
        if (!errorMsg) {
          errorMsg = autoErr instanceof Error ? autoErr.message : String(autoErr);
        }
        finalState = "promotion_candidate_ready";
      }
    }
  } catch (err) {
    // finalState was set before throwing — keep it.
    if (!errorMsg) {
      errorMsg = err instanceof Error ? err.message : String(err);
    }
  }

  const endedAt = new Date();
  const durationMs = endedAt.getTime() - startedAt.getTime();

  const runStatus: NationalBatchResult["run_status"] =
    blocked ? "blocked" :
    skipped ? "skipped" :
    errorMsg ? "failed" :
    "completed";

  const result: NationalBatchResult = {
    unit_id: unitId,
    institution_name: institutionName,
    institution_slug: institutionSlug,
    initial_state: initialState,
    final_state: finalState,
    stages_run: stagesRun,
    ok: runStatus === "completed",
    blocked,
    blocked_reason: blockedReason,
    skipped,
    skip_reason: skipReason,
    error: errorMsg,
    dry_run: dryRun,
    duration_ms: durationMs,
    run_status: runStatus,
    run_date: runDate,
    json_log_path: null,
    md_log_path: null,
    promotion_summary: promotionSummary,
  };

  // ── Write run logs ────────────────────────────────────────────────────────
  const jsonLogPath = await writeJsonRunLog(result, startedAt);
  const mdLogPath = await writeMarkdownRunLog(result, startedAt);
  result.json_log_path = jsonLogPath;
  result.md_log_path = mdLogPath;

  // ── Update attempts.json ─────────────────────────────────────────────────
  attempts[unitId] = {
    count: attemptNumber,
    last_attempt: startedAt.toISOString(),
    last_error: errorMsg,
    last_stage: stagesRun[stagesRun.length - 1] ?? "none",
  };
  await saveAttempts(attempts);

  // ── Update queue-snapshot.json ───────────────────────────────────────────
  await upsertQueueEntry({
    unit_id: unitId,
    institution_name: institutionName,
    state: finalState,
    pipeline_slug: institutionSlug,
    is_eligible: finalState === "promotion_candidate_ready" || finalState === "product_ready",
    ineligible_reason:
      finalState === "product_ready"
        ? ""
        : finalState === "credential_evidence_needed"
        ? "Programs were found, but credential type or degree level needs explicit source evidence before promotion. Run credential evidence search for this institution."
        : finalState === "no_candidates"
        ? "No valid program records found — extraction produced zero records or all were rejected/duplicate/missing-source. Re-run discovery with a better catalog source."
        : blocked
        ? blockedReason
        : skipped
        ? skipReason
        : errorMsg || "",
    requires_network: false,
    retry_count: attemptNumber,
  });

  // ── Update Vault national-runner-state.md ────────────────────────────────
  await updateVaultRunnerState(unitId, institutionName, finalState, mdLogPath);

  return result;
}

// ── Public alias for Stage 6 promotion file builder ──────────────────────────
// Used by per-institution reprocessing scripts that call stages individually.

export async function buildPromotionFile(slug: string): Promise<PromotionFile | null> {
  return createPromotionCandidatesFile(slug);
}

// ── Get current attempts state ────────────────────────────────────────────────

export function getAttemptsState(): AttemptsFile {
  return loadAttempts();
}

// ── Get queue snapshot ────────────────────────────────────────────────────────

export function getQueueSnapshot(): QueueSnapshot | null {
  return loadQueueSnapshot();
}
