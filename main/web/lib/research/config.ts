import type {
  ResearchAgentExecutionConfig,
  ResearchBatchPolicy,
  PipelineStage,
  CatalogCoverageSummary,
  RefreshQueueSummary,
  ExtractionJobSummary,
} from "./types";

// ── Agent execution config (singleton) ───────────────────────────────────────

export const EXECUTION_CONFIG: ResearchAgentExecutionConfig = {
  id: "exec-config-v1",
  provider: "anthropic",
  default_model: "claude-sonnet-4-6",
  fallback_model: null,
  escalation_model: null,
  escalation_behavior: "mark_needs_review",
  enabled: false,
  allowed_actions: [
    "catalog-discovery",
    "catalog-extraction",
    "source-evaluation",
    "evidence-creation",
    "validation-summary",
    "conflict-detection",
    "refresh-diff-review",
    "research-brief",
    "approval-recommendation",
  ],
  on_uncertainty: "needs-review",
  on_conflict: "waiting_for_validation",
  on_missing_catalog: "blocked",
  updated_at: "2026-06-18",
};

// ── Default batch policy ──────────────────────────────────────────────────────

export const DEFAULT_BATCH_POLICY: ResearchBatchPolicy = {
  id: "batch-policy-default",
  policy_name: "default",
  max_batch_size: 10,
  max_sources_per_job: 5,
  max_catalog_pages_per_job: 10,
  max_runtime_minutes: 15,
  requires_source_url: true,
  on_uncertainty: "needs-review",
  on_conflict: "waiting_for_validation",
  on_missing_catalog: "blocked",
  allow_full_national_run: true,
  allow_auto_promote: true,
  refresh_frequency_months: 6,
  enabled: true,
  created_at: "2026-06-18",
  updated_at: "2026-06-24",
};

// True when the pipeline should run end-to-end without human review gates.
// When true:
//   - verifyRecord treats credential-gap and institution-warning records as accepted-for-approval
//   - The promotion warning gate (Gate 1) is bypassed
//   - Stages 7+8 (approve → export → ingest) run automatically after Stage 6
//   - national-sweep.ts processes the full institution index
export const AUTOMATION_MODE: boolean = DEFAULT_BATCH_POLICY.allow_auto_promote;

// ── Pipeline stages ───────────────────────────────────────────────────────────

export const PIPELINE_STAGES: PipelineStage[] = [
  {
    stage_number: 1,
    stage_id: "institution-inventory",
    name: "Institution Inventory",
    description:
      "Build the base list of U.S. postsecondary institutions from IPEDS and College Scorecard. Includes UNITID, OPEID, name, state, type.",
    executor: "script",
    executor_note: "Python script downloads and parses official federal datasets. No agent needed.",
    requires_approval: false,
    auto_promote: false,
    status: "ready",
    blocked_reason: null,
  },
  {
    stage_number: 2,
    stage_id: "federal-program-data",
    name: "Known Federal Program Data",
    description:
      "Pull IPEDS completions data and College Scorecard field-of-study data to seed known CIP codes and program families per institution.",
    executor: "script",
    executor_note: "Python script parses IPEDS completions CSV. CIP taxonomy crosswalk applied deterministically.",
    requires_approval: false,
    auto_promote: false,
    status: "ready",
    blocked_reason: null,
  },
  {
    stage_number: 3,
    stage_id: "catalog-discovery",
    name: "Official Catalog Discovery",
    description:
      "Find the official catalog URL for each institution. Script checks known patterns first; agent used only when deterministic discovery fails.",
    executor: "script",
    executor_note:
      "Deterministic URL pattern matching + robots.txt + HTTP verification. No AI calls. Agent fallback requires provider setup (not yet enabled).",
    requires_approval: false,
    auto_promote: false,
    status: "ready",
    blocked_reason: null,
  },
  {
    stage_number: 4,
    stage_id: "catalog-extraction",
    name: "Catalog Extraction",
    description:
      "Extract programs, types, degree levels, and CIP codes from saved catalog snapshots. Deterministic URL-pattern parsing — no AI API required for initial extraction.",
    executor: "script",
    executor_note:
      "Deterministic sitemap URL-pattern parser + HTML link scan fallback. No AI calls. Output is draft only. Uncertain records marked needs-review.",
    requires_approval: false,
    auto_promote: false,
    status: "ready",
    blocked_reason: null,
  },
  {
    stage_number: 5,
    stage_id: "six-month-refresh",
    name: "Six-Month Refresh",
    description:
      "Re-read catalogs due for the 6-month refresh cycle. Computes content hash, compares to previous snapshot, writes refresh diff.",
    executor: "script",
    executor_note: "Hash comparison is deterministic. Agent called only when changed content needs re-extraction.",
    requires_approval: false,
    auto_promote: false,
    status: "not-started",
    blocked_reason: "Not started — no initial catalog reads exist yet.",
  },
  {
    stage_number: 6,
    stage_id: "validation",
    name: "Deterministic Verification",
    description:
      "Applies deterministic quality gates to extracted program records: duplicate detection, source URL present, name matches evidence, domain matches catalog. Records passing all gates are accepted automatically.",
    executor: "script",
    executor_note: "Fully deterministic — no AI. Credential type and degree level are informational only; unknown values do not block records when AUTOMATION_MODE is on.",
    requires_approval: false,
    auto_promote: true,
    status: "ready",
    blocked_reason: null,
  },
  {
    stage_number: 7,
    stage_id: "approval-promotion",
    name: "Auto Approval & Export",
    description:
      "Approved records are automatically exported with approved_for_product: true. No founder action required. Each institution produces a signed approval record and a local export file.",
    executor: "script",
    executor_note: "Automated when AUTOMATION_MODE is on. Override reason is set to 'Automated promotion — deterministic checks passed'. No product database writes at this stage.",
    requires_approval: false,
    auto_promote: true,
    status: "ready",
    blocked_reason: null,
  },
  {
    stage_number: 8,
    stage_id: "product-dataset-ingestion",
    name: "Product Dataset Ingestion",
    description:
      "Reads approved Stage 7 export files and converts them into product-ready local dataset files under PathivonData/product/programs/. Output is labeled not_yet_in_product_app: true. No production database writes occur.",
    executor: "script",
    executor_note: "Automated when AUTOMATION_MODE is on. All validation gates still enforced before writing. Output is local only — a future integration step loads data into the product app.",
    requires_approval: false,
    auto_promote: true,
    status: "ready",
    blocked_reason: null,
  },
];

// ── Source priority order ─────────────────────────────────────────────────────

export const SOURCE_PRIORITY = [
  { rank: 1, source_id: "ipeds", name: "IPEDS / NCES", note: "Primary authority on U.S. postsecondary institutions" },
  { rank: 2, source_id: "college-scorecard", name: "College Scorecard", note: "Field-of-study earnings and program data" },
  { rank: 3, source_id: "cip-taxonomy", name: "CIP Taxonomy", note: "Official classification of instructional programs" },
  { rank: 4, source_id: "official-catalog", name: "Official Institution Catalog", note: "Institution-published academic catalog" },
  { rank: 5, source_id: "official-department", name: "Academic Department / Registrar", note: "Official program pages and registrar listings" },
] as const;

// ── Forbidden source types ────────────────────────────────────────────────────

export const FORBIDDEN_SOURCES = [
  "Random blogs or SEO pages",
  "AI-generated summaries",
  "Student review sites (Niche, RateMyProfessors)",
  "University marketing pages (for factual program lists)",
  "Social media",
  "Any source that disallows crawling (robots.txt)",
  "Paywalled content",
  "Private student data",
] as const;

// ── Forbidden agent actions ───────────────────────────────────────────────────

export const FORBIDDEN_AGENT_ACTIONS = [
  // AI agents must never guess or fabricate — deterministic automation is different
  "Infer a credential type or degree level without source evidence (AI agents only — deterministic enrichment is allowed)",
  "Guess when uncertain — must mark needs-review instead",
  // Automation via national-sweep.ts IS allowed; AI-driven mass-scraping is not
  "Use an AI agent to run the full national scrape autonomously",
  "Run the six-month refresh without approval",
  "Bypass robots.txt",
  "Log into any site",
  "Connect paid providers without approval",
  "Use Opus, Gemini, or OpenAI (not configured)",
] as const;

// ── Empty summary states ──────────────────────────────────────────────────────

export const EMPTY_COVERAGE_SUMMARY: CatalogCoverageSummary = {
  total_institutions: 0,
  fresh: 0,
  due_soon: 0,
  due: 0,
  overdue: 0,
  blocked: 0,
  not_started: 0,
  total_programs: 0,
  approved_for_product: 0,
};

export const EMPTY_QUEUE_SUMMARY: RefreshQueueSummary = {
  queued: 0,
  running: 0,
  complete: 0,
  failed: 0,
  waiting_for_validation: 0,
  blocked: 0,
};

export const EMPTY_JOB_SUMMARY: ExtractionJobSummary = {
  total: 0,
  running: 0,
  complete: 0,
  failed: 0,
  needs_review: 0,
};

// ── Display labels ────────────────────────────────────────────────────────────

export const REFRESH_STATUS_LABELS: Record<string, string> = {
  fresh: "Fresh",
  "due-soon": "Due Soon",
  due: "Due",
  overdue: "Overdue",
  blocked: "Blocked",
  "refresh-in-progress": "In Progress",
  "refresh-complete": "Complete",
  "not-started": "Not Started",
};

export const JOB_STATUS_LABELS: Record<string, string> = {
  queued: "Queued",
  running: "Running",
  complete: "Complete",
  failed: "Failed",
  waiting_for_validation: "Waiting Review",
  blocked_missing_integration: "Blocked",
  paused: "Paused",
  cancelled: "Cancelled",
};

export const PROGRAM_TYPE_LABELS: Record<string, string> = {
  major: "Major",
  minor: "Minor",
  certificate: "Certificate",
  certification: "Certification",
  concentration: "Concentration",
  track: "Track",
  degree: "Degree",
  other: "Other",
};
