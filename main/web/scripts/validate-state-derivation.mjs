#!/usr/bin/env node
// Validate pipeline state derivation rules — deterministic, no network, no AI.
// Tests checklist status transitions, ExtractionMethod values, and final-state logic.
// Run: node scripts/validate-state-derivation.mjs
// Exit code 0 = all passed, 1 = failures.

// ── Pure state-derivation logic (mirrors extraction-runner.ts and national-runner.ts) ──

function deriveExtractionStatus(programsFound) {
  return programsFound > 0 ? "extracted-draft" : "extraction-needs-review";
}

// Mirrors derivePipelineFinalState() in national-runner.ts.
// summary: { eligible_candidates, blocked_records, blocked_by_credential_evidence }
// Note: product_ready is the post-Stage-6 auto-promotion state and is set
// directly after a successful approve→export→ingest chain; it never comes
// from derivePipelineFinalState itself.
function deriveNationalFinalState(summary) {
  if (summary.eligible_candidates > 0) return "promotion_candidate_ready";
  if (summary.blocked_records > 0 && summary.blocked_by_credential_evidence > 0)
    return "credential_evidence_needed";
  return "no_candidates";
}

function isEligibleForExtraction(status) {
  return status === "partial";
}

function isEligibleForReExtraction(status) {
  const forceStatuses = new Set(["partial", "extracted-draft", "extraction-needs-review", "needs-review"]);
  return forceStatuses.has(status);
}

// Valid extraction methods introduced in extractor v1.1+
const VALID_EXTRACTION_METHODS = new Set([
  "sitemap-url-pattern",
  "html-link-scan",
  "visible-text-scan",
  "wix-page-structure",
  "none",
]);

// ── Helpers ───────────────────────────────────────────────────────────────────

let passed = 0;
let failed = 0;

function assert(label, condition, detail) {
  if (condition) {
    passed++;
    console.log(`  ✓  ${label}`);
  } else {
    failed++;
    console.log(`  ✗  ${label}`);
    if (detail) console.log(`     ${detail}`);
  }
}

// ── Tests ─────────────────────────────────────────────────────────────────────

console.log("\n── Extraction checklist status after extraction ──\n");

assert(
  "Programs found > 0 → status = extracted-draft",
  deriveExtractionStatus(5) === "extracted-draft",
  `Got: ${deriveExtractionStatus(5)}`
);
assert(
  "Programs found = 0 → status = extraction-needs-review",
  deriveExtractionStatus(0) === "extraction-needs-review",
  `Got: ${deriveExtractionStatus(0)}`
);
assert(
  "Programs found = 1 → status = extracted-draft (boundary)",
  deriveExtractionStatus(1) === "extracted-draft",
  `Got: ${deriveExtractionStatus(1)}`
);

console.log("\n── National runner final state derivation ──\n");

assert(
  "eligible_candidates > 0 → promotion_candidate_ready",
  deriveNationalFinalState({ eligible_candidates: 3, blocked_records: 0, blocked_by_credential_evidence: 0 }) === "promotion_candidate_ready",
  `Got: ${deriveNationalFinalState({ eligible_candidates: 3, blocked_records: 0, blocked_by_credential_evidence: 0 })}`
);
assert(
  "eligible_candidates = 1 → promotion_candidate_ready (boundary)",
  deriveNationalFinalState({ eligible_candidates: 1, blocked_records: 2, blocked_by_credential_evidence: 2 }) === "promotion_candidate_ready",
  `Got: ${deriveNationalFinalState({ eligible_candidates: 1, blocked_records: 2, blocked_by_credential_evidence: 2 })}`
);
assert(
  "eligible=0 + blocked_by_credential_evidence > 0 → credential_evidence_needed",
  deriveNationalFinalState({ eligible_candidates: 0, blocked_records: 9, blocked_by_credential_evidence: 9 }) === "credential_evidence_needed",
  `Got: ${deriveNationalFinalState({ eligible_candidates: 0, blocked_records: 9, blocked_by_credential_evidence: 9 })}`
);
assert(
  "eligible=0 + partial credential gap → credential_evidence_needed",
  deriveNationalFinalState({ eligible_candidates: 0, blocked_records: 5, blocked_by_credential_evidence: 3 }) === "credential_evidence_needed",
  `Got: ${deriveNationalFinalState({ eligible_candidates: 0, blocked_records: 5, blocked_by_credential_evidence: 3 })}`
);
assert(
  "eligible=0 + blocked_records=0 + credential_evidence=0 → no_candidates (true zero)",
  deriveNationalFinalState({ eligible_candidates: 0, blocked_records: 0, blocked_by_credential_evidence: 0 }) === "no_candidates",
  `Got: ${deriveNationalFinalState({ eligible_candidates: 0, blocked_records: 0, blocked_by_credential_evidence: 0 })}`
);
assert(
  "eligible=0 + blocked_records=5 + credential_evidence=0 → no_candidates (other blockers)",
  deriveNationalFinalState({ eligible_candidates: 0, blocked_records: 5, blocked_by_credential_evidence: 0 }) === "no_candidates",
  `Got: ${deriveNationalFinalState({ eligible_candidates: 0, blocked_records: 5, blocked_by_credential_evidence: 0 })}`
);
assert(
  "AVTEC-like: eligible=0, blocked=9, credential_evidence=9 → credential_evidence_needed",
  deriveNationalFinalState({ eligible_candidates: 0, blocked_records: 9, blocked_by_credential_evidence: 9 }) === "credential_evidence_needed",
  "AVTEC regression failed"
);

// product_ready is a terminal state set after auto-approve + export + ingest succeeds.
// It is NOT a derivePipelineFinalState outcome — it overrides promotion_candidate_ready.
// These tests verify the valid-state set and the skip logic in the sweep.

const TERMINAL_STATES = new Set(["product_ready", "promotion_candidate_ready"]);
const RETRYABLE_STATES = new Set([
  "discovery_blocked", "snapshot_skipped", "snapshot_failed",
  "extraction_skipped", "extraction_failed", "review_failed",
  "verification_failed", "promotion_candidates_failed",
  "no_candidates", "credential_evidence_needed",
]);

console.log("\n── Sweep terminal/retryable state sets ──\n");

assert("product_ready is terminal (sweep skips it)", TERMINAL_STATES.has("product_ready"), "");
assert("promotion_candidate_ready is terminal (sweep skips it)", TERMINAL_STATES.has("promotion_candidate_ready"), "");
assert("not_started is not terminal (sweep processes it)", !TERMINAL_STATES.has("not_started"), "");
assert("no_candidates is retryable", RETRYABLE_STATES.has("no_candidates"), "");
assert("credential_evidence_needed is retryable", RETRYABLE_STATES.has("credential_evidence_needed"), "");
assert("product_ready is NOT retryable", !RETRYABLE_STATES.has("product_ready"), "");

console.log("\n── Extraction eligibility by status ──\n");

const normalEligible = ["partial"];
const normalIneligible = [
  "extracted-draft", "extraction-needs-review", "queued",
  "needs-review", "blocked", "unknown",
];
const forceEligible = ["partial", "extracted-draft", "extraction-needs-review", "needs-review"];
const forceIneligible = ["queued", "blocked", "unknown"];

for (const s of normalEligible) {
  assert(
    `Normal run: status "${s}" is eligible`,
    isEligibleForExtraction(s),
    `Expected eligible`
  );
}
for (const s of normalIneligible) {
  assert(
    `Normal run: status "${s}" is ineligible`,
    !isEligibleForExtraction(s),
    `Expected ineligible`
  );
}
for (const s of forceEligible) {
  assert(
    `Force run: status "${s}" is eligible`,
    isEligibleForReExtraction(s),
    `Expected eligible`
  );
}
for (const s of forceIneligible) {
  assert(
    `Force run: status "${s}" is ineligible`,
    !isEligibleForReExtraction(s),
    `Expected ineligible`
  );
}

console.log("\n── Extraction method values ──\n");

const methodsToValidate = [
  "sitemap-url-pattern",
  "html-link-scan",
  "visible-text-scan",
  "wix-page-structure",
  "none",
];
for (const m of methodsToValidate) {
  assert(
    `ExtractionMethod "${m}" is a valid value`,
    VALID_EXTRACTION_METHODS.has(m),
    `Not in valid set`
  );
}

// Legacy method that should no longer be written
const legacyMethods = ["snapshot-scan-no-programs"];
for (const m of legacyMethods) {
  assert(
    `Legacy method "${m}" is NOT a valid current ExtractionMethod`,
    !VALID_EXTRACTION_METHODS.has(m),
    `Unexpectedly found in valid set`
  );
}

// ── Results ───────────────────────────────────────────────────────────────────

console.log(`\n── Results: ${passed}/${passed + failed} passed ──\n`);

if (failed > 0) {
  console.error(`${failed} test(s) failed.`);
  process.exit(1);
} else {
  console.log("All tests passed.");
  process.exit(0);
}
