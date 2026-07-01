#!/usr/bin/env node --experimental-strip-types
// Regression tests for credential enrichment (Stage 4.5).
// Runs without a network connection — uses inline HTML fixtures.
//
// Tests:
//   1. AAS detection in page title
//   2. Certificate detected in heading
//   3. Certificate-in pattern in body
//   4. Diploma detected in body
//   5. No evidence → returns null
//   6. Degree detected (Associate of Applied Science)
//   7. Standalone "Certificate" in body requires program name proximity
//   8. enrichExtractionFromSavedPages skips already-known records
//   9. enrichExtractionFromSavedPages handles missing page (missing_page_count)
//  10. Alaska Bible–style records (no saved pages) are unaffected
//  11. Evidence text contains the matched snippet

import assert from "assert/strict";
import fs from "fs";
import path from "path";
import os from "os";
import { fileURLToPath } from "url";
import crypto from "crypto";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const libPath = path.resolve(__dirname, "..");

import { inferCredentialFromPageText, enrichExtractionFromSavedPages } from "../lib/research/credential-enrichment.ts";

// ── Fixture helpers ───────────────────────────────────────────────────────────

function page(titleText, headings = [], bodyText = "") {
  const h = headings.map((t) => `<h2>${t}</h2>`).join("\n");
  return `<html><head><title>${titleText}</title></head><body>${h}\n<p>${bodyText}</p></body></html>`;
}

function blankPage() {
  return page("Alaska Career College", [], "Welcome to our vocational school.");
}

// ── Minimal extraction stub ───────────────────────────────────────────────────

function makeRecord(id, name, sourceUrl, type = "other", level = "unknown") {
  return {
    id,
    program_name: name,
    program_type: type,
    degree_level: level,
    department: name,
    college: "Programs",
    evidence: {
      snapshot_path: "alaska-career-college/unknown-year",
      source_url: sourceUrl,
      evidence_text: `URL found in homepage.html: ${new URL(sourceUrl).pathname}`,
      evidence_file: "homepage.html",
    },
    extraction_confidence: "medium",
    extraction_status: "needs-review",
    missing_fields: [],
    notes: "Program classification needs review from full catalog page content",
  };
}

function makeExtraction(records) {
  return {
    extraction_metadata: {
      extraction_id: crypto.randomUUID(),
      extracted_at: new Date().toISOString(),
      extractor_version: "1.0.0",
      extraction_method: "html-link-scan",
      snapshot_content_hash: "abc123",
      forced: false,
    },
    institution_metadata: {
      institution_name: "Alaska Career College",
      unit_id: "103501",
      checklist_filename: "103501.md",
      catalog_url: "https://www.alaskacareercollege.edu/programs",
      catalog_year: null,
      catalog_year_from_html: null,
    },
    source_snapshot: {
      snapshot_path: "alaska-career-college/unknown-year",
      snapshot_dir: "",
      files_used: ["homepage.html"],
      sitemap_url_count: null,
      homepage_html_bytes: null,
    },
    program_records: records,
    warnings: [],
    missing_fields: [],
    extraction_statistics: {
      total_programs: records.length,
      by_type: {},
      by_level: {},
      high_confidence: 0,
      medium_confidence: records.length,
      low_confidence: 0,
      needs_review: records.length,
      draft: 0,
    },
  };
}

// ── Tests ─────────────────────────────────────────────────────────────────────

let passed = 0;
let failed = 0;

function test(name, fn) {
  try {
    fn();
    console.log(`  PASS  ${name}`);
    passed++;
  } catch (e) {
    console.error(`  FAIL  ${name}`);
    console.error(`        ${e.message}`);
    failed++;
  }
}

// ── Unit tests: inferCredentialFromPageText ────────────────────────────────────

console.log("\n── inferCredentialFromPageText ──────────────────────────────────────\n");

test("1. AAS in title → degree/undergraduate", () => {
  const html = page("Business Technology Specialist - AAS | Alaska Career College");
  const r = inferCredentialFromPageText(html, "Business Technology Specialist");
  assert.ok(r !== null, "should infer credential");
  assert.equal(r.program_type, "degree");
  assert.equal(r.degree_level, "undergraduate");
  assert.match(r.evidence_text, /AAS/);
});

test("2. Certificate in heading → certificate/certificate", () => {
  const html = page(
    "Medical Assistant | Alaska Career College",
    ["Medical Assistant Certificate Program"]
  );
  const r = inferCredentialFromPageText(html, "Medical Assistant");
  assert.ok(r !== null, "should infer credential");
  assert.equal(r.program_type, "certificate");
  assert.equal(r.degree_level, "certificate");
  assert.equal(r.evidence_source, "heading");
});

test("3. 'Certificate in X' in body text → certificate/certificate", () => {
  const html = page(
    "Phlebotomy Technician | Alaska Career College",
    [],
    "Graduate with a Certificate in Phlebotomy upon completion of this Phlebotomy Technician program."
  );
  const r = inferCredentialFromPageText(html, "Phlebotomy Technician");
  assert.ok(r !== null, "should infer credential from body");
  assert.equal(r.program_type, "certificate");
  assert.equal(r.degree_level, "certificate");
});

test("4. Diploma pattern in body → certificate/certificate", () => {
  const html = page(
    "Insurance Coding Program",
    [],
    "Complete a Diploma in Insurance Coding And Billing and launch your career."
  );
  const r = inferCredentialFromPageText(html, "Insurance Coding And Billing");
  assert.ok(r !== null, "should detect diploma");
  assert.equal(r.program_type, "certificate");
  assert.equal(r.degree_level, "certificate");
});

test("5. Generic body with no credential evidence → null", () => {
  const html = page(
    "Therapeutic Massage | Alaska Career College",
    [],
    "Learn techniques from industry professionals. Classes start every quarter."
  );
  const r = inferCredentialFromPageText(html, "Therapeutic Massage");
  assert.equal(r, null, "should return null when no evidence found");
});

test("6. Associate of Applied Science in title → degree/undergraduate", () => {
  const html = page("Associate of Applied Science in Business Technology | ACC");
  const r = inferCredentialFromPageText(html, "Business Technology");
  assert.ok(r !== null, "should detect AAS degree");
  assert.equal(r.program_type, "degree");
  assert.equal(r.degree_level, "undergraduate");
  assert.match(r.matched_label, /Associate/);
});

test("7. Generic body with career-outcome text but no credential keyword → null", () => {
  // A page that talks about careers but never names a credential type.
  // Standalone "Certificate" and "Diploma" are excluded from body search.
  const html = page(
    "Therapeutic Massage | Alaska Career College",
    ["Therapeutic Massage Program"],
    "Prepares students for careers as licensed massage therapists. Hands-on training with experienced faculty."
  );
  const r = inferCredentialFromPageText(html, "Therapeutic Massage");
  assert.equal(r, null, "generic career-outcome text with no credential keyword should return null");
});

test("8. Standalone 'Certificate' near program name in body — should match", () => {
  const html = page(
    "Phlebotomy Technician Program",
    [],
    "Upon completing the Phlebotomy Technician program you will earn a Certificate recognized statewide."
  );
  const r = inferCredentialFromPageText(html, "Phlebotomy Technician");
  // "Phlebotomy" and "Technician" are within 300 chars of "Certificate" → should match
  assert.ok(r !== null, "Certificate near program name should match");
  assert.equal(r.program_type, "certificate");
});

test("9. Evidence text contains matched context snippet", () => {
  const html = page("Business Accounting AAS | ACC");
  const r = inferCredentialFromPageText(html, "Business Accounting");
  assert.ok(r !== null);
  assert.ok(r.evidence_text.includes("AAS"), "evidence text should include the matched term");
});

test("10. 'doctor offices' in meta description must NOT match Doctoral Degree pattern", () => {
  // Regression: /Doctor(?:ate|al)?\s+of/i was matching "doctor offices" as "doctor of..."
  const html = `<html><head>
    <meta name="description" content="This program will provide graduates with the skills and certifications needed for a career in the medical field — hospitals, doctor offices, and more.">
  </head><body><h1>Medical Assistant Specialist</h1></body></html>`;
  const r = inferCredentialFromPageText(html, "Medical Assistant");
  assert.equal(r, null, "'doctor offices' in meta must not match doctoral pattern");
});

test("10b. Occupational Certificate in title → certificate/certificate", () => {
  const html = page("Human Resources Occupational Certificate | ACC");
  const r = inferCredentialFromPageText(html, "Human Resources");
  assert.ok(r !== null, "should detect occupational certificate");
  assert.equal(r.program_type, "certificate");
  assert.equal(r.degree_level, "certificate");
});

// ── Integration tests: enrichExtractionFromSavedPages ─────────────────────────

console.log("\n── enrichExtractionFromSavedPages ───────────────────────────────────\n");

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "credential-enrich-test-"));
const programsDir = path.join(tmpDir, "programs");
fs.mkdirSync(programsDir, { recursive: true });

// Helper: write a program page to tmpDir/programs/{slug}.html
function writePage(slug, html) {
  fs.writeFileSync(path.join(programsDir, `${slug}.html`), html, "utf-8");
}

test("11. Already-known record (type=certificate, level=certificate) is skipped", () => {
  const record = makeRecord(
    crypto.randomUUID(),
    "Welding Tech",
    "https://example.edu/programs/welding-tech",
    "certificate",
    "certificate"
  );
  writePage("welding-tech", page("Welding Tech Certificate", ["Welding Certificate Program"]));

  const extraction = { ...makeExtraction([record]), source_snapshot: { ...makeExtraction([record]).source_snapshot, snapshot_dir: tmpDir } };
  const result = enrichExtractionFromSavedPages(extraction, tmpDir);

  assert.equal(result.enriched_count, 0);
  assert.equal(result.unchanged_count, 1);
  const log = result.log[0];
  assert.equal(log.enriched, false);
  assert.match(log.reason, /skipped/);
});

test("12. Record with saved page and explicit evidence → enriched", () => {
  const record = makeRecord(
    crypto.randomUUID(),
    "Medical Assistant",
    "https://example.edu/programs/medical-assistant"
  );
  writePage("medical-assistant", page("Medical Assistant Certificate | Example College", ["Medical Assistant Certificate Program"]));

  const extraction = { ...makeExtraction([record]), source_snapshot: { ...makeExtraction([record]).source_snapshot, snapshot_dir: tmpDir } };
  const result = enrichExtractionFromSavedPages(extraction, tmpDir);

  assert.equal(result.enriched_count, 1);
  const enrichedRecord = result.extraction.program_records[0];
  assert.equal(enrichedRecord.program_type, "certificate");
  assert.equal(enrichedRecord.degree_level, "certificate");
  assert.equal(enrichedRecord.extraction_status, "draft");
  assert.ok(enrichedRecord.evidence.evidence_text.includes("Certificate"));
  // ID must be preserved
  assert.equal(enrichedRecord.id, record.id);
});

test("13. Record with saved page but no credential evidence → stays needs-review", () => {
  const record = makeRecord(
    crypto.randomUUID(),
    "Therapeutic Massage",
    "https://example.edu/programs/therapeutic-massage"
  );
  writePage("therapeutic-massage", blankPage());

  const extraction = { ...makeExtraction([record]), source_snapshot: { ...makeExtraction([record]).source_snapshot, snapshot_dir: tmpDir } };
  const result = enrichExtractionFromSavedPages(extraction, tmpDir);

  assert.equal(result.enriched_count, 0);
  assert.equal(result.unchanged_count, 1);
  const enrichedRecord = result.extraction.program_records[0];
  assert.equal(enrichedRecord.extraction_status, "needs-review");
  assert.equal(enrichedRecord.program_type, "other");
});

test("14. Record with missing saved page → missing_page_count increments", () => {
  const record = makeRecord(
    crypto.randomUUID(),
    "Business Human Resources",
    "https://example.edu/programs/business-human-resources"
  );
  // Do NOT write programs/business-human-resources.html

  const extraction = { ...makeExtraction([record]), source_snapshot: { ...makeExtraction([record]).source_snapshot, snapshot_dir: tmpDir } };
  const result = enrichExtractionFromSavedPages(extraction, tmpDir);

  assert.equal(result.missing_page_count, 1);
  assert.equal(result.enriched_count, 0);
  const log = result.log[0];
  assert.equal(log.enriched, false);
  assert.match(log.reason, /No saved program page/);
});

test("15. New extraction_id is generated after enrichment", () => {
  const record = makeRecord(
    crypto.randomUUID(),
    "Phlebotomy Technician",
    "https://example.edu/programs/phlebotomy-technician"
  );
  writePage("phlebotomy-technician", page("Phlebotomy Technician Certificate | College"));

  const originalExtractionId = crypto.randomUUID();
  const extraction = makeExtraction([record]);
  extraction.extraction_metadata.extraction_id = originalExtractionId;
  extraction.source_snapshot.snapshot_dir = tmpDir;

  const result = enrichExtractionFromSavedPages(extraction, tmpDir);

  assert.equal(result.enriched_count, 1);
  assert.notEqual(
    result.extraction.extraction_metadata.extraction_id,
    originalExtractionId,
    "enriched extraction must have a new extraction_id"
  );
});

test("16. Multiple records — mixed enriched and blocked", () => {
  const r1 = makeRecord(crypto.randomUUID(), "Business Technology Specialist", "https://example.edu/programs/business-technology-specialist");
  const r2 = makeRecord(crypto.randomUUID(), "Insurance Coding", "https://example.edu/programs/insurance-coding");

  writePage("business-technology-specialist", page("Business Technology Specialist AAS | College"));
  // No page for insurance-coding

  const extraction = makeExtraction([r1, r2]);
  extraction.source_snapshot.snapshot_dir = tmpDir;

  const result = enrichExtractionFromSavedPages(extraction, tmpDir);

  assert.equal(result.enriched_count, 1);
  assert.equal(result.missing_page_count, 1);

  const enriched = result.extraction.program_records.find((r) => r.id === r1.id);
  const blocked = result.extraction.program_records.find((r) => r.id === r2.id);

  assert.equal(enriched.extraction_status, "draft");
  assert.equal(enriched.degree_level, "undergraduate");
  assert.equal(blocked.extraction_status, "needs-review");
  assert.equal(blocked.degree_level, "unknown");
});

// ── Cleanup ───────────────────────────────────────────────────────────────────

fs.rmSync(tmpDir, { recursive: true, force: true });

// ── Summary ───────────────────────────────────────────────────────────────────

console.log("\n" + "=".repeat(60));
console.log(`Results: ${passed} passed, ${failed} failed`);
console.log("=".repeat(60));

if (failed > 0) {
  process.exit(1);
} else {
  console.log("All tests passed.");
  process.exit(0);
}
