#!/usr/bin/env npx tsx
// Stage 4.5 reprocessing script for Alaska Career College (unit_id: 103501).
//
// What this script does:
//   1. Archives existing processed/reviews/verification/promotion outputs
//   2. Fetches each of the 7 program pages and saves to snapshot programs/ dir
//   3. Runs credential enrichment on the current extraction output
//   4. Writes enriched extraction (new extraction_id; same program_record_ids)
//   5. Deletes stale review file so createOrLoadReviewBatch creates a fresh one
//   6. Re-runs verification → updates review statuses
//   7. Re-runs promotion candidates
//   8. Prints final report
//
// Safety invariants:
//   - Never sets approved_for_product: true
//   - Never writes to the product database
//   - Never calls the Anthropic API
//   - Only processes Alaska Career College — no broad batch
//   - Records without explicit credential evidence stay needs-human-review

import fs from "fs";
import path from "path";
import https from "https";
import http from "http";
import { fileURLToPath } from "url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));

// ── Resolve data paths ────────────────────────────────────────────────────────

const CWD = path.resolve(__dirname, "..");
const DATA_PATH = path.resolve(CWD, "../../../PathivonData");

const PROGRAMS_BASE_DIR  = path.join(DATA_PATH, "research/processed/programs");
const REVIEWS_BASE_DIR   = path.join(DATA_PATH, "research/reviews/programs");
const VERIFICATION_BASE_DIR = path.join(DATA_PATH, "research/verification/programs");
const PROMOTION_BASE_DIR = path.join(DATA_PATH, "research/promotion/programs");

const SLUG = "alaska-career-college";
const UNIT_ID = "103501";

const SNAPSHOT_DIR = path.join(
  DATA_PATH,
  "research/snapshots/institution-catalogs/alaska-career-college/unknown-year"
);
const PROGRAM_PAGES_DIR = path.join(SNAPSHOT_DIR, "programs");
const ARCHIVE_BASE = path.join(DATA_PATH, "research/archive");

// ── Imports ───────────────────────────────────────────────────────────────────

import { enrichExtractionFromSavedPages } from "../lib/research/credential-enrichment.ts";
import { createOrLoadReviewBatch } from "../lib/research/program-review.ts";
import { verifyInstitution } from "../lib/research/program-verification.ts";
import { buildPromotionFile } from "../lib/research/national-runner.ts";
import { atomicWrite } from "../lib/writes.ts";

// ── Helpers ───────────────────────────────────────────────────────────────────

function now() {
  return new Date().toISOString();
}

function pad(n, len = 2) {
  return String(n).padStart(len, "0");
}

function archiveTimestamp() {
  const d = new Date();
  return [
    d.getFullYear(),
    pad(d.getMonth() + 1),
    pad(d.getDate()),
    pad(d.getHours()),
    pad(d.getMinutes()),
    pad(d.getSeconds()),
  ].join("-");
}

function copyDir(src, dest) {
  if (!fs.existsSync(src)) return;
  fs.mkdirSync(dest, { recursive: true });
  for (const entry of fs.readdirSync(src, { withFileTypes: true })) {
    const s = path.join(src, entry.name);
    const d = path.join(dest, entry.name);
    if (entry.isDirectory()) {
      copyDir(s, d);
    } else {
      fs.copyFileSync(s, d);
    }
  }
}

function fetchPage(url, timeoutMs = 15000) {
  return new Promise((resolve, reject) => {
    const proto = url.startsWith("https") ? https : http;
    const req = proto.get(url, { timeout: timeoutMs }, (res) => {
      if (res.statusCode >= 300 && res.statusCode < 400 && res.headers.location) {
        fetchPage(res.headers.location, timeoutMs).then(resolve).catch(reject);
        return;
      }
      if (res.statusCode !== 200) {
        reject(new Error(`HTTP ${res.statusCode} for ${url}`));
        return;
      }
      const chunks = [];
      res.on("data", (c) => chunks.push(c));
      res.on("end", () => resolve(Buffer.concat(chunks).toString("utf-8")));
      res.on("error", reject);
    });
    req.on("timeout", () => {
      req.destroy();
      reject(new Error(`Timeout fetching ${url}`));
    });
    req.on("error", reject);
  });
}

function urlToSlug(url) {
  try {
    const pathname = new URL(url).pathname.replace(/\/$/, "");
    const last = pathname.split("/").pop();
    if (!last) return null;
    return last.replace(/[^a-z0-9-]/g, "-").toLowerCase();
  } catch {
    return null;
  }
}

function readJson(filePath) {
  if (!fs.existsSync(filePath)) return null;
  try {
    return JSON.parse(fs.readFileSync(filePath, "utf-8"));
  } catch (e) {
    console.error(`Failed to parse ${filePath}: ${e.message}`);
    return null;
  }
}

// ── Main ──────────────────────────────────────────────────────────────────────

async function main() {
  console.log("=".repeat(70));
  console.log("Alaska Career College — Credential Enrichment (Stage 4.5)");
  console.log(`Unit ID: ${UNIT_ID}  |  ${now()}`);
  console.log("=".repeat(70));

  // ── Step 1: Archive existing outputs ───────────────────────────────────────
  const ts = archiveTimestamp();
  const archiveDir = path.join(ARCHIVE_BASE, `${ts}-alaska-career-college-pre-enrichment`);

  console.log(`\n[1/8] Archiving existing outputs → ${archiveDir}`);
  for (const [label, baseDir] of [
    ["processed", PROGRAMS_BASE_DIR],
    ["reviews",   REVIEWS_BASE_DIR],
    ["verification", VERIFICATION_BASE_DIR],
    ["promotion", PROMOTION_BASE_DIR],
  ]) {
    const src = path.join(baseDir, SLUG);
    if (fs.existsSync(src)) {
      const dest = path.join(archiveDir, label);
      copyDir(src, dest);
      console.log(`  archived ${label}/`);
    } else {
      console.log(`  no ${label}/ to archive`);
    }
  }

  // ── Step 2: Read current extraction ────────────────────────────────────────
  console.log("\n[2/8] Reading current extraction output");
  const extractionPath = path.join(PROGRAMS_BASE_DIR, SLUG, "latest.json");
  const extraction = readJson(extractionPath);
  if (!extraction) {
    console.error("FATAL: No extraction output found at", extractionPath);
    process.exit(1);
  }
  console.log(`  extraction_id: ${extraction.extraction_metadata.extraction_id}`);
  console.log(`  records: ${extraction.program_records.length}`);

  // ── Step 3: Fetch program pages ────────────────────────────────────────────
  console.log("\n[3/8] Fetching program pages → programs/ in snapshot dir");
  fs.mkdirSync(PROGRAM_PAGES_DIR, { recursive: true });

  const fetchResults = [];
  for (const record of extraction.program_records) {
    const url = record.evidence?.source_url;
    if (!url) {
      console.log(`  SKIP ${record.program_name} — no source_url`);
      fetchResults.push({ name: record.program_name, url: null, ok: false, reason: "no source_url" });
      continue;
    }

    const slug = urlToSlug(url);
    if (!slug) {
      console.log(`  SKIP ${record.program_name} — cannot parse slug from ${url}`);
      fetchResults.push({ name: record.program_name, url, ok: false, reason: "url parse failed" });
      continue;
    }

    const destPath = path.join(PROGRAM_PAGES_DIR, `${slug}.html`);

    // If we already have a saved page, reuse it unless it's empty
    if (fs.existsSync(destPath) && fs.statSync(destPath).size > 500) {
      const size = fs.statSync(destPath).size;
      console.log(`  CACHED ${record.program_name} (${slug}.html, ${size} bytes)`);
      fetchResults.push({ name: record.program_name, url, ok: true, reason: "cached", file: destPath, bytes: size });
      continue;
    }

    try {
      console.log(`  FETCH  ${url}`);
      const html = await fetchPage(url);
      fs.writeFileSync(destPath, html, "utf-8");
      console.log(`    → saved ${path.basename(destPath)} (${html.length} bytes)`);
      fetchResults.push({ name: record.program_name, url, ok: true, reason: "fetched", file: destPath, bytes: html.length });

      // Polite delay between requests
      await new Promise((r) => setTimeout(r, 1500));
    } catch (e) {
      console.error(`  ERROR  ${record.program_name}: ${e.message}`);
      fetchResults.push({ name: record.program_name, url, ok: false, reason: e.message });
    }
  }

  const fetchedCount = fetchResults.filter((r) => r.ok).length;
  console.log(`\n  Fetch summary: ${fetchedCount}/${extraction.program_records.length} pages available`);

  // ── Step 4: Run enrichment ─────────────────────────────────────────────────
  console.log("\n[4/8] Running credential enrichment");
  const enrichmentResult = enrichExtractionFromSavedPages(extraction, SNAPSHOT_DIR);

  console.log(`  enriched_count:  ${enrichmentResult.enriched_count}`);
  console.log(`  unchanged_count: ${enrichmentResult.unchanged_count}`);
  console.log(`  missing_page_count: ${enrichmentResult.missing_page_count}`);
  for (const entry of enrichmentResult.log) {
    const status = entry.enriched ? "✓ ENRICHED" : "  blocked ";
    console.log(`  ${status}  ${entry.program_name}`);
    if (entry.enriched) {
      console.log(`             type: ${entry.original_type} → ${entry.inferred_type}`);
      console.log(`             level: ${entry.original_level} → ${entry.inferred_level}`);
      console.log(`             evidence: ${entry.evidence_text?.slice(0, 100)}…`);
    } else {
      console.log(`             reason: ${entry.reason}`);
    }
  }

  // ── Step 5: Write enriched extraction ─────────────────────────────────────
  console.log("\n[5/8] Writing enriched extraction output");
  const newExtraction = enrichmentResult.extraction;
  const newExtractionId = newExtraction.extraction_metadata.extraction_id;
  await atomicWrite(extractionPath, JSON.stringify(newExtraction, null, 2));
  console.log(`  new extraction_id: ${newExtractionId}`);
  console.log(`  records enriched:  ${enrichmentResult.enriched_count}`);

  // ── Step 6: Reset stale review ────────────────────────────────────────────
  console.log("\n[6/8] Deleting stale review file");
  const reviewPath = path.join(REVIEWS_BASE_DIR, SLUG, "latest.json");
  if (fs.existsSync(reviewPath)) {
    fs.unlinkSync(reviewPath);
    console.log("  deleted reviews/alaska-career-college/latest.json");
  } else {
    console.log("  no stale review found");
  }

  // Create fresh review batch from enriched extraction
  console.log("  creating fresh review batch");
  const { review: reviewBatch } = createOrLoadReviewBatch(SLUG);
  console.log(`  review records: ${reviewBatch.record_reviews.length}`);

  // ── Step 7: Re-run verification ────────────────────────────────────────────
  console.log("\n[7/8] Re-running verification (Stage 5b)");
  const verifyResult = verifyInstitution(SLUG);
  if (verifyResult.status === "failed") {
    console.error("FATAL: Verification failed:", verifyResult.error);
    process.exit(1);
  }
  const vs = verifyResult.verification_summary;
  console.log(`  accepted_for_approval: ${vs?.accepted_for_approval ?? 0}`);
  console.log(`  needs_human_review:    ${vs?.needs_human_review ?? 0}`);
  console.log(`  total:                 ${vs?.total ?? 0}`);

  // ── Step 8: Re-run promotion candidates ───────────────────────────────────
  console.log("\n[8/8] Building promotion candidates (Stage 6)");
  const promotionFile = await buildPromotionFile(SLUG);
  if (!promotionFile) {
    console.error("FATAL: Could not build promotion file");
    process.exit(1);
  }
  const ps = promotionFile.promotion_summary;

  // ── Final report ──────────────────────────────────────────────────────────
  console.log("\n" + "=".repeat(70));
  console.log("FINAL REPORT — Alaska Career College");
  console.log("=".repeat(70));
  console.log(`\nPromotion summary:`);
  console.log(`  eligible_candidates: ${ps.eligible_candidates}`);
  console.log(`  blocked_records:     ${ps.blocked_records}`);
  console.log(`  blocked_by_review:   ${ps.blocked_by_review_status}`);
  console.log(`  blocked_by_verif:    ${ps.blocked_by_verification_status}`);
  console.log(`  blocked_by_warning:  ${ps.blocked_by_warning}`);

  if (promotionFile.records.length > 0) {
    console.log(`\nEligible candidates:`);
    for (const r of promotionFile.records) {
      console.log(`  ✓ ${r.program_name}`);
      console.log(`    type: ${r.program_type}  level: ${r.degree_level}`);
      console.log(`    source: ${r.source_url}`);
    }
  } else {
    console.log(`\nNo eligible candidates.`);
  }

  if (promotionFile.blocked_records.length > 0) {
    console.log(`\nBlocked records:`);
    for (const r of promotionFile.blocked_records) {
      console.log(`  ✗ ${r.program_name}`);
      for (const b of r.blockers) {
        console.log(`    [${b.code}] ${b.reason}`);
      }
    }
  }

  console.log(`\nEnrichment log:`);
  for (const entry of enrichmentResult.log) {
    if (entry.enriched) {
      console.log(`  ✓ ${entry.program_name}: ${entry.inferred_type}/${entry.inferred_level}`);
    } else {
      console.log(`  ✗ ${entry.program_name}: ${entry.reason}`);
    }
  }

  console.log(`\nFiles changed:`);
  console.log(`  ${extractionPath}`);
  console.log(`  ${path.join(REVIEWS_BASE_DIR, SLUG, "latest.json")}`);
  console.log(`  ${path.join(VERIFICATION_BASE_DIR, SLUG, "latest.json")}`);
  console.log(`  ${path.join(PROMOTION_BASE_DIR, SLUG, "latest.json")}`);
  for (const fr of fetchResults.filter((r) => r.ok && r.reason !== "cached")) {
    console.log(`  ${fr.file}`);
  }

  console.log(`\nArchive: ${archiveDir}`);

  console.log(`\nRisks:`);
  if (enrichmentResult.missing_page_count > 0) {
    console.log(`  - ${enrichmentResult.missing_page_count} record(s) had no saved page — credential type unknown`);
  }
  if (enrichmentResult.unchanged_count > 0 && enrichmentResult.enriched_count === 0) {
    console.log(`  - No records enriched — all pages either missing or lacked explicit credential text`);
  }
  const stillBlocked = promotionFile.blocked_records.filter(
    (r) => r.blockers.some((b) => b.code === "review_status")
  );
  if (stillBlocked.length > 0) {
    console.log(`  - ${stillBlocked.length} record(s) still blocked by review_status — may need manual review`);
  }

  const exitCode = ps.eligible_candidates > 0 ? 0 : 1;
  if (exitCode === 0) {
    console.log(`\nSUCCESS: ${ps.eligible_candidates} record(s) ready for founder approval`);
  } else {
    console.log(`\nRESULT: 0 eligible candidates — see blocked_records above for details`);
  }

  console.log("=".repeat(70));
  process.exit(exitCode);
}

main().catch((e) => {
  console.error("\nUncaught error:", e);
  process.exit(1);
});
