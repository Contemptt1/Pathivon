// Stage 3b: Snapshot Runner — captures catalog homepage/sitemap/robots data.
// Server-side only. Do not import in client components.
// Does NOT extract programs. Does NOT mark any record complete.
// Must never mark approved_for_product: true. Must never call Anthropic/OpenAI.

import fs from "fs";
import path from "path";
import crypto from "crypto";

// ── Paths ─────────────────────────────────────────────────────────────────────

const CWD = process.cwd();

const VAULT_PATH =
  process.env.PATHIVON_VAULT_PATH ??
  path.join(CWD, "../../../Pathivon Vault");

const DATA_PATH =
  process.env.PATHIVON_DATA_PATH ??
  path.join(CWD, "../../../PathivonData");

const CHECKLIST_DIR = path.join(
  VAULT_PATH,
  "context/research/catalog/checklist"
);

const SNAPSHOT_BASE_DIR = path.join(
  DATA_PATH,
  "research/snapshots/institution-catalogs"
);

const RUN_LOG_DIR = path.join(DATA_PATH, "research/run-logs");

// ── Constants ─────────────────────────────────────────────────────────────────

const FETCH_TIMEOUT_MS = 8000;

// Conservative batch cap — never run the full national index at once
export const SNAPSHOT_BATCH_SIZE = 1;

// Original trusted test institution hosts — always allowed, no discovery evidence required
const ORIGINAL_ALLOWED_HOSTS = new Set([
  "catalog.ua.edu",
  "catalog.utexas.edu",
  "catalog.asu.edu",
]);

// ── Types ─────────────────────────────────────────────────────────────────────

export interface FullChecklistEntry {
  filename: string;
  unit_id: string;
  institution_name: string;
  state: string;
  homepage_url: string | null;
  catalog_url: string | null;
  status: string;
  discovery_method: string | null;
  confidence: string | null;
  raw_storage_path: string | null;
  content_hash: string | null;
  last_researched: string | null;
  ope_id: string | null;
  catalog_year: string | null;
}

export interface SnapshotEligibility {
  eligible: boolean;
  reason: string;
}

export interface SnapshotRunResult {
  unit_id: string;
  institution_name: string;
  state: string;
  catalog_url: string | null;
  status: "success" | "failed" | "skipped";
  skip_reason: string | null;
  snapshot_path: string | null;
  content_hash: string | null;
  files_written: string[];
  checklist_updated: boolean;
  notes: string;
  eligibility_reason: string;
}

export interface SnapshotSummary {
  total_checklist: number;
  queued: number;
  partial: number;
  needs_review: number;
  blocked: number;
  failed: number;
  next_eligible: {
    unit_id: string;
    institution_name: string;
    state: string;
    catalog_url: string | null;
    eligibility_reason: string;
  } | null;
  checklist_entries: {
    unit_id: string;
    institution_name: string;
    state: string;
    status: string;
    catalog_url: string | null;
    confidence: string | null;
    eligible: boolean;
    eligibility_reason: string;
  }[];
}

// ── Frontmatter helpers ───────────────────────────────────────────────────────

function extractFmField(content: string, field: string): string | null {
  // Matches: field: 'value', field: "value", or field: bare-value
  const re = new RegExp(
    `^${field}:\\s*(?:['"](.*?)['"]|(\\S[^\\n]*?))\\s*$`,
    "m"
  );
  const m = content.match(re);
  if (!m) return null;
  const val = (m[1] ?? m[2] ?? "").trim();
  return val === "" ? null : val;
}

function yamlStr(val: string): string {
  if (/[:{}\[\]#&*!|>'"%@`]|^[-?]/.test(val)) {
    return `"${val.replace(/\\/g, "\\\\").replace(/"/g, '\\"')}"`;
  }
  return val;
}

function toSlug(name: string): string {
  return name
    .toLowerCase()
    .replace(/[^a-z0-9\s-]/g, "")
    .replace(/\s+/g, "-")
    .replace(/-+/g, "-")
    .replace(/^-|-$/g, "");
}

function stripWww(hostname: string): string {
  return hostname.replace(/^www\./, "");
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
          "PathivonResearchBot/1.0 (catalog-snapshot; research only)",
        Accept: "text/html,text/plain,*/*",
      },
      redirect: "follow",
    });
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

async function checkRobotsTxt(
  urlStr: string
): Promise<"allowed" | "disallowed" | "unknown"> {
  try {
    const parsed = new URL(urlStr);
    const robotsUrl = `${parsed.protocol}//${parsed.host}/robots.txt`;
    const res = await fetchWithTimeout(robotsUrl, FETCH_TIMEOUT_MS);
    if (!res || !res.ok) return "unknown";
    const text = await res.text();
    return isDisallowedByRobots(text, parsed.pathname) ? "disallowed" : "allowed";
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

// ── Load full checklist entries ───────────────────────────────────────────────

export function loadFullChecklistEntries(): FullChecklistEntry[] {
  if (!fs.existsSync(CHECKLIST_DIR)) return [];
  const files = fs.readdirSync(CHECKLIST_DIR).filter((f) => f.endsWith(".md"));
  const entries: FullChecklistEntry[] = [];
  for (const filename of files) {
    const content = fs.readFileSync(
      path.join(CHECKLIST_DIR, filename),
      "utf-8"
    );
    const unit_id = extractFmField(content, "unit_id");
    if (!unit_id) continue;
    entries.push({
      filename,
      unit_id,
      institution_name:
        extractFmField(content, "institution_name") ?? filename,
      state: extractFmField(content, "state") ?? "",
      homepage_url: extractFmField(content, "homepage_url"),
      catalog_url: extractFmField(content, "catalog_url"),
      status: extractFmField(content, "status") ?? "unknown",
      discovery_method: extractFmField(content, "discovery_method"),
      confidence: extractFmField(content, "confidence"),
      raw_storage_path: extractFmField(content, "raw_storage_path"),
      content_hash: extractFmField(content, "content_hash"),
      last_researched: extractFmField(content, "last_researched"),
      ope_id: extractFmField(content, "ope_id"),
      catalog_year: extractFmField(content, "catalog_year"),
    });
  }
  return entries;
}

// ── Eligibility check ─────────────────────────────────────────────────────────

export function checkEligibility(entry: FullChecklistEntry): SnapshotEligibility {
  // Status must be snapshot-eligible
  const eligibleStatuses = new Set(["queued", "failed", "stale"]);
  if (!eligibleStatuses.has(entry.status)) {
    return {
      eligible: false,
      reason: `status is "${entry.status}" — only queued/failed/stale are eligible`,
    };
  }

  // Must have a catalog_url
  if (!entry.catalog_url) {
    return {
      eligible: false,
      reason: "no catalog_url — run catalog discovery first",
    };
  }

  // Parse the URL
  let urlHost: string;
  try {
    urlHost = new URL(entry.catalog_url).hostname;
  } catch {
    return { eligible: false, reason: "catalog_url is not a valid URL" };
  }

  // Original trusted hosts — always allowed, no further evidence required
  if (ORIGINAL_ALLOWED_HOSTS.has(urlHost)) {
    return { eligible: true, reason: "original test institution (always trusted)" };
  }

  // New discovery records — require evidence from catalog discovery
  if (!entry.discovery_method) {
    return {
      eligible: false,
      reason: "no discovery_method — record needs manual review before snapshotting",
    };
  }
  if (!entry.confidence) {
    return {
      eligible: false,
      reason: "no confidence rating — mark needs-review and investigate",
    };
  }
  if (entry.confidence !== "high" && entry.confidence !== "medium") {
    return {
      eligible: false,
      reason: `confidence is "${entry.confidence}" — requires high or medium to snapshot`,
    };
  }

  // Domain must match or be a subdomain of the institution homepage domain
  if (entry.homepage_url) {
    let homepageHost: string;
    try {
      homepageHost = new URL(entry.homepage_url).hostname;
    } catch {
      return { eligible: false, reason: "homepage_url is not a valid URL" };
    }
    const homepageBase = stripWww(homepageHost);
    const catalogBase = stripWww(urlHost);
    if (catalogBase !== homepageBase && !catalogBase.endsWith(`.${homepageBase}`)) {
      return {
        eligible: false,
        reason: `catalog host "${urlHost}" is not on the institution domain "${homepageHost}" — needs manual review`,
      };
    }
  }

  return {
    eligible: true,
    reason: `discovery verified (method: ${entry.discovery_method}, confidence: ${entry.confidence})`,
  };
}

// ── Update checklist to partial ───────────────────────────────────────────────

function updateChecklistToPartial(
  filename: string,
  snapshotPath: string,
  contentHash: string,
  newNotes: string
): void {
  const filePath = path.join(CHECKLIST_DIR, filename);
  const content = fs.readFileSync(filePath, "utf-8");

  const g = (field: string) => extractFmField(content, field);

  const today = new Date().toISOString().split("T")[0];
  const sixMonths = new Date(Date.now() + 180 * 24 * 60 * 60 * 1000)
    .toISOString()
    .split("T")[0];

  const unit_id = g("unit_id") ?? "";
  const ope_id = g("ope_id");
  const institution_name = g("institution_name") ?? "";
  const state = g("state") ?? "";
  const homepage_url = g("homepage_url");
  const catalog_url = g("catalog_url") ?? "";
  const catalog_year = g("catalog_year") ?? "";
  const refresh_frequency = g("refresh_frequency") ?? "6 months";
  const discovery_method = g("discovery_method");
  const confidence = g("confidence");

  // Build fields_completed: catalog_url + source_snapshot + content_hash (+ catalog_year if present)
  const fieldsCompleted = ["catalog_url", "source_snapshot", "content_hash"];
  if (catalog_year) fieldsCompleted.push("catalog_year");

  // Missing fields: everything not yet completed
  const allMissible = [
    "catalog_year",
    "majors",
    "minors",
    "certificates",
    "concentrations_or_tracks_if_available",
    "evidence_record",
  ];
  const missingFields = allMissible.filter((f) => !fieldsCompleted.includes(f));

  const notesIndented = newNotes.replace(/\n/g, "\n  ");

  const yamlArray = (key: string, items: string[]) =>
    items.length === 0
      ? `${key}: []`
      : `${key}:\n${items.map((i) => `  - ${i}`).join("\n")}`;

  const lines = [
    `---`,
    `type: catalog-checklist-entry`,
    `unit_id: '${unit_id}'`,
    ...(ope_id ? [`ope_id: '${ope_id}'`] : []),
    `institution_name: ${yamlStr(institution_name)}`,
    `state: ${state}`,
    ...(homepage_url ? [`homepage_url: '${homepage_url}'`] : []),
    `catalog_url: '${catalog_url}'`,
    `catalog_year: '${catalog_year}'`,
    `source_read_record: ''`,
    `raw_storage_path: '${snapshotPath}'`,
    `program_output_path: ''`,
    `status: partial`,
    `last_researched: '${today}'`,
    `next_review: '${sixMonths}'`,
    `refresh_frequency: ${refresh_frequency}`,
    yamlArray("fields_completed", fieldsCompleted),
    yamlArray("missing_fields", missingFields),
    `content_hash: ${contentHash}`,
    `validation_status: partial`,
    `approved_for_product: false`,
    ...(discovery_method ? [`discovery_method: ${discovery_method}` ] : []),
    ...(confidence ? [`confidence: ${confidence}`] : []),
    `notes: >-`,
    `  ${notesIndented}`,
    `updated: '${today}'`,
    `---`,
    ``,
    `# Catalog Checklist — ${institution_name}`,
    ``,
  ];

  fs.writeFileSync(filePath, lines.join("\n"), "utf-8");
}

// ── Run log ───────────────────────────────────────────────────────────────────

function writeRunLog(result: SnapshotRunResult, startedAt: string): string {
  fs.mkdirSync(RUN_LOG_DIR, { recursive: true });
  const today = new Date().toISOString().split("T")[0];
  const filename = `catalog-runner-${today}-${result.unit_id}.json`;
  const logPath = path.join(RUN_LOG_DIR, filename);
  const log = {
    log_type: "catalog-snapshot-run",
    unit_id: result.unit_id,
    institution_name: result.institution_name,
    state: result.state,
    catalog_url: result.catalog_url,
    run_status: result.status,
    skip_reason: result.skip_reason,
    snapshot_path: result.snapshot_path,
    content_hash: result.content_hash,
    files_written: result.files_written,
    checklist_updated: result.checklist_updated,
    eligibility_reason: result.eligibility_reason,
    notes: result.notes,
    started_at: startedAt,
    completed_at: new Date().toISOString(),
    approved_for_product: false,
    program_extraction_performed: false,
  };
  fs.writeFileSync(logPath, JSON.stringify(log, null, 2), "utf-8");
  return `research/run-logs/${filename}`;
}

// ── Run snapshot ──────────────────────────────────────────────────────────────

export async function runSnapshot(
  entry: FullChecklistEntry
): Promise<SnapshotRunResult> {
  const startedAt = new Date().toISOString();
  const base = {
    unit_id: entry.unit_id,
    institution_name: entry.institution_name,
    state: entry.state,
    catalog_url: entry.catalog_url,
  };

  // Eligibility gate
  const eligibility = checkEligibility(entry);
  if (!eligibility.eligible) {
    const result: SnapshotRunResult = {
      ...base,
      status: "skipped",
      skip_reason: eligibility.reason,
      snapshot_path: null,
      content_hash: null,
      files_written: [],
      checklist_updated: false,
      notes: `Skipped: ${eligibility.reason}`,
      eligibility_reason: eligibility.reason,
    };
    writeRunLog(result, startedAt);
    return result;
  }

  const catalogUrl = entry.catalog_url!;

  // Re-check robots.txt before fetching (safety — verifies current state)
  const robotsStatus = await checkRobotsTxt(catalogUrl);
  if (robotsStatus === "disallowed") {
    const result: SnapshotRunResult = {
      ...base,
      status: "skipped",
      skip_reason: "robots.txt disallows this path",
      snapshot_path: null,
      content_hash: null,
      files_written: [],
      checklist_updated: false,
      notes: "Snapshot skipped: robots.txt currently disallows the catalog path.",
      eligibility_reason: eligibility.reason,
    };
    writeRunLog(result, startedAt);
    return result;
  }

  // Fetch homepage HTML
  const homeRes = await fetchWithTimeout(catalogUrl, FETCH_TIMEOUT_MS);
  if (!homeRes || !homeRes.ok) {
    const reason = homeRes ? `HTTP ${homeRes.status}` : "request timed out or connection refused";
    const result: SnapshotRunResult = {
      ...base,
      status: "failed",
      skip_reason: null,
      snapshot_path: null,
      content_hash: null,
      files_written: [],
      checklist_updated: false,
      notes: `Snapshot failed: homepage fetch returned ${reason}.`,
      eligibility_reason: eligibility.reason,
    };
    writeRunLog(result, startedAt);
    return result;
  }

  const homepageHtml = await homeRes.text();
  const contentHash = crypto
    .createHash("sha256")
    .update(homepageHtml)
    .digest("hex");

  // Build snapshot directory
  const slug = toSlug(entry.institution_name);
  const today = new Date().toISOString().split("T")[0];
  const snapshotRelPath = `${slug}/snapshot-${today}`;
  const snapshotDir = path.join(SNAPSHOT_BASE_DIR, snapshotRelPath);
  fs.mkdirSync(snapshotDir, { recursive: true });

  const filesWritten: string[] = [];

  // Write homepage.html
  fs.writeFileSync(path.join(snapshotDir, "homepage.html"), homepageHtml, "utf-8");
  filesWritten.push(`${snapshotRelPath}/homepage.html`);

  // Fetch and write robots.txt
  let robotsStatusCode: number | null = null;
  let robotsSaved = false;
  try {
    const parsed = new URL(catalogUrl);
    const robotsUrl = `${parsed.protocol}//${parsed.host}/robots.txt`;
    const robotsRes = await fetchWithTimeout(robotsUrl, FETCH_TIMEOUT_MS);
    if (robotsRes) {
      robotsStatusCode = robotsRes.status;
      if (robotsRes.ok) {
        fs.writeFileSync(
          path.join(snapshotDir, "robots.txt"),
          await robotsRes.text(),
          "utf-8"
        );
        filesWritten.push(`${snapshotRelPath}/robots.txt`);
        robotsSaved = true;
      } else {
        fs.writeFileSync(
          path.join(snapshotDir, "robots-note.txt"),
          `robots.txt returned HTTP ${robotsRes.status} — treated as no restrictions.`,
          "utf-8"
        );
        filesWritten.push(`${snapshotRelPath}/robots-note.txt`);
      }
    } else {
      fs.writeFileSync(
        path.join(snapshotDir, "robots-note.txt"),
        `robots.txt fetch timed out — treated as no restrictions.`,
        "utf-8"
      );
      filesWritten.push(`${snapshotRelPath}/robots-note.txt`);
    }
  } catch {
    // non-fatal
  }

  // Try sitemap.xml (best effort — no failure if missing)
  let sitemapSaved = false;
  try {
    const parsed = new URL(catalogUrl);
    const sitemapUrl = `${parsed.protocol}//${parsed.host}/sitemap.xml`;
    const sitemapRes = await fetchWithTimeout(sitemapUrl, FETCH_TIMEOUT_MS);
    if (sitemapRes && sitemapRes.ok) {
      fs.writeFileSync(
        path.join(snapshotDir, "sitemap.xml"),
        await sitemapRes.text(),
        "utf-8"
      );
      filesWritten.push(`${snapshotRelPath}/sitemap.xml`);
      sitemapSaved = true;
    }
  } catch {
    // sitemap is optional
  }

  // Write metadata.json
  const metadata = {
    institution_name: entry.institution_name,
    unit_id: entry.unit_id,
    source_url: catalogUrl,
    catalog_year: entry.catalog_year ?? "",
    date_accessed: today,
    snapshot_path: snapshotRelPath,
    content_hash: contentHash,
    robots_txt_checked: true,
    robots_txt_status: robotsStatusCode,
    robots_txt_saved: robotsSaved,
    robots_txt_allows_read: robotsStatus === "allowed",
    sitemap_checked: true,
    sitemap_saved: sitemapSaved,
    discovery_method: entry.discovery_method ?? null,
    confidence: entry.confidence ?? null,
    status: "completed",
    notes: `Snapshot captured ${today}. No program extraction — Stage 4 (Anthropic API) required.`,
  };
  fs.writeFileSync(
    path.join(snapshotDir, "metadata.json"),
    JSON.stringify(metadata, null, 2),
    "utf-8"
  );
  filesWritten.push(`${snapshotRelPath}/metadata.json`);

  // Build notes for checklist update
  const snapshotNotes = [
    `Snapshot captured ${today}.`,
    `Content hash: ${contentHash.slice(0, 16)}… (SHA-256 of homepage HTML).`,
    `Robots.txt: ${robotsStatus}.`,
    sitemapSaved ? "Sitemap saved." : "Sitemap not found.",
    `Discovery: method=${entry.discovery_method ?? "unknown"}, confidence=${entry.confidence ?? "unknown"}.`,
    `Program extraction (majors/minors/certs) requires Stage 4 — Anthropic API not yet configured.`,
  ].join(" ");

  // Update checklist record: queued → partial
  updateChecklistToPartial(
    entry.filename,
    snapshotRelPath,
    contentHash,
    snapshotNotes
  );

  const result: SnapshotRunResult = {
    ...base,
    status: "success",
    skip_reason: null,
    snapshot_path: snapshotRelPath,
    content_hash: contentHash,
    files_written: filesWritten,
    checklist_updated: true,
    notes: snapshotNotes,
    eligibility_reason: eligibility.reason,
  };
  const runLogPath = writeRunLog(result, startedAt);
  return { ...result, notes: `${result.notes} Run log: ${runLogPath}.` };
}

// ── Get snapshot summary ──────────────────────────────────────────────────────

export function getSnapshotSummary(): SnapshotSummary {
  const entries = loadFullChecklistEntries();

  const counts: Record<string, number> = {};
  for (const e of entries) {
    counts[e.status] = (counts[e.status] ?? 0) + 1;
  }

  const enriched = entries.map((e) => {
    const elig = checkEligibility(e);
    return {
      unit_id: e.unit_id,
      institution_name: e.institution_name,
      state: e.state,
      status: e.status,
      catalog_url: e.catalog_url,
      confidence: e.confidence,
      eligible: elig.eligible,
      eligibility_reason: elig.reason,
    };
  });

  const nextEntry = entries.find((e) => checkEligibility(e).eligible);
  const nextElig = nextEntry ? checkEligibility(nextEntry) : null;

  return {
    total_checklist: entries.length,
    queued: counts["queued"] ?? 0,
    partial: counts["partial"] ?? 0,
    needs_review: counts["needs-review"] ?? 0,
    blocked: counts["blocked"] ?? 0,
    failed: counts["failed"] ?? 0,
    next_eligible: nextEntry && nextElig
      ? {
          unit_id: nextEntry.unit_id,
          institution_name: nextEntry.institution_name,
          state: nextEntry.state,
          catalog_url: nextEntry.catalog_url,
          eligibility_reason: nextElig.reason,
        }
      : null,
    checklist_entries: enriched,
  };
}

// ── Get next eligible entry ───────────────────────────────────────────────────

export function getNextEligibleEntry(): FullChecklistEntry | null {
  const entries = loadFullChecklistEntries();
  return entries.find((e) => checkEligibility(e).eligible) ?? null;
}
