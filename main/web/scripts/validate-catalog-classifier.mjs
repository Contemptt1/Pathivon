#!/usr/bin/env node
// Validate the catalog source URL classifier — deterministic, no network, no AI.
// Run: node scripts/validate-catalog-classifier.mjs
// All tests must pass. Exit code 0 = all passed, 1 = failures.

import { createRequire } from "module";
import { pathToFileURL } from "url";
import path from "path";
import { fileURLToPath } from "url";

const __dirname = fileURLToPath(new URL(".", import.meta.url));

// Load the compiled classifier from the TypeScript source using ts-node/register.
// Falls back to a require path if already compiled.
let classifySourceUrl;

try {
  // Try compiled output first (next build or tsc output)
  const require = createRequire(import.meta.url);
  // Register ts-node on-the-fly for script execution
  try {
    require("ts-node/register");
  } catch {
    // ts-node may not be installed; try direct require
  }
  const classifierPath = path.resolve(__dirname, "../lib/research/catalog-source-classifier.ts");
  const mod = require(classifierPath);
  classifySourceUrl = mod.classifySourceUrl;
} catch (e) {
  console.error("Failed to load catalog-source-classifier.ts:", e.message);
  console.error("Install ts-node: npm install -g ts-node");
  process.exit(1);
}

// ── Test cases ────────────────────────────────────────────────────────────────

const tests = [
  // ── Hard rejects ──────────────────────────────────────────────────────────
  {
    url: "https://www.aamu.edu/wp-content/uploads/2019/05/Acknowledgement.pdf",
    expect_accepted: false,
    label: "reject acknowledgement PDF",
  },
  {
    url: "https://example.edu/news/spring-2024-announcements",
    expect_accepted: false,
    label: "reject news page",
  },
  {
    url: "https://example.edu/events/graduation-2024",
    expect_accepted: false,
    label: "reject events page",
  },
  {
    url: "https://example.edu/athletics/football",
    expect_accepted: false,
    label: "reject athletics page",
  },
  {
    url: "https://example.edu/giving/annual-fund",
    expect_accepted: false,
    label: "reject giving page",
  },
  {
    url: "https://example.edu/alumni/directory",
    expect_accepted: false,
    label: "reject alumni page",
  },
  {
    url: "https://example.edu/documents/acknowledgement.pdf",
    expect_accepted: false,
    label: "reject /documents/ PDF",
  },
  {
    url: "https://example.edu/robots.txt",
    expect_accepted: false,
    label: "reject robots.txt",
  },
  {
    url: "https://example.edu/sitemap.xml",
    expect_accepted: false,
    label: "reject sitemap.xml",
  },
  {
    url: "https://example.edu/image/campus-photo.png",
    expect_accepted: false,
    label: "reject PNG image",
  },
  {
    url: "https://example.edu/press-release/new-president",
    expect_accepted: false,
    label: "reject press release",
  },
  {
    url: "https://example.edu/blog/student-life",
    expect_accepted: false,
    label: "reject blog page",
  },

  // ── Strong accepts ─────────────────────────────────────────────────────────
  {
    url: "https://catalog.aamu.edu/",
    expect_accepted: true,
    label: "accept catalog subdomain",
  },
  {
    url: "https://bulletin.university.edu/",
    expect_accepted: true,
    label: "accept bulletin subdomain",
  },
  {
    url: "https://registrar.example.edu/",
    expect_accepted: true,
    label: "accept registrar subdomain",
  },
  {
    url: "https://www.example.edu/catalog/",
    expect_accepted: true,
    label: "accept /catalog/ root path",
  },
  {
    url: "https://www.example.edu/academic-catalog/",
    expect_accepted: true,
    label: "accept /academic-catalog/ root path",
  },
  {
    url: "https://www.example.edu/programs-of-study/",
    expect_accepted: true,
    label: "accept /programs-of-study/",
  },
  {
    url: "https://www.example.edu/degrees-and-programs/",
    expect_accepted: true,
    label: "accept /degrees-and-programs/",
  },
  {
    url: "https://www.example.edu/degree-programs/",
    expect_accepted: true,
    label: "accept /degree-programs/",
  },
  {
    url: "https://www.example.edu/academic-programs/",
    expect_accepted: true,
    label: "accept /academic-programs/",
  },
  {
    url: "https://www.example.edu/programs/",
    expect_accepted: true,
    label: "accept /programs/ root path",
  },
  {
    url: "https://www.example.edu/undergraduate/",
    expect_accepted: true,
    label: "accept /undergraduate/ root path",
  },
  {
    url: "https://www.example.edu/majors/",
    expect_accepted: true,
    label: "accept /majors/ root path",
  },
  {
    url: "https://www.example.edu/catalog/2024-2025/",
    expect_accepted: true,
    label: "accept /catalog/ with year subdirectory",
  },

  // ── Ambiguous accepts (should be accepted but with lower scores) ───────────
  {
    url: "https://www.example.edu/academics/",
    expect_accepted: true,
    label: "accept /academics/ path",
  },

  // ── Edge cases ────────────────────────────────────────────────────────────
  {
    url: "https://www.akbible.edu/academics/catalog",
    expect_accepted: true,
    label: "accept /academics/catalog (Alaska Bible College URL)",
  },
];

// ── Run tests ─────────────────────────────────────────────────────────────────

let passed = 0;
let failed = 0;

console.log("\n── Catalog Source Classifier Validation ──\n");

for (const test of tests) {
  const result = classifySourceUrl(test.url);
  const ok = result.accepted === test.expect_accepted;

  if (ok) {
    passed++;
    console.log(`  ✓  ${test.label}`);
    console.log(`     score=${result.score}  accepted=${result.accepted}  reason=${result.reason}`);
  } else {
    failed++;
    console.log(`  ✗  ${test.label}`);
    console.log(`     URL: ${test.url}`);
    console.log(`     Expected: accepted=${test.expect_accepted}`);
    console.log(`     Got:      accepted=${result.accepted}  score=${result.score}  reason=${result.reason}`);
    if (result.blockers.length > 0) console.log(`     Blockers: ${result.blockers.join(", ")}`);
    if (result.signals.length > 0) console.log(`     Signals:  ${result.signals.join(", ")}`);
  }
}

console.log(`\n── Results: ${passed}/${tests.length} passed ──\n`);

if (failed > 0) {
  console.error(`${failed} test(s) failed.`);
  process.exit(1);
} else {
  console.log("All tests passed.");
  process.exit(0);
}
