// ─────────────────────────────────────────────────────────────────────────────
// Research pipeline schemas — national institution-program catalog
// ─────────────────────────────────────────────────────────────────────────────

// ── Status union types ────────────────────────────────────────────────────────

export type RefreshStatus =
  | "fresh"
  | "due-soon"
  | "due"
  | "overdue"
  | "blocked"
  | "refresh-in-progress"
  | "refresh-complete";

export type ChangeStatus =
  | "unchanged"
  | "changed"
  | "new-offering-detected"
  | "removed-offering-detected"
  | "renamed-offering-detected"
  | "catalog-year-changed"
  | "source-url-changed"
  | "needs-review";

export type ValidationStatus =
  | "unvalidated"
  | "validated"
  | "needs-review"
  | "conflict-detected"
  | "approved"
  | "rejected"
  | "stale";

export type ProgramType =
  | "major"
  | "minor"
  | "certificate"
  | "certification"
  | "concentration"
  | "track"
  | "degree"
  | "other";

export type DegreeLevel =
  | "associate"
  | "bachelor"
  | "master"
  | "doctoral"
  | "certificate"
  | "certification"
  | "unknown";

export type JobStatus =
  | "queued"
  | "running"
  | "complete"
  | "failed"
  | "waiting_for_validation"
  | "blocked_missing_integration"
  | "paused"
  | "cancelled";

export type InstitutionType =
  | "public-4year"
  | "private-4year"
  | "community-college"
  | "for-profit"
  | "other";

export type SourceType =
  | "official-catalog"
  | "registrar"
  | "academic-department"
  | "ipeds"
  | "college-scorecard"
  | "manual";

export type DiscoveryMethod =
  | "ipeds"
  | "college-scorecard"
  | "agent-discovered"
  | "manual";

export type CipCodeSource =
  | "ipeds"
  | "college-scorecard"
  | "agent-inferred"
  | "manual";

export type ReadEntityType =
  | "university-catalog"
  | "dataset"
  | "webpage"
  | "api-response";

export type ReadStatus = "complete" | "partial" | "failed" | "refresh-needed";
export type StalenessStatus = "fresh" | "stale" | "unknown";

export type MetadataSource =
  | "ipeds"
  | "college-scorecard"
  | "manual"
  | "unknown";

export type JobType =
  | "catalog-discovery"
  | "catalog-extraction"
  | "refresh-check"
  | "refresh-diff"
  | "validation"
  | "full-refresh";

// ── Institution ───────────────────────────────────────────────────────────────

export interface Institution {
  id: string;
  unitid: number | null;
  opeid: string | null;
  name: string;
  city: string;
  state: string;
  institution_type: InstitutionType;
  accreditation_status: "accredited" | "candidate" | "unaccredited" | "unknown";
  carnegie_classification: string | null;
  ipeds_verified: boolean;
  catalog_source_count: number;
  program_count: number;
  last_checked: string | null;
  next_review: string | null;
  last_full_refresh: string | null;
  next_full_refresh: string | null;
  refresh_status: RefreshStatus;
  change_status: ChangeStatus;
  metadata_source: MetadataSource;
  created_at: string;
  updated_at: string;
}

// ── Institution Catalog Source ────────────────────────────────────────────────

export interface InstitutionCatalogSource {
  id: string;
  institution_id: string;
  institution_name: string;
  source_url: string | null;
  source_type: SourceType;
  catalog_year: string | null;
  discovery_method: DiscoveryMethod;
  last_read: string | null;
  last_read_hash: string | null;
  content_hash: string | null;
  robots_txt_checked: boolean;
  robots_txt_allows_read: boolean | null;
  read_count: number;
  last_checked: string | null;
  next_review: string | null;
  refresh_status: RefreshStatus;
  change_status: ChangeStatus;
  validation_status: ValidationStatus;
  created_at: string;
  updated_at: string;
}

// ── Catalog Read Ledger Entry ─────────────────────────────────────────────────
// Extends the general source-read-ledger pattern with catalog-specific fields.

export interface CatalogReadLedgerEntry {
  read_id: string;
  source_id: string;
  source_name: string;
  entity_id: string;
  entity_type: ReadEntityType;
  institution_id: string | null;
  institution_name: string | null;
  catalog_source_id: string | null;
  date_read: string;
  catalog_year: string | null;
  status: ReadStatus;
  staleness_status: StalenessStatus;
  fields_extracted: string[];
  missing_fields: string[];
  content_hash: string | null;
  previous_hash: string | null;
  hash_changed: boolean | null;
  next_review: string;
  related_evidence: string[];
  agent_job_id: string | null;
  notes: string | null;
}

// ── Program Offering ──────────────────────────────────────────────────────────

export interface ProgramOffering {
  id: string;
  institution_id: string;
  institution_name: string;
  program_name: string;
  program_type: ProgramType;
  degree_level: DegreeLevel;
  cip_code: string | null;
  cip_code_source: CipCodeSource | null;
  catalog_source_id: string;
  catalog_year: string | null;
  source_url: string | null;
  first_seen: string;
  last_seen: string;
  last_checked: string;
  next_review: string;
  refresh_status: RefreshStatus;
  change_status: ChangeStatus;
  validation_status: ValidationStatus;
  approved_for_product: boolean;
  evidence_ids: string[];
  notes: string | null;
}

// ── Catalog Refresh Job ───────────────────────────────────────────────────────

export interface CatalogRefreshJob {
  id: string;
  job_type: JobType;
  institution_id: string | null;
  institution_name: string | null;
  catalog_source_id: string | null;
  state_scope: string | null;
  batch_id: string;
  status: JobStatus;
  validation_status: ValidationStatus | null;
  created_at: string;
  started_at: string | null;
  completed_at: string | null;
  model_used: "claude-sonnet-4-6" | "none";
  sources_checked: number;
  pages_read: number;
  programs_found: number;
  programs_changed: number;
  error_message: string | null;
  needs_review_reason: string | null;
  result_summary: string | null;
  batch_policy_id: string;
}

// ── Refresh Diff ──────────────────────────────────────────────────────────────

export interface RenameRecord {
  program_id: string;
  from_name: string;
  to_name: string;
}

export interface FieldChange {
  program_id: string;
  field: string;
  old_value: string;
  new_value: string;
}

export interface RefreshDiff {
  id: string;
  institution_id: string;
  institution_name: string;
  catalog_source_id: string;
  job_id: string;
  diff_date: string;
  previous_read_id: string;
  new_read_id: string;
  previous_hash: string | null;
  new_hash: string | null;
  hash_changed: boolean;
  new_offerings: ProgramOffering[];
  removed_offerings: ProgramOffering[];
  renamed_offerings: RenameRecord[];
  changed_offerings: FieldChange[];
  catalog_year_changed: boolean;
  old_catalog_year: string | null;
  new_catalog_year: string | null;
  source_url_changed: boolean;
  old_source_url: string | null;
  new_source_url: string | null;
  change_status: ChangeStatus;
  validation_status: ValidationStatus;
  approved: boolean;
  reviewed_by: string | null;
  reviewed_at: string | null;
  notes: string | null;
}

// ── Research Agent Execution Config ──────────────────────────────────────────

export interface ResearchAgentExecutionConfig {
  id: string;
  provider: "anthropic";
  default_model: "claude-sonnet-4-6";
  fallback_model: null;
  escalation_model: null;
  escalation_behavior: "mark_needs_review";
  enabled: boolean;
  allowed_actions: string[];
  on_uncertainty: "needs-review";
  on_conflict: "waiting_for_validation";
  on_missing_catalog: "blocked";
  updated_at: string;
}

// ── Research Batch Policy ─────────────────────────────────────────────────────

export interface ResearchBatchPolicy {
  id: string;
  policy_name: string;
  max_batch_size: number;
  max_sources_per_job: number;
  max_catalog_pages_per_job: number;
  max_runtime_minutes: number;
  requires_source_url: boolean;
  on_uncertainty: "needs-review";
  on_conflict: "waiting_for_validation";
  on_missing_catalog: "blocked";
  allow_full_national_run: boolean;
  allow_auto_promote: boolean;
  refresh_frequency_months: number;
  enabled: boolean;
  created_at: string;
  updated_at: string;
}

// ── Pipeline Stage ────────────────────────────────────────────────────────────

export type PipelineExecutor = "script" | "agent" | "founder-approval";

export interface PipelineStage {
  stage_number: number;
  stage_id: string;
  name: string;
  description: string;
  executor: PipelineExecutor;
  executor_note: string;
  requires_approval: boolean;
  auto_promote: boolean;
  status: "not-started" | "ready" | "blocked" | "complete";
  blocked_reason: string | null;
}

// ── Ops Console summary types (read-only views) ───────────────────────────────

export interface CatalogCoverageSummary {
  total_institutions: number;
  fresh: number;
  due_soon: number;
  due: number;
  overdue: number;
  blocked: number;
  not_started: number;
  total_programs: number;
  approved_for_product: number;
}

export interface RefreshQueueSummary {
  queued: number;
  running: number;
  complete: number;
  failed: number;
  waiting_for_validation: number;
  blocked: number;
}

export interface ExtractionJobSummary {
  total: number;
  running: number;
  complete: number;
  failed: number;
  needs_review: number;
}

// ── Stage 3: Catalog URL Discovery ────────────────────────────────────────────
// Status values use hyphens to match CSS badge classes in globals.css.

export type Stage3DiscoveryStatus =
  | "queued"          // URL verified with high confidence — queued for snapshot capture
  | "needs-review"    // discovery uncertain or partial evidence
  | "blocked"         // robots.txt disallows the path
  | "no-candidates"   // all ranked candidates tried and exhausted — no valid catalog source found
  | "not-started";    // no discovery attempted yet

export type Stage3DiscoveryMethod =
  | "existing-checklist"  // unit already had a checklist entry
  | "url-pattern"         // discovered via URL pattern matching
  | "homepage-link"       // discovered via homepage link extraction
  | "sitemap"             // discovered via sitemap
  | "not-attempted";      // no method tried (missing homepage_url)

export type CatalogCandidateSource = "url-pattern" | "homepage-link" | "sitemap";

// Structured record for each candidate URL considered during discovery.
// Preserved in the processed record so the Ops Console can show selection rationale.
export interface CatalogCandidate {
  url: string;
  score: number;
  source: CatalogCandidateSource;
  classifier_accepted: boolean;
  classifier_reason: string;
  classifier_signals: string[];
  classifier_blockers: string[];
  verify_attempted: boolean;
  verify_accepted: boolean;
  verify_signals: string[];
  verify_blockers: string[];
  selected: boolean;
}

export type Stage3Confidence = "high" | "medium" | "low" | "none";

export interface CatalogDiscoveryRunResult {
  unit_id: string;
  institution_name: string;
  state: string;
  homepage_url: string | null;
  catalog_url: string | null;
  status: Stage3DiscoveryStatus;
  discovery_method: Stage3DiscoveryMethod;
  confidence: Stage3Confidence;
  signals: string[];
  blockers: string[];
  notes: string;
  checklist_path: string | null;
  processed_record_path: string | null;
  // Structured candidate list for Ops Console transparency
  candidates: CatalogCandidate[];
  fallback_attempts: number;
}

export interface CatalogDiscoverySummary {
  national_index_count: number;
  active_checklist_count: number;
  queued: number;         // URL verified — queued for snapshot capture
  needs_review: number;   // discovery uncertain
  blocked: number;        // robots.txt blocked
  no_candidates: number;  // all candidates exhausted — no valid source found
  partial: number;        // snapshot taken, extraction pending
  next_institution: {
    unit_id: string;
    institution_name: string;
    state: string;
    homepage_url: string | null;
  } | null;
}
