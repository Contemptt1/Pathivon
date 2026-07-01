#!/usr/bin/env node --experimental-strip-types
// Targeted re-extraction for Alaska Bible College (unit_id: 102580).
// Uses force=true to override "needs-review" checklist status.
// Safe: writes only to PathivonData/research/processed/programs/ and the
// checklist file. Does NOT run the national runner, export product-ready data,
// or mark anything approved_for_product.
// Run: node --experimental-strip-types scripts/reextract-alaska-bible.mjs

import { loadExtractionChecklistEntries, extractFromSnapshot } from "../lib/research/extraction-runner.ts";

const TARGET_UNIT_ID = "102580";

const entries = loadExtractionChecklistEntries();
const entry = entries.find(e => e.unit_id === TARGET_UNIT_ID);

if (!entry) {
  console.error(`Unit ${TARGET_UNIT_ID} not found in checklist.`);
  process.exit(1);
}

console.log(`Re-extracting: ${entry.institution_name} (${entry.unit_id})`);
console.log(`  checklist status : ${entry.status}`);
console.log(`  catalog_url      : ${entry.catalog_url}`);
console.log(`  raw_storage_path : ${entry.raw_storage_path}`);
console.log();

const result = await extractFromSnapshot(entry, true /* force */);

console.log(`Result:`);
console.log(`  status           : ${result.status}`);
console.log(`  extraction_method: ${result.extraction_method}`);
console.log(`  programs_found   : ${result.programs_found}`);
console.log(`  high_confidence  : ${result.high_confidence}`);
console.log(`  medium_confidence: ${result.medium_confidence}`);
console.log(`  needs_review     : ${result.needs_review}`);
console.log(`  output_path      : ${result.output_path}`);
if (result.notes) console.log(`  notes            : ${result.notes}`);

if (result.status === "extracted" || result.programs_found > 0) {
  console.log("\n✓ Extraction succeeded — latest.json has been updated.");
} else {
  console.log("\n✗ Extraction produced no programs.");
  if (result.skip_reason) console.log(`  skip_reason: ${result.skip_reason}`);
  process.exit(1);
}
