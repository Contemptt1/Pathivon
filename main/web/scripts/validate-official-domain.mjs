#!/usr/bin/env node
// Validate official domain checking logic used in catalog discovery.
// Tests stripWww, domain matching, and subdomain relationships.
// Run: node scripts/validate-official-domain.mjs
// Exit code 0 = all passed, 1 = failures.

// ── Pure domain helpers (duplicated from catalog-discovery.ts for testing) ────

function extractDomain(url) {
  try {
    return new URL(url).hostname;
  } catch {
    return null;
  }
}

function stripWww(hostname) {
  return hostname.replace(/^www\./, "");
}

function domainMatchesInstitution(candidateUrl, institutionHomepageUrl) {
  const institutionBase = stripWww(extractDomain(institutionHomepageUrl) ?? "");
  const candidateBase = stripWww(extractDomain(candidateUrl) ?? "");
  return (
    candidateBase === institutionBase ||
    candidateBase.endsWith(`.${institutionBase}`)
  );
}

// ── Test cases ────────────────────────────────────────────────────────────────

const tests = [
  // stripWww
  { fn: () => stripWww("www.example.edu"), expect: "example.edu", label: "stripWww removes www" },
  { fn: () => stripWww("catalog.example.edu"), expect: "catalog.example.edu", label: "stripWww leaves non-www unchanged" },
  { fn: () => stripWww("example.edu"), expect: "example.edu", label: "stripWww no-op on bare domain" },
  { fn: () => stripWww("wwwtest.edu"), expect: "wwwtest.edu", label: "stripWww doesn't remove wwwtest" },

  // extractDomain
  { fn: () => extractDomain("https://www.aamu.edu/catalog"), expect: "www.aamu.edu", label: "extractDomain returns hostname" },
  { fn: () => extractDomain("not-a-url"), expect: null, label: "extractDomain returns null for invalid URL" },

  // Domain matching — same domain
  { fn: () => domainMatchesInstitution("https://www.aamu.edu/catalog/", "https://www.aamu.edu/"), expect: true, label: "match: same www domain" },
  { fn: () => domainMatchesInstitution("https://aamu.edu/catalog/", "https://www.aamu.edu/"), expect: true, label: "match: bare vs www (stripWww normalizes)" },

  // Domain matching — subdomain
  { fn: () => domainMatchesInstitution("https://catalog.aamu.edu/", "https://www.aamu.edu/"), expect: true, label: "match: catalog subdomain" },
  { fn: () => domainMatchesInstitution("https://registrar.aamu.edu/", "https://www.aamu.edu/"), expect: true, label: "match: registrar subdomain" },

  // Domain matching — cross-domain (should reject)
  { fn: () => domainMatchesInstitution("https://courseleaf.com/", "https://www.aamu.edu/"), expect: false, label: "reject: third-party domain" },
  { fn: () => domainMatchesInstitution("https://aamu.acalog.com/", "https://www.aamu.edu/"), expect: false, label: "reject: acalog subdomain (different TLD)" },

  // Alaska Bible College
  { fn: () => domainMatchesInstitution("https://www.akbible.edu/academics/catalog", "https://www.akbible.edu/"), expect: true, label: "AK Bible: /academics/catalog matches homepage domain" },

  // AAMU
  { fn: () => domainMatchesInstitution("https://catalog.aamu.edu/", "https://www.aamu.edu/"), expect: true, label: "AAMU: catalog subdomain matches" },
  { fn: () => domainMatchesInstitution("https://www.aamu.edu/wp-content/uploads/2019/05/Acknowledgement.pdf", "https://www.aamu.edu/"), expect: true, label: "AAMU: acknowledgement PDF is on official domain (domain check only, classifier rejects)" },
];

// ── Run tests ─────────────────────────────────────────────────────────────────

let passed = 0;
let failed = 0;

console.log("\n── Official Domain Validation ──\n");

for (const test of tests) {
  let actual;
  try {
    actual = test.fn();
  } catch (e) {
    actual = `ERROR: ${e.message}`;
  }
  const ok = JSON.stringify(actual) === JSON.stringify(test.expect);

  if (ok) {
    passed++;
    console.log(`  ✓  ${test.label}`);
  } else {
    failed++;
    console.log(`  ✗  ${test.label}`);
    console.log(`     Expected: ${JSON.stringify(test.expect)}`);
    console.log(`     Got:      ${JSON.stringify(actual)}`);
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
