// Stage 3: Catalog URL Discovery — deterministic, script-first, no AI calls.
// Server-side only. Do not import this module in client components.
//
// Status values use hyphens to match CSS badge classes:
//   queued        → URL verified with high confidence, ready for snapshot capture
//   needs-review  → uncertain discovery or partial evidence
//   blocked       → robots.txt disallows the path
//   no-candidates → all ranked candidates tried and exhausted; no valid source found

import fs from "fs";
import path from "path";
import { classifySourceUrl } from "./catalog-source-classifier";
import type {
  Stage3DiscoveryStatus,
  Stage3DiscoveryMethod,
  Stage3Confidence,
  CatalogCandidate,
  CatalogCandidateSource,
  CatalogDiscoveryRunResult,
  CatalogDiscoverySummary,
} from "./types";

// ── Paths ─────────────────────────────────────────────────────────────────────

const CWD = process.cwd();

const VAULT_PATH =
  process.env.PATHIVON_VAULT_PATH ??
  path.join(CWD, "../../../Pathivon Vault");

const DATA_PATH =
  process.env.PATHIVON_DATA_PATH ??
  path.join(CWD, "../../../PathivonData");

const INSTITUTION_INDEX_PATH = path.join(
  DATA_PATH,
  "research/processed/institutions/institution-index.json"
);
const CHECKLIST_DIR = path.join(
  VAULT_PATH,
  "context/research/catalog/checklist"
);
const PROCESSED_CATALOGS_DIR = path.join(
  DATA_PATH,
  "research/processed/catalogs"
);

// ── Internal record types ─────────────────────────────────────────────────────

export interface InstitutionRecord {
  unit_id: string;
  ope_id: string | null;
  institution_name: string;
  state: string;
  institution_type: string;
  homepage_url: string | null;
}

export interface ChecklistEntryMeta {
  unit_id: string;
  status: string;
  catalog_url: string | null;
  institution_name: string;
  filename: string;
}

// ── Constants ─────────────────────────────────────────────────────────────────

// Expanded keyword list — catches program-listing pages that may not use "academic catalog"
const CATALOG_KEYWORDS = [
  "academic catalog",
  "undergraduate catalog",
  "graduate catalog",
  "course catalog",
  "programs of study",
  "bulletin",
  "registrar",
  "courses and programs",
  "academic programs",
  // Additional synonyms for program index pages
  "degree programs",
  "areas of study",
  "undergraduate programs",
  "graduate programs",
  "majors and minors",
  "academic offerings",
  "programs and degrees",
  "fields of study",
];

const FETCH_TIMEOUT_MS = 5000;

// How many candidates to attempt verification on (best-scored first)
const MAX_VERIFY_ATTEMPTS = 8;

// How many accepted candidates to pull from homepage link scan
const MAX_HOMEPAGE_CANDIDATES = 8;

// How many accepted candidates to pull from sitemap scan
const MAX_SITEMAP_CANDIDATES = 8;

// Conservative batch limit — never run all 6,243 institutions at once
export const DISCOVERY_BATCH_SIZE = 3;

// ── Institution index ─────────────────────────────────────────────────────────

export function loadInstitutionIndex(): {
  meta: Record<string, unknown>;
  institutions: InstitutionRecord[];
} {
  const raw = fs.readFileSync(INSTITUTION_INDEX_PATH, "utf-8");
  const data = JSON.parse(raw) as {
    meta?: Record<string, unknown>;
    institutions?: InstitutionRecord[];
  };
  return {
    meta: data.meta ?? {},
    institutions: data.institutions ?? [],
  };
}

// ── Checklist file helpers ────────────────────────────────────────────────────

export function loadChecklistEntries(): ChecklistEntryMeta[] {
  if (!fs.existsSync(CHECKLIST_DIR)) return [];
  const files = fs.readdirSync(CHECKLIST_DIR).filter((f) => f.endsWith(".md"));
  const entries: ChecklistEntryMeta[] = [];
  for (const filename of files) {
    const content = fs.readFileSync(
      path.join(CHECKLIST_DIR, filename),
      "utf-8"
    );
    const unit_id = extractFrontmatterField(content, "unit_id");
    if (!unit_id) continue;
    entries.push({
      unit_id,
      status: extractFrontmatterField(content, "status") ?? "unknown",
      catalog_url: extractFrontmatterField(content, "catalog_url"),
      institution_name:
        extractFrontmatterField(content, "institution_name") ?? filename,
      filename,
    });
  }
  return entries;
}

function extractFrontmatterField(
  content: string,
  field: string
): string | null {
  const re = new RegExp(
    `^${field}:\\s*(?:['"](.*?)['"]|(\\S[^\\n]*?))\\s*$`,
    "m"
  );
  const m = content.match(re);
  if (!m) return null;
  const val = (m[1] ?? m[2] ?? "").trim();
  return val === "" ? null : val;
}

// ── Institution selection ─────────────────────────────────────────────────────

export function getNextInstitution(
  institutions: InstitutionRecord[],
  checklistEntries: ChecklistEntryMeta[]
): InstitutionRecord | null {
  const activeIds = new Set(checklistEntries.map((e) => e.unit_id));
  const eligible = institutions.filter(
    (inst) => !activeIds.has(inst.unit_id) && !!inst.homepage_url
  );
  if (eligible.length === 0) return null;
  const fourYear = eligible.filter((i) => i.institution_type === "4-year");
  return fourYear[0] ?? eligible[0];
}

export function getNextInstitutions(
  institutions: InstitutionRecord[],
  checklistEntries: ChecklistEntryMeta[],
  count: number
): InstitutionRecord[] {
  const activeIds = new Set(checklistEntries.map((e) => e.unit_id));
  const eligible = institutions.filter(
    (inst) => !activeIds.has(inst.unit_id) && !!inst.homepage_url
  );
  const fourYear = eligible.filter((i) => i.institution_type === "4-year");
  const rest = eligible.filter((i) => i.institution_type !== "4-year");
  return [...fourYear, ...rest].slice(0, count);
}

// ── HTTP helpers ──────────────────────────────────────────────────────────────

async function fetchWithTimeout(
  url: string,
  timeoutMs: number
): Promise<Response | null> {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    return await fetch(url, {
      signal: controller.signal,
      headers: {
        "User-Agent":
          "PathivonResearchBot/1.0 (catalog-url-discovery; research only)",
        Accept: "text/html,application/xhtml+xml,*/*",
      },
      redirect: "follow",
    });
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

// ── Robots.txt ────────────────────────────────────────────────────────────────

async function checkRobotsTxt(
  urlStr: string
): Promise<"allowed" | "disallowed" | "unknown"> {
  try {
    const parsed = new URL(urlStr);
    const robotsUrl = `${parsed.protocol}//${parsed.host}/robots.txt`;
    const res = await fetchWithTimeout(robotsUrl, FETCH_TIMEOUT_MS);
    if (!res || !res.ok) return "unknown";
    const text = await res.text();
    return isDisallowedByRobots(text, parsed.pathname)
      ? "disallowed"
      : "allowed";
  } catch {
    return "unknown";
  }
}

function isDisallowedByRobots(robotsTxt: string, testPath: string): boolean {
  const lines = robotsTxt.split(/\r?\n/);
  let inScope = false;
  for (const raw of lines) {
    const line = raw.trim();
    if (line.startsWith("User-agent:")) {
      const agent = line.slice("User-agent:".length).trim();
      inScope = agent === "*";
    } else if (inScope && line.startsWith("Disallow:")) {
      const dp = line.slice("Disallow:".length).trim();
      if (dp && testPath.startsWith(dp)) return true;
    }
  }
  return false;
}

// ── URL verification ──────────────────────────────────────────────────────────

interface VerifyResult {
  ok: boolean;
  signals: string[];
  blockers: string[];
  finalUrl: string;
}

function extractDomain(url: string): string | null {
  try {
    return new URL(url).hostname;
  } catch {
    return null;
  }
}

function stripWww(hostname: string): string {
  return hostname.replace(/^www\./, "");
}

async function verifyUrl(
  candidateUrl: string,
  institutionDomain: string
): Promise<VerifyResult> {
  const signals: string[] = [];
  const blockers: string[] = [];

  // 1. Robots.txt
  const robotsStatus = await checkRobotsTxt(candidateUrl);
  if (robotsStatus === "disallowed") {
    blockers.push("robots.txt disallows this path");
    return { ok: false, signals, blockers, finalUrl: candidateUrl };
  }
  if (robotsStatus === "allowed") signals.push("robots.txt allows");

  // 2. HTTP fetch
  const res = await fetchWithTimeout(candidateUrl, FETCH_TIMEOUT_MS);
  if (!res) {
    blockers.push("request timed out or connection refused");
    return { ok: false, signals, blockers, finalUrl: candidateUrl };
  }
  if (!res.ok) {
    blockers.push(`HTTP ${res.status}`);
    return { ok: false, signals, blockers, finalUrl: candidateUrl };
  }
  signals.push(`HTTP ${res.status}`);

  const finalUrl = res.url || candidateUrl;

  // 3. Domain check
  const institutionBase = stripWww(institutionDomain);
  const responseDomain = stripWww(extractDomain(finalUrl) ?? "");
  if (
    responseDomain === institutionBase ||
    responseDomain.endsWith(`.${institutionBase}`)
  ) {
    signals.push("URL on official domain");
  } else {
    blockers.push(
      `redirected to ${responseDomain}, expected ${institutionBase}`
    );
  }

  // 4. Content type must be HTML
  const contentType = res.headers.get("content-type") ?? "";
  if (!contentType.includes("html")) {
    blockers.push("response is not HTML");
    return { ok: false, signals, blockers, finalUrl };
  }

  // 5. Catalog keyword check
  const text = await res.text();
  const lower = text.toLowerCase();
  const found = CATALOG_KEYWORDS.filter((kw) => lower.includes(kw));
  if (found.length > 0) {
    signals.push(`catalog keywords: ${found.slice(0, 3).join(", ")}`);
  } else {
    blockers.push("no catalog keywords in page content");
  }

  return { ok: blockers.length === 0, signals, blockers, finalUrl };
}

function computeConfidence(
  signals: string[],
  blockers: string[]
): Stage3Confidence {
  if (blockers.length === 0 && signals.length >= 3) return "high";
  if (blockers.length <= 1 && signals.length >= 2) return "medium";
  if (signals.length >= 1) return "low";
  return "none";
}

// ── Candidate generation helpers ──────────────────────────────────────────────

// Build a CatalogCandidate from classifier output
function makeCandidate(
  url: string,
  source: CatalogCandidateSource
): CatalogCandidate {
  const result = classifySourceUrl(url);
  return {
    url,
    score: result.score,
    source,
    classifier_accepted: result.accepted,
    classifier_reason: result.reason,
    classifier_signals: result.signals,
    classifier_blockers: result.blockers,
    verify_attempted: false,
    verify_accepted: false,
    verify_signals: [],
    verify_blockers: [],
    selected: false,
  };
}

// Static URL pattern candidates — 4 deterministic guesses from the institution domain
function generateUrlPatternCandidates(homepageUrl: string): CatalogCandidate[] {
  const domain = extractDomain(homepageUrl);
  if (!domain) return [];
  const base = stripWww(domain);
  const urls = [
    `https://catalog.${base}/`,
    `https://${domain}/catalog/`,
    `https://${domain}/academics/catalog/`,
    `https://${domain}/academic-catalog/`,
  ].filter((v, i, a) => a.indexOf(v) === i);
  return urls.map((u) => makeCandidate(u, "url-pattern"));
}

// Extract candidate links from the institution homepage HTML
function extractHomepageLinkCandidates(
  homepageUrl: string,
  html: string,
  institutionDomain: string
): CatalogCandidate[] {
  const institutionBase = stripWww(institutionDomain);
  const seen = new Set<string>();
  const candidates: CatalogCandidate[] = [];

  const hrefRe = /href="([^"]{5,300})"/gi;
  let m: RegExpExecArray | null;
  while ((m = hrefRe.exec(html)) !== null) {
    const href = m[1];
    if (!href.startsWith("/") && !href.startsWith("http")) continue;

    let urlStr: string;
    try {
      urlStr = href.startsWith("/") ? new URL(href, homepageUrl).href : href;
      const parsed = new URL(urlStr);
      const linkBase = stripWww(parsed.hostname);
      // Only links on the official institution domain or its subdomains
      if (linkBase !== institutionBase && !linkBase.endsWith(`.${institutionBase}`)) {
        continue;
      }
    } catch {
      continue;
    }

    // Normalize: strip query strings and fragments for dedup
    try {
      const p = new URL(urlStr);
      urlStr = `${p.origin}${p.pathname}`;
    } catch {
      continue;
    }

    if (seen.has(urlStr)) continue;
    seen.add(urlStr);

    const candidate = makeCandidate(urlStr, "homepage-link");
    if (candidate.classifier_accepted) {
      candidates.push(candidate);
    }
  }

  // Sort by score, return top N
  return candidates
    .sort((a, b) => b.score - a.score)
    .slice(0, MAX_HOMEPAGE_CANDIDATES);
}

// Parse sitemap XML and extract URL candidates (handles sitemap index one level deep)
function parseSitemapUrls(xml: string): string[] {
  const urls: string[] = [];
  // Sitemap index: <sitemap><loc>...</loc></sitemap>
  // Flat sitemap: <url><loc>...</loc></url>
  // Both use <loc> tags — collect all loc values
  const locRe = /<loc>\s*(.*?)\s*<\/loc>/gi;
  let m: RegExpExecArray | null;
  while ((m = locRe.exec(xml)) !== null) {
    const url = m[1].trim();
    if (url.startsWith("http")) urls.push(url);
  }
  return urls;
}

async function fetchSitemapCandidates(
  homepageUrl: string,
  institutionDomain: string
): Promise<{ candidates: CatalogCandidate[]; rawUrlCount: number }> {
  const institutionBase = stripWww(institutionDomain);

  let allUrls: string[] = [];
  let rawUrlCount = 0;

  try {
    const parsed = new URL(homepageUrl);
    const sitemapUrl = `${parsed.protocol}//${parsed.host}/sitemap.xml`;
    const res = await fetchWithTimeout(sitemapUrl, FETCH_TIMEOUT_MS);
    if (!res || !res.ok) return { candidates: [], rawUrlCount: 0 };

    const xml = await res.text();
    const urls = parseSitemapUrls(xml);
    rawUrlCount = urls.length;

    // Check if this is a sitemap index (contains sitemap.xml references)
    const isSitemapIndex =
      /<sitemap>/i.test(xml) ||
      urls.some((u) => u.endsWith(".xml") || u.includes("sitemap"));

    if (isSitemapIndex) {
      // Fetch the first sub-sitemap that looks like content (not another index)
      const contentSitemap = urls.find(
        (u) =>
          !u.includes("sitemap_index") &&
          (u.includes("page") || u.includes("post") || u.includes("url") ||
           // fallback: just take the first .xml that isn't the index itself
           (u.endsWith(".xml") && !u.endsWith("sitemap.xml")))
      ) ?? urls.find((u) => u.endsWith(".xml"));

      if (contentSitemap) {
        const subRes = await fetchWithTimeout(contentSitemap, FETCH_TIMEOUT_MS);
        if (subRes && subRes.ok) {
          const subXml = await subRes.text();
          const subUrls = parseSitemapUrls(subXml);
          allUrls = subUrls;
          rawUrlCount += subUrls.length;
        }
      }
    } else {
      allUrls = urls;
    }
  } catch {
    return { candidates: [], rawUrlCount: 0 };
  }

  // Classify each URL, keep only accepted ones on the official domain
  const seen = new Set<string>();
  const candidates: CatalogCandidate[] = [];

  for (const urlStr of allUrls) {
    try {
      const parsed = new URL(urlStr);
      const linkBase = stripWww(parsed.hostname);
      if (linkBase !== institutionBase && !linkBase.endsWith(`.${institutionBase}`)) {
        continue;
      }
      // Normalize: strip query strings and fragments
      const normalized = `${parsed.origin}${parsed.pathname}`;
      if (seen.has(normalized)) continue;
      seen.add(normalized);

      const candidate = makeCandidate(normalized, "sitemap");
      if (candidate.classifier_accepted) {
        candidates.push(candidate);
      }
    } catch {
      continue;
    }
  }

  return {
    candidates: candidates
      .sort((a, b) => b.score - a.score)
      .slice(0, MAX_SITEMAP_CANDIDATES),
    rawUrlCount,
  };
}

// ── Main candidate discovery function ─────────────────────────────────────────

// Collects and ranks all candidate catalog URLs for an institution.
// Makes up to 2 network requests (homepage + sitemap) for link/sitemap scanning.
// Returns ALL candidates (including classifier-rejected URL patterns) for logging.
// Only accepted candidates will be attempted in verification.
export async function discoverCatalogCandidates(
  institution: InstitutionRecord
): Promise<CatalogCandidate[]> {
  if (!institution.homepage_url) return [];

  const institutionDomain = extractDomain(institution.homepage_url) ?? "";

  // 1. Static URL pattern candidates
  const patternCandidates = generateUrlPatternCandidates(institution.homepage_url);

  // 2. Homepage link extraction
  let homepageLinkCandidates: CatalogCandidate[] = [];
  try {
    const homeRes = await fetchWithTimeout(institution.homepage_url, FETCH_TIMEOUT_MS);
    if (homeRes && homeRes.ok) {
      const html = await homeRes.text();
      homepageLinkCandidates = extractHomepageLinkCandidates(
        institution.homepage_url,
        html,
        institutionDomain
      );
    }
  } catch {
    // Homepage unavailable — continue with URL patterns and sitemap
  }

  // 3. Sitemap candidates
  const { candidates: sitemapCandidates } = await fetchSitemapCandidates(
    institution.homepage_url,
    institutionDomain
  );

  // 4. Merge, deduplicate by URL (keep highest-scored instance), sort
  const byUrl = new Map<string, CatalogCandidate>();

  for (const c of [...patternCandidates, ...homepageLinkCandidates, ...sitemapCandidates]) {
    const existing = byUrl.get(c.url);
    if (!existing || c.score > existing.score) {
      byUrl.set(c.url, c);
    }
  }

  // Sort: accepted first (by score), then rejected URL patterns (for logging)
  const all = Array.from(byUrl.values());
  return all.sort((a, b) => {
    if (a.classifier_accepted !== b.classifier_accepted) {
      return a.classifier_accepted ? -1 : 1;
    }
    return b.score - a.score;
  });
}

// ── Main discovery function ───────────────────────────────────────────────────

export async function discoverCatalogUrl(
  institution: InstitutionRecord
): Promise<CatalogDiscoveryRunResult> {
  const base = {
    unit_id: institution.unit_id,
    institution_name: institution.institution_name,
    state: institution.state,
    homepage_url: institution.homepage_url,
  };

  if (!institution.homepage_url) {
    const result: CatalogDiscoveryRunResult = {
      ...base,
      catalog_url: null,
      status: "needs-review",
      discovery_method: "not-attempted",
      confidence: "none",
      signals: [],
      blockers: ["no homepage_url in institution record"],
      notes: "Cannot attempt URL discovery — institution has no homepage URL.",
      checklist_path: null,
      processed_record_path: null,
      candidates: [],
      fallback_attempts: 0,
    };
    result.checklist_path = writeChecklistRecord(institution, result);
    result.processed_record_path = writeProcessedRecord(institution, result);
    return result;
  }

  const institutionDomain = extractDomain(institution.homepage_url) ?? "";

  // Discover all candidates (URL patterns + homepage links + sitemap)
  const allCandidates = await discoverCatalogCandidates(institution);

  // Only verify classifier-accepted candidates, best-scored first
  const toVerify = allCandidates
    .filter((c) => c.classifier_accepted)
    .slice(0, MAX_VERIFY_ATTEMPTS);

  let fallbackAttempts = 0;
  let anyRobotsBlock = false;
  const allVerifySignals: string[] = [];
  const allVerifyBlockers: string[] = [];

  for (const candidate of toVerify) {
    fallbackAttempts++;

    const { ok, signals, blockers, finalUrl } = await verifyUrl(
      candidate.url,
      institutionDomain
    );

    // Update the candidate record in-place
    candidate.verify_attempted = true;
    candidate.verify_signals = signals;
    candidate.verify_blockers = blockers;
    candidate.verify_accepted = ok;

    if (blockers.some((b) => b.includes("robots.txt disallows"))) {
      anyRobotsBlock = true;
    }

    if (ok) {
      candidate.selected = true;
      const confidence = computeConfidence(signals, blockers);
      const status: Stage3DiscoveryStatus =
        confidence === "high" ? "queued" : "needs-review";
      const discoveryMethod = candidate.source as Stage3DiscoveryMethod;

      const result: CatalogDiscoveryRunResult = {
        ...base,
        catalog_url: finalUrl,
        status,
        discovery_method: discoveryMethod,
        confidence,
        signals,
        blockers,
        notes:
          `URL discovered via ${candidate.source} (score: ${candidate.score}) from ${candidate.url}.` +
          ` Confidence: ${confidence}. Signals: ${signals.join("; ")}.` +
          (fallbackAttempts > 1
            ? ` Tried ${fallbackAttempts - 1} candidate(s) before this one.`
            : ""),
        checklist_path: null,
        processed_record_path: null,
        candidates: allCandidates,
        fallback_attempts: fallbackAttempts,
      };
      result.checklist_path = writeChecklistRecord(institution, result);
      result.processed_record_path = writeProcessedRecord(institution, result);
      return result;
    }

    allVerifySignals.push(...signals.map((s) => `[${candidate.url}] ${s}`));
    allVerifyBlockers.push(...blockers.map((b) => `[${candidate.url}] ${b}`));
  }

  // All candidates failed
  const acceptedCount = toVerify.length;
  const classifierRejectedCount = allCandidates.filter(
    (c) => !c.classifier_accepted
  ).length;

  const status: Stage3DiscoveryStatus =
    anyRobotsBlock
      ? "blocked"
      : acceptedCount === 0
      ? "no-candidates"
      : "needs-review";

  const noteParts: string[] = [
    `Tried ${acceptedCount} candidate(s) — none verified.`,
    classifierRejectedCount > 0
      ? `${classifierRejectedCount} candidate(s) rejected by classifier before verification.`
      : "",
    anyRobotsBlock ? "At least one candidate blocked by robots.txt." : "",
    `Total candidates considered: ${allCandidates.length}.`,
    `First blocker: ${allVerifyBlockers[0] ?? "none attempted"}.`,
  ].filter(Boolean);

  const result: CatalogDiscoveryRunResult = {
    ...base,
    catalog_url: null,
    status,
    discovery_method: "url-pattern",
    confidence: "none",
    signals: allVerifySignals,
    blockers: allVerifyBlockers,
    notes: noteParts.join(" "),
    checklist_path: null,
    processed_record_path: null,
    candidates: allCandidates,
    fallback_attempts: fallbackAttempts,
  };
  result.checklist_path = writeChecklistRecord(institution, result);
  result.processed_record_path = writeProcessedRecord(institution, result);
  return result;
}

// ── Write vault checklist record ──────────────────────────────────────────────

function yamlArray(key: string, items: string[]): string {
  if (items.length === 0) return `${key}: []`;
  return `${key}:\n${items.map((i) => `  - ${i}`).join("\n")}`;
}

function yamlStr(val: string): string {
  if (/[:{}\[\]#&*!|>'"%@`]|^[-?]/.test(val)) {
    return `"${val.replace(/\\/g, "\\\\").replace(/"/g, '\\"')}"`;
  }
  return val;
}

export function writeChecklistRecord(
  institution: InstitutionRecord,
  result: CatalogDiscoveryRunResult
): string {
  const today = new Date().toISOString().split("T")[0];
  const sixMonths = new Date(Date.now() + 180 * 24 * 60 * 60 * 1000)
    .toISOString()
    .split("T")[0];

  const fieldsCompleted = result.catalog_url ? ["catalog_url"] : [];
  const missingFields = [
    ...(result.catalog_url ? [] : ["catalog_url"]),
    "catalog_year",
    "source_snapshot",
    "content_hash",
    "majors",
    "minors",
    "certificates",
    "concentrations_or_tracks_if_available",
    "evidence_record",
  ];

  const notesIndented = result.notes.replace(/\n/g, "\n  ");

  // Summarize candidate outcome for checklist
  const selectedCandidate = result.candidates.find((c) => c.selected);
  const classifierRejected = result.candidates.filter(
    (c) => !c.classifier_accepted
  ).length;
  const verifyFailed = result.candidates.filter(
    (c) => c.verify_attempted && !c.verify_accepted
  ).length;

  const candidateSummary =
    result.candidates.length > 0
      ? `Discovery candidates: ${result.candidates.length} total, ${classifierRejected} classifier-rejected, ${verifyFailed} verify-failed.` +
        (selectedCandidate
          ? ` Selected: ${selectedCandidate.url} (score: ${selectedCandidate.score}).`
          : "")
      : "";

  const lines = [
    `---`,
    `type: catalog-checklist-entry`,
    `unit_id: '${institution.unit_id}'`,
    `ope_id: '${institution.ope_id ?? ""}'`,
    `institution_name: ${yamlStr(institution.institution_name)}`,
    `state: ${institution.state}`,
    `homepage_url: '${institution.homepage_url ?? ""}'`,
    `catalog_url: '${result.catalog_url ?? ""}'`,
    `catalog_year: ''`,
    `source_read_record: ''`,
    `raw_storage_path: ''`,
    `program_output_path: ''`,
    `status: ${result.status}`,
    `last_researched: '${today}'`,
    `next_review: '${sixMonths}'`,
    `refresh_frequency: 6 months`,
    yamlArray("fields_completed", fieldsCompleted),
    yamlArray("missing_fields", missingFields),
    `validation_status: partial`,
    `approved_for_product: false`,
    `discovery_method: ${result.discovery_method}`,
    `confidence: ${result.confidence}`,
    `fallback_attempts: ${result.fallback_attempts}`,
    `notes: >-`,
    `  ${notesIndented}`,
    ...(candidateSummary ? [`candidate_summary: >-`, `  ${candidateSummary}`] : []),
    `updated: '${today}'`,
    `---`,
    ``,
    `# Catalog Checklist — ${institution.institution_name}`,
    ``,
  ];

  if (!fs.existsSync(CHECKLIST_DIR)) {
    fs.mkdirSync(CHECKLIST_DIR, { recursive: true });
  }

  const filename = `${institution.unit_id}.md`;
  fs.writeFileSync(
    path.join(CHECKLIST_DIR, filename),
    lines.join("\n"),
    "utf-8"
  );
  return `context/research/catalog/checklist/${filename}`;
}

// ── Write PathivonData processed record ───────────────────────────────────────

export function writeProcessedRecord(
  institution: InstitutionRecord,
  result: CatalogDiscoveryRunResult
): string {
  if (!fs.existsSync(PROCESSED_CATALOGS_DIR)) {
    fs.mkdirSync(PROCESSED_CATALOGS_DIR, { recursive: true });
  }

  const today = new Date().toISOString().split("T")[0];
  const record = {
    type: "catalog-discovery-record",
    unit_id: institution.unit_id,
    ope_id: institution.ope_id,
    institution_name: institution.institution_name,
    state: institution.state,
    institution_type: institution.institution_type,
    homepage_url: institution.homepage_url,
    catalog_url: result.catalog_url,
    status: result.status,
    discovery_method: result.discovery_method,
    confidence: result.confidence,
    signals: result.signals,
    blockers: result.blockers,
    notes: result.notes,
    fallback_attempts: result.fallback_attempts,
    // Top-level summary fields for quick audit without parsing the full candidate list
    attempted_urls: result.candidates
      .filter((c) => c.verify_attempted)
      .map((c) => c.url),
    selected_candidate: (() => {
      const sel = result.candidates.find((c) => c.selected);
      return sel
        ? { url: sel.url, score: sel.score, source: sel.source }
        : null;
    })(),
    candidate_decisions: result.candidates.map((c) => ({
      url: c.url,
      method: c.source,
      score: c.score,
      status: !c.classifier_accepted
        ? "classifier_rejected"
        : !c.verify_attempted
        ? "not_attempted"
        : c.verify_accepted
        ? "verified"
        : "verify_failed",
      note: !c.classifier_accepted
        ? c.classifier_reason
        : c.verify_blockers[0] ?? (c.verify_accepted ? "ok" : ""),
    })),
    // Full candidate list for Ops Console transparency
    candidates: result.candidates.map((c) => ({
      url: c.url,
      score: c.score,
      source: c.source,
      classifier_accepted: c.classifier_accepted,
      classifier_reason: c.classifier_reason,
      classifier_signals: c.classifier_signals,
      classifier_blockers: c.classifier_blockers,
      verify_attempted: c.verify_attempted,
      verify_accepted: c.verify_accepted,
      verify_signals: c.verify_signals,
      verify_blockers: c.verify_blockers,
      selected: c.selected,
    })),
    discovered_at: today,
    approved_for_product: false,
  };

  const filename = `${institution.unit_id}.json`;
  fs.writeFileSync(
    path.join(PROCESSED_CATALOGS_DIR, filename),
    JSON.stringify(record, null, 2),
    "utf-8"
  );
  return `PathivonData/research/processed/catalogs/${filename}`;
}

// ── Summary ───────────────────────────────────────────────────────────────────

export function getDiscoverySummary(): CatalogDiscoverySummary {
  const { institutions } = loadInstitutionIndex();
  const checklistEntries = loadChecklistEntries();

  const counts: Record<string, number> = {};
  for (const e of checklistEntries) {
    counts[e.status] = (counts[e.status] ?? 0) + 1;
  }

  const nextInst = getNextInstitution(institutions, checklistEntries);

  return {
    national_index_count: institutions.length,
    active_checklist_count: checklistEntries.length,
    queued: counts["queued"] ?? 0,
    needs_review: counts["needs-review"] ?? 0,
    blocked: counts["blocked"] ?? 0,
    no_candidates: counts["no-candidates"] ?? 0,
    partial: counts["partial"] ?? 0,
    next_institution: nextInst
      ? {
          unit_id: nextInst.unit_id,
          institution_name: nextInst.institution_name,
          state: nextInst.state,
          homepage_url: nextInst.homepage_url,
        }
      : null,
  };
}
