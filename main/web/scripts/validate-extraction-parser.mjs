#!/usr/bin/env node
// Validate lib/program-extraction.ts — deterministic, no network, no AI.
// Tests inferCatalogYearFromHtml, extractVisibleText, extractProgramsFromText,
// and extractProgramsFromWixStructure.
// Run: node scripts/validate-extraction-parser.mjs
// Exit code 0 = all passed, 1 = failures.

import { createRequire } from "module";
import path from "path";
import { fileURLToPath } from "url";
import fs from "fs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));

let extractVisibleText;
let inferCatalogYearFromHtml;
let extractProgramsFromText;
let extractProgramsFromWixStructure;

try {
  const require = createRequire(import.meta.url);
  try { require("ts-node/register"); } catch { /* ts-node may be absent */ }
  const modPath = path.resolve(__dirname, "../lib/program-extraction.ts");
  const mod = require(modPath);
  extractVisibleText = mod.extractVisibleText;
  inferCatalogYearFromHtml = mod.inferCatalogYearFromHtml;
  extractProgramsFromText = mod.extractProgramsFromText;
  extractProgramsFromWixStructure = mod.extractProgramsFromWixStructure;
} catch (e) {
  console.error("Failed to load lib/program-extraction.ts:", e.message);
  console.error("Install ts-node: npm install -g ts-node");
  process.exit(1);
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

const SNAP = "test-snapshot/unknown-year";
const URL_BASE = "https://www.example.edu/programs";

// ── 1. extractVisibleText ─────────────────────────────────────────────────────

console.log("\n── extractVisibleText ──\n");

{
  const input = `<html><head><style>@font-face{font-family:X;unicode-range:U+2013-2014;}</style></head><body><p>Hello World</p></body></html>`;
  const result = extractVisibleText(input);
  assert(
    "CSS unicode ranges are stripped",
    !result.includes("U+2013"),
    `Got: ${result}`
  );
  assert(
    "Visible body text is preserved",
    result.includes("Hello World"),
    `Got: ${result}`
  );
}

{
  const input = `<html><head><script>var x = "program";</script></head><body><p>Real content</p></body></html>`;
  const result = extractVisibleText(input);
  assert(
    "Script block content is stripped",
    !result.includes("var x"),
    `Got: ${result}`
  );
  assert(
    "Visible content outside scripts is preserved",
    result.includes("Real content"),
    `Got: ${result}`
  );
}

{
  const input = `<html><body><svg xmlns="..."><path d="M1 2"/></svg><p>Text</p></body></html>`;
  const result = extractVisibleText(input);
  assert(
    "SVG content is stripped",
    !result.includes("M1 2"),
    `Got: ${result}`
  );
}

// ── 2. inferCatalogYearFromHtml ───────────────────────────────────────────────

console.log("\n── inferCatalogYearFromHtml ──\n");

{
  // CSS unicode range U+2013-2014 must NOT produce a catalog year
  const cssOnlyHtml = `<html><head><style>@font-face{font-family:X;unicode-range:U+2013-2014,U+0020-007E;}</style></head><body><p>No year here</p></body></html>`;
  const year = inferCatalogYearFromHtml(cssOnlyHtml);
  assert(
    "CSS-only U+2013-2014 does not infer catalog year",
    year === null,
    `Got: ${year}`
  );
}

{
  // Script-only year-like values must not bleed into inference
  const scriptOnlyHtml = `<html><head><script>var y = "2023-2024";</script></head><body><p>No year here</p></body></html>`;
  const year = inferCatalogYearFromHtml(scriptOnlyHtml);
  assert(
    "Script-only year does not infer catalog year",
    year === null,
    `Got: ${year}`
  );
}

{
  // Year in visible body text must produce a catalog year
  const html = `<html><body><p>This is the 2024-2025 Academic Catalog.</p></body></html>`;
  const year = inferCatalogYearFromHtml(html);
  assert(
    "Visible year range 2024-2025 produces catalog year",
    year !== null && year.startsWith("2024"),
    `Got: ${year}`
  );
}

{
  // Short form "2024-25" should also work
  const html = `<html><body><h1>Academic Catalog 2024-25</h1></body></html>`;
  const year = inferCatalogYearFromHtml(html);
  assert(
    "Short-form 2024-25 produces catalog year",
    year !== null && year.startsWith("2024"),
    `Got: ${year}`
  );
}

// ── 3. extractProgramsFromText ────────────────────────────────────────────────

console.log("\n── extractProgramsFromText ──\n");

{
  const text = "We offer a Bachelor of Arts in Biblical Studies for all students.";
  const programs = extractProgramsFromText(text, SNAP, "catalog_source.html", URL_BASE);
  assert(
    `"Bachelor of Arts in X" produces a degree program record`,
    programs.length > 0 && programs[0].program_type === "degree",
    `Got ${programs.length} records: ${JSON.stringify(programs.map(p => p.program_name))}`
  );
  assert(
    `Program name is "Biblical Studies" (sentence bleed trimmed)`,
    programs.some(p => p.program_name === "Biblical Studies"),
    `Got: ${programs.map(p => p.program_name).join(", ")}`
  );
}

{
  const text = "Students may complete a Minor in Theology or a Minor in Ministry.";
  const programs = extractProgramsFromText(text, SNAP, "catalog_source.html", URL_BASE);
  const minors = programs.filter(p => p.program_type === "minor");
  assert(
    `"Minor in X" produces minor records`,
    minors.length >= 1,
    `Got ${minors.length} minors: ${JSON.stringify(minors.map(p => p.program_name))}`
  );
  assert(
    `Minor records have extraction_status "needs-review"`,
    minors.every(p => p.extraction_status === "needs-review"),
    `Got: ${minors.map(p => p.extraction_status).join(", ")}`
  );
}

{
  const text = "Earn a Certificate in Ministry through our online program.";
  const programs = extractProgramsFromText(text, SNAP, "catalog_source.html", URL_BASE);
  const certs = programs.filter(p => p.program_type === "certificate");
  assert(
    `"Certificate in X" produces a certificate record`,
    certs.length > 0,
    `Got ${certs.length} certificates: ${JSON.stringify(certs.map(p => p.program_name))}`
  );
}

{
  // Script/style only input — nothing should be extracted after stripping
  const visibleText = extractVisibleText(
    `<style>@font-face{unicode-range:U+2013-2014;}</style><script>var Bachelor = "of Arts";</script>`
  );
  const programs = extractProgramsFromText(visibleText, SNAP, "homepage.html", URL_BASE);
  assert(
    "Script/style-only content produces no program records",
    programs.length === 0,
    `Got ${programs.length} records from script/style-only input`
  );
}

{
  const text = "The Associate of Science in Computer Technology prepares students.";
  const programs = extractProgramsFromText(text, SNAP, "catalog_source.html", URL_BASE);
  const degrees = programs.filter(p => p.program_type === "degree" && p.degree_level === "undergraduate");
  assert(
    `"Associate of Science in X" produces an undergraduate degree record`,
    degrees.length > 0,
    `Got ${degrees.length} records: ${JSON.stringify(degrees.map(p => p.program_name))}`
  );
}

// ── 4. extractProgramsFromWixStructure ────────────────────────────────────────

console.log("\n── extractProgramsFromWixStructure ──\n");

{
  const wixHtml = `<html><head>
<script>
var data = {"pages":{"ypu0e":{"pageId":"ypu0e","title":"Degree-Certificate 1 year","pageUriSEO":"biblecertificate"},"ngewk":{"pageId":"ngewk","title":"Degree-BA El Ed","pageUriSEO":"ba-el-ed"},"qzldh":{"pageId":"qzldh","title":"Degree-BA Biblical Studies","pageUriSEO":"ba-biblical-studies"},"sk9uf":{"pageId":"sk9uf","title":"Graduate","pageUriSEO":"graduate"},"ypu1a":{"pageId":"ypu1a","title":"Degree-AA","pageUriSEO":"degree-aa"},"du3rz":{"pageId":"du3rz","title":"Degree-Certificate 2 year","pageUriSEO":"biblecertificate2"}}};
</script>
</head><body><p>top of page</p></body></html>`;

  const programs = extractProgramsFromWixStructure(wixHtml, SNAP, URL_BASE);
  assert(
    "Wix page structure extraction finds program records",
    programs.length >= 3,
    `Got ${programs.length} records: ${JSON.stringify(programs.map(p => p.program_name))}`
  );

  const names = programs.map(p => p.program_name);
  assert(
    `"Degree-BA El Ed" → program record "El Ed"`,
    names.some(n => n === "El Ed"),
    `Got: ${names.join(", ")}`
  );
  assert(
    `"Degree-BA Biblical Studies" → program record "Biblical Studies"`,
    names.some(n => n === "Biblical Studies"),
    `Got: ${names.join(", ")}`
  );
  assert(
    `"Degree-Certificate 1 year" → certificate record`,
    programs.some(p => p.program_type === "certificate" && p.program_name.includes("1 year")),
    `Got: ${JSON.stringify(programs.filter(p => p.program_type === "certificate").map(p => p.program_name))}`
  );
  assert(
    `"Degree-AA" → "Associate of Arts" record`,
    names.some(n => n === "Associate of Arts"),
    `Got: ${names.join(", ")}`
  );
  assert(
    `Non-program Wix title "Graduate" does not produce a record`,
    !names.some(n => n === "Graduate"),
    `Unexpectedly found "Graduate" in: ${names.join(", ")}`
  );
  assert(
    "Wix records have extraction_status needs-review",
    programs.every(p => p.extraction_status === "needs-review"),
    `Got: ${programs.map(p => p.extraction_status).join(", ")}`
  );
  assert(
    "Wix records have evidence_file catalog_source.html",
    programs.every(p => p.evidence.evidence_file === "catalog_source.html"),
    `Got: ${programs.map(p => p.evidence.evidence_file).join(", ")}`
  );
}

{
  const plainHtml = `<html><body><p>Plain page with no programs</p></body></html>`;
  const programs = extractProgramsFromWixStructure(plainHtml, SNAP, URL_BASE);
  assert(
    "Non-Wix HTML produces no records from Wix extractor",
    programs.length === 0,
    `Got ${programs.length} records`
  );
}

// ── 5. Alaska Bible saved snapshot ───────────────────────────────────────────

console.log("\n── Alaska Bible snapshot tests ──\n");

const ALASKA_BIBLE_SNAPSHOT = path.resolve(
  __dirname,
  "../../../../PathivonData/research/snapshots/institution-catalogs/alaska-bible-college/unknown-year/catalog_source.html"
);

if (fs.existsSync(ALASKA_BIBLE_SNAPSHOT)) {
  const html = fs.readFileSync(ALASKA_BIBLE_SNAPSHOT, "utf-8");

  const visible = extractVisibleText(html);
  assert(
    "Alaska Bible visible text does not contain U+2013-2014 CSS unicode range",
    !visible.includes("U+2013"),
    `Still contains: ${visible.slice(0, 200)}`
  );

  const year = inferCatalogYearFromHtml(html);
  assert(
    "Alaska Bible catalog year is null (no year in visible text)",
    year === null,
    `Got: ${year}`
  );

  const programs = extractProgramsFromWixStructure(
    html,
    "alaska-bible-college/unknown-year",
    "https://www.akbible.edu/about/degrees-majors"
  );
  assert(
    "Alaska Bible snapshot produces Wix program records (>= 1)",
    programs.length >= 1,
    `Got ${programs.length} records: ${JSON.stringify(programs.map(p => p.program_name))}`
  );
  assert(
    "Alaska Bible extraction finds BA Biblical Studies",
    programs.some(p => p.program_name === "Biblical Studies"),
    `Got: ${programs.map(p => p.program_name).join(", ")}`
  );
  assert(
    "Alaska Bible extraction finds BA El Ed",
    programs.some(p => p.program_name === "El Ed"),
    `Got: ${programs.map(p => p.program_name).join(", ")}`
  );
  assert(
    "Alaska Bible extraction finds Associate of Arts",
    programs.some(p => p.program_name === "Associate of Arts"),
    `Got: ${programs.map(p => p.program_name).join(", ")}`
  );
} else {
  console.log(`  ⚠  Alaska Bible snapshot not found — skipping snapshot tests.`);
  console.log(`     (Expected: ${ALASKA_BIBLE_SNAPSHOT})`);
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
