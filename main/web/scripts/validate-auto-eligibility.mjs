#!/usr/bin/env node
// Validate that the relaxed verification policy (AUTOMATION_MODE=true) correctly
// accepts records that strict mode would block, without changing hard exclusions.
// Deterministic, no network, no AI.
// Run: node scripts/validate-auto-eligibility.mjs

// ── Mirror the verifyRecord logic for testing ─────────────────────────────────
// This mirrors the relevant gates from program-verification.ts.
// AUTOMATION_MODE = true throughout (all tests run in auto mode).

const AUTOMATION_MODE = true;

function verifyRecordSim({
  name,
  programType,
  degreeLevel,
  sourceUrl,
  evidenceText,
  catalogUrl,
  extractionStatus,
  extractionConfidence,
  missingFields,
  hasWarnings,
  seenKey,
  seenKeys,
}) {
  // Dedup gate
  const isDuplicate = seenKeys.has(seenKey);
  if (!isDuplicate) seenKeys.add(seenKey);
  if (isDuplicate) return "duplicate";

  // Source URL gate
  if (!sourceUrl?.trim()) return "needs-better-source";

  // Extraction confidence gate:
  // In strict mode: needs-review OR low confidence blocks.
  // In automation mode: only low confidence blocks (needs-review alone is
  //   typically set by extractor for unknown credentials, which is acceptable).
  const extractionBlocks = AUTOMATION_MODE
    ? extractionConfidence === "low"
    : extractionStatus === "needs-review" || extractionConfidence === "low";
  if (extractionBlocks) return "needs-human-review";

  // Missing fields gate
  if (missingFields && missingFields.length > 0) return "needs-correction";

  // Degree level / evidence text gate — skipped in automation mode
  const degreeLevelPresent = !!(degreeLevel && degreeLevel !== "unknown");
  const evidenceTextPresent = !!(evidenceText?.trim());
  if (!AUTOMATION_MODE && (!degreeLevelPresent || !evidenceTextPresent)) {
    return "needs-human-review";
  }

  // Name match gate (always active)
  const nameWords = name.toLowerCase().split(/\s+/).filter((w) => w.length > 3);
  const urlLower = (sourceUrl ?? "").toLowerCase();
  const evidenceLower = (evidenceText ?? "").toLowerCase();
  const nameMatchesEvidence =
    nameWords.length === 0 ||
    nameWords.some((w) => urlLower.includes(w) || evidenceLower.includes(w));
  if (!nameMatchesEvidence) return "needs-human-review";

  // Domain match gate (always active)
  let sourceDomainMatchesCatalog = false;
  if (sourceUrl && catalogUrl) {
    try {
      const sh = new URL(sourceUrl).hostname.toLowerCase();
      const ch = new URL(catalogUrl).hostname.toLowerCase();
      sourceDomainMatchesCatalog = sh === ch || sh.endsWith("." + ch) || ch.endsWith("." + sh);
    } catch { /* leave false */ }
  }
  if (!sourceDomainMatchesCatalog) return "needs-human-review";

  // Credential type gate — skipped in automation mode
  const credentialTypePresent = !!(programType && programType !== "other");
  if (!AUTOMATION_MODE && !credentialTypePresent) return "needs-human-review";

  // Institution warning gate — skipped in automation mode
  if (!AUTOMATION_MODE && hasWarnings) return "agent-verified";

  return "accepted-for-approval";
}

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

// Shared base — a "good" record that should always pass
const BASE = {
  name: "Construction Technology",
  programType: "certificate",
  degreeLevel: "certificate",
  sourceUrl: "https://avtec.edu/programs/construction-technology/",
  evidenceText: "Construction Technology program at AVTEC",
  catalogUrl: "https://avtec.edu/admissions/school-catalog/",
  extractionStatus: "draft",
  extractionConfidence: "medium",
  missingFields: [],
  hasWarnings: false,
};

// ── Tests ─────────────────────────────────────────────────────────────────────

console.log("\n── Hard exclusions (always blocked regardless of mode) ──\n");

assert(
  "Duplicate record → duplicate",
  verifyRecordSim({ ...BASE, seenKey: "dup", seenKeys: new Set(["dup"]) }) === "duplicate",
  "Should always be duplicate"
);

assert(
  "No source URL → needs-better-source",
  verifyRecordSim({ ...BASE, sourceUrl: null, seenKey: "a", seenKeys: new Set() }) === "needs-better-source",
  "Should block on missing source URL"
);

assert(
  "Low confidence extraction → needs-human-review (hard gate in both modes)",
  verifyRecordSim({ ...BASE, extractionConfidence: "low", seenKey: "b", seenKeys: new Set() }) === "needs-human-review",
  "Low confidence always blocks"
);

assert(
  "extraction_status needs-review + low confidence → needs-human-review",
  verifyRecordSim({ ...BASE, extractionStatus: "needs-review", extractionConfidence: "low", seenKey: "b2", seenKeys: new Set() }) === "needs-human-review",
  "Low confidence always blocks even with needs-review"
);

assert(
  "extraction_status needs-review + medium confidence → accepted-for-approval (automation mode)",
  verifyRecordSim({ ...BASE, extractionStatus: "needs-review", extractionConfidence: "medium", seenKey: "b3", seenKeys: new Set() }) === "accepted-for-approval",
  "needs-review alone should not block in automation mode (only low confidence does)"
);

assert(
  "Name not in evidence → needs-human-review",
  verifyRecordSim({
    ...BASE,
    name: "Astrophysics Doctorate",
    evidenceText: "Welding and carpentry programs",
    seenKey: "c", seenKeys: new Set(),
  }) === "needs-human-review",
  "Name-match gate always fires"
);

assert(
  "Source domain mismatch → needs-human-review",
  verifyRecordSim({
    ...BASE,
    sourceUrl: "https://other-school.edu/programs/construction/",
    seenKey: "d", seenKeys: new Set(),
  }) === "needs-human-review",
  "Domain-match gate always fires"
);

console.log("\n── Automation mode: gates that are relaxed ──\n");

assert(
  "Unknown degree level → accepted-for-approval (automation mode)",
  verifyRecordSim({
    ...BASE,
    degreeLevel: "unknown",
    seenKey: "e", seenKeys: new Set(),
  }) === "accepted-for-approval",
  "Degree level unknown should not block in automation mode"
);

assert(
  "Missing evidence text → accepted-for-approval (automation mode, name match via URL)",
  verifyRecordSim({
    ...BASE,
    evidenceText: "",
    // name 'construction' is in the URL so name-match passes via URL
    seenKey: "f", seenKeys: new Set(),
  }) === "accepted-for-approval",
  "Missing evidence text should not block in automation mode"
);

assert(
  "program_type 'other' → accepted-for-approval (automation mode)",
  verifyRecordSim({
    ...BASE,
    programType: "other",
    seenKey: "g", seenKeys: new Set(),
  }) === "accepted-for-approval",
  "Unknown program_type should not block in automation mode"
);

assert(
  "Institution has warnings → accepted-for-approval (automation mode)",
  verifyRecordSim({
    ...BASE,
    hasWarnings: true,
    seenKey: "h", seenKeys: new Set(),
  }) === "accepted-for-approval",
  "Institution warnings should not demote in automation mode"
);

assert(
  "Credential-gap record (AVTEC-like): needs-review status + unknown type/level + warnings → accepted-for-approval",
  verifyRecordSim({
    ...BASE,
    extractionStatus: "needs-review",
    extractionConfidence: "medium",
    programType: "other",
    degreeLevel: "unknown",
    hasWarnings: true,
    seenKey: "i", seenKeys: new Set(),
  }) === "accepted-for-approval",
  "AVTEC-like record should auto-promote in automation mode"
);

assert(
  "All relaxed gates at once → accepted-for-approval",
  verifyRecordSim({
    ...BASE,
    programType: "other",
    degreeLevel: "unknown",
    evidenceText: "",
    hasWarnings: true,
    seenKey: "j", seenKeys: new Set(),
  }) === "accepted-for-approval",
  "All relaxed gates combined should not block"
);

console.log("\n── Promotion gate 1 (institution_warning) ──\n");

// Mirror Gate 1: in automation mode, hasWarnings does NOT add a blocker
function gate1Blocked(hasWarnings, automationMode) {
  return hasWarnings && !automationMode;
}

assert("Gate 1 fires in strict mode (hasWarnings=true, AUTOMATION_MODE=false)",
  gate1Blocked(true, false) === true, "");
assert("Gate 1 skipped in automation mode (hasWarnings=true, AUTOMATION_MODE=true)",
  gate1Blocked(true, true) === false, "");
assert("Gate 1 never fires without warnings",
  gate1Blocked(false, false) === false, "");

// ── Results ───────────────────────────────────────────────────────────────────

console.log(`\n── Results: ${passed}/${passed + failed} passed ──\n`);

if (failed > 0) {
  console.error(`${failed} test(s) failed.`);
  process.exit(1);
} else {
  console.log("All tests passed.");
  process.exit(0);
}
