// Stage 4: Program Extraction Runner
// Parses saved catalog snapshots to extract draft structured program records.
// Server-side only. Do NOT import in client components.
//
// Invariants this file enforces:
// - Never browses the web.
// - Never calls external AI APIs.
// - Never sets approved_for_product: true.
// - Never marks a record complete.
// - All output is draft only.
// - Does not overwrite or delete raw snapshots.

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

const CHECKLIST_DIR = path.join(VAULT_PATH, "context/research/catalog/checklist");
const SNAPSHOT_BASE_DIR = path.join(DATA_PATH, "research/snapshots/institution-catalogs");
const PROGRAMS_BASE_DIR = path.join(DATA_PATH, "research/processed/programs");
const RUN_LOG_DIR = path.join(DATA_PATH, "research/run-logs");

export const EXTRACTOR_VERSION = "1.0.0";
export const EXTRACTION_BATCH_SIZE = 3;

// ── Union types ───────────────────────────────────────────────────────────────

export type ExtractionStatus = "draft" | "needs-review" | "failed";
export type ExtractionConfidence = "high" | "medium" | "low";
export type ExtractedProgramType =
  | "major" | "minor" | "certificate" | "concentration" | "degree" | "other";
export type ExtractedDegreeLevel =
  | "undergraduate" | "graduate" | "certificate" | "unknown";
export type ExtractionMethod =
  | "sitemap-url-pattern" | "html-link-scan" | "visible-text-scan"
  | "wix-page-structure" | "none";

// ── Data shapes ───────────────────────────────────────────────────────────────

export interface ExtractedEvidence {
  snapshot_path: string;
  source_url: string | null;
  evidence_text: string;
  evidence_file: string;
}

export interface ExtractedProgram {
  id: string;
  program_name: string;
  program_type: ExtractedProgramType;
  degree_level: ExtractedDegreeLevel;
  department: string | null;
  college: string | null;
  evidence: ExtractedEvidence;
  extraction_confidence: ExtractionConfidence;
  extraction_status: ExtractionStatus;
  missing_fields: string[];
  notes: string;
}

export interface ExtractionOutput {
  extraction_metadata: {
    extraction_id: string;
    extracted_at: string;
    extractor_version: string;
    extraction_method: ExtractionMethod;
    snapshot_content_hash: string;
    forced: boolean;
  };
  institution_metadata: {
    institution_name: string;
    unit_id: string;
    checklist_filename: string;
    catalog_url: string | null;
    catalog_year: string | null;
    catalog_year_from_html: string | null;
  };
  source_snapshot: {
    snapshot_path: string;
    snapshot_dir: string;
    files_used: string[];
    sitemap_url_count: number | null;
    homepage_html_bytes: number | null;
  };
  program_records: ExtractedProgram[];
  warnings: string[];
  missing_fields: string[];
  extraction_statistics: {
    total_programs: number;
    by_type: Record<string, number>;
    by_level: Record<string, number>;
    high_confidence: number;
    medium_confidence: number;
    low_confidence: number;
    needs_review: number;
    draft: number;
  };
}

export interface ExtractionRunResult {
  unit_id: string;
  institution_name: string;
  state: string;
  catalog_url: string | null;
  status: "success" | "skipped" | "failed";
  skip_reason: string | null;
  extraction_method: ExtractionMethod;
  programs_found: number;
  high_confidence: number;
  medium_confidence: number;
  needs_review: number;
  output_path: string | null;
  checklist_updated: boolean;
  run_log_path: string | null;
  notes: string;
  eligibility_reason: string;
}

export interface ExtractionEligibility {
  eligible: boolean;
  reason: string;
}

export interface ExtractionChecklistEntry {
  filename: string;
  unit_id: string;
  institution_name: string;
  state: string;
  catalog_url: string | null;
  catalog_year: string | null;
  status: string;
  raw_storage_path: string | null;
  content_hash: string | null;
  program_output_path: string | null;
  last_researched: string | null;
}

export interface ProgramOutputSummary {
  institution_slug: string;
  institution_name: string;
  unit_id: string;
  catalog_url: string | null;
  catalog_year: string | null;
  catalog_year_from_html: string | null;
  extraction_method: ExtractionMethod;
  extracted_at: string;
  total_programs: number;
  by_type: Record<string, number>;
  by_level: Record<string, number>;
  high_confidence: number;
  medium_confidence: number;
  low_confidence: number;
  needs_review: number;
  draft: number;
  warnings: string[];
  output_path: string;
  snapshot_content_hash: string;
  approved_for_product: false;
}

export interface ProgramOutputsReport {
  total_institutions: number;
  total_programs: number;
  total_needs_review: number;
  by_type: Record<string, number>;
  institutions: ProgramOutputSummary[];
}

export interface ExtractionSummary {
  total_checklist: number;
  partial: number;
  extracted_draft: number;
  needs_review: number;
  extraction_failed: number;
  other_statuses: number;
  next_eligible: {
    unit_id: string;
    institution_name: string;
    state: string;
    catalog_url: string | null;
    snapshot_path: string | null;
    eligibility_reason: string;
  } | null;
  checklist_entries: {
    unit_id: string;
    institution_name: string;
    state: string;
    status: string;
    catalog_url: string | null;
    snapshot_path: string | null;
    content_hash: string | null;
    programs_found: number | null;
    last_extracted: string | null;
    output_path: string | null;
    run_log_exists: boolean;
    eligible: boolean;
    eligibility_reason: string;
  }[];
}

// ── Slug / name helpers ───────────────────────────────────────────────────────

// Known academic degree/credential acronyms that should be uppercase
const KNOWN_ACRONYMS = new Set([
  "ma", "ms", "msc", "mfa", "mba", "mpa", "mph", "msw", "phd",
  "edd", "jd", "llm", "dnp", "psyd", "dma", "dba", "mls", "mlis",
  "mla", "mhl", "msn", "ba", "bs", "bfa", "bsn", "bsw", "bsed",
  "bsba", "bsee", "bsme", "barch", "bba", "bch", "ab", "cpa",
  "rn", "lpn", "emba", "bsc",
]);

function slugToName(slug: string): string {
  return slug
    .split("-")
    .map((w) => {
      if (KNOWN_ACRONYMS.has(w.toLowerCase())) return w.toUpperCase();
      return w.charAt(0).toUpperCase() + w.slice(1);
    })
    .join(" ");
}

function toSlug(name: string): string {
  return name
    .toLowerCase()
    .replace(/[^a-z0-9\s-]/g, "")
    .replace(/\s+/g, "-")
    .replace(/-+/g, "-")
    .replace(/^-|-$/g, "");
}

// ── Frontmatter helpers ───────────────────────────────────────────────────────

function extractFmField(content: string, field: string): string | null {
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

// ── Catalog year from HTML ────────────────────────────────────────────────────
// Runs inferCatalogYearFromHtml logic inline — scans only cleaned visible text,
// never raw HTML, so CSS unicode-range artifacts (e.g. U+2013-2014) cannot
// produce false year values. See also: lib/program-extraction.ts for the
// canonical standalone version with the same algorithm.
function extractCatalogYearFromHtml(html: string): string | null {
  const visible = stripHtmlToVisibleText(html);
  const rangeMatch = visible.match(/\b(20\d{2})[-–](20)?(\d{2})\b/);
  if (rangeMatch) {
    const startYear = parseInt(rangeMatch[1], 10);
    const endSuffix = rangeMatch[3];
    const endYear =
      endSuffix.length === 4
        ? parseInt(endSuffix, 10)
        : parseInt(rangeMatch[1].slice(0, 2) + endSuffix, 10);
    const currentYear = new Date().getFullYear();
    if (startYear >= 2000 && startYear <= currentYear + 2) {
      return `${startYear}-${String(endYear).slice(-2)}`;
    }
  }
  const singleYears = visible.match(/\b20\d{2}\b/g);
  if (singleYears) {
    const currentYear = new Date().getFullYear();
    const valid = [...new Set(singleYears)]
      .map(Number)
      .filter((y) => y >= 2000 && y <= currentYear + 2)
      .sort((a, b) => a - b);
    if (valid.length >= 2) {
      return `${valid[0]}-${String(valid[valid.length - 1]).slice(-2)}`;
    }
    if (valid.length === 1) {
      const y = valid[0];
      return `${y}-${String(y + 1).slice(-2)}`;
    }
  }
  return null;
}

// ── Program deduplication key ─────────────────────────────────────────────────

function dedupKey(p: ExtractedProgram): string {
  return `${p.program_name.toLowerCase()}||${p.program_type}||${p.degree_level}`;
}

// ── Known skip segments for CourseLeaf URL paths ──────────────────────────────

const SKIP_SEGMENTS = new Set([
  "about", "courses", "academic-policies", "academic-regulations",
  "administration", "general-information", "graduate-faculty-graduate-council",
  "search", "pdf", "archive", "archives", "azindex", "homepage",
  "sitemap", "robots", "faculty", "staff", "contact",
]);

// Structural path segments (not dept names)
const STRUCTURAL_SEGMENTS = new Set([
  "degrees-and-programs", "minor-and-certificate-programs",
  "programs-and-centers", "academic-enrichment-opportunities",
  "special-academic-programs",
]);

// Undergraduate degree slug identifiers (exact match for last path segment)
const UG_DEGREE_EXACT = new Set([
  "ba", "bs", "bfa", "bsn", "bae", "barch", "bmus", "bsw", "bsed",
  "bsba", "bsee", "bsme", "bsce", "bch", "ab", "bba", "bscs",
  "bsph", "bshs", "bid", "bscj", "bss",
]);

// Undergraduate degree suffix patterns (slug ends with one of these)
const UG_DEGREE_SUFFIXES = [
  "-ba", "-bs", "-bfa", "-bsn", "-bsw", "-bsed", "-bsba",
  "-bsee", "-bsme", "-barch", "-bscs", "-bsph", "-bba",
  "-bsc", "-bmus",
];

// Graduate degree slug identifiers (exact match)
const GRAD_DEGREE_EXACT = new Set([
  "ma", "ms", "msc", "mfa", "mba", "mpa", "mph", "msw", "phd",
  "edd", "jd", "llm", "dnp", "psyd", "dma", "dba", "mls", "mlis",
  "mla", "mhl", "msn", "mfp", "mppm", "mpp",
]);

// Graduate degree suffix patterns
const GRAD_DEGREE_SUFFIXES = [
  "-phd", "-edd", "-jd", "-llm", "-dnp", "-psyd", "-dma", "-dba",
  "-ma", "-ms", "-msc", "-mfa", "-mba", "-mpa", "-mph", "-msw",
  "-mls", "-mlis", "-mla", "-mhl", "-msn", "-mfp",
];

// ── CourseLeaf URL classifier ─────────────────────────────────────────────────

function classifyCourseleafUrl(
  urlStr: string,
  snapshotPath: string
): ExtractedProgram | null {
  let pathname: string;
  try {
    pathname = new URL(urlStr).pathname;
  } catch {
    return null;
  }

  const segments = pathname.split("/").filter(Boolean);
  if (segments.length === 0) return null;

  // Skip any URL containing a known skip segment
  if (segments.some((s) => SKIP_SEGMENTS.has(s))) return null;

  const level = segments[0];

  // ── Law school: /law/{program}/ ──────────────────────────────────────────
  if (level === "law") {
    if (segments.length !== 2) return null;
    const slug = segments[1];
    if (SKIP_SEGMENTS.has(slug)) return null;

    let name: string;
    let type: ExtractedProgramType = "degree";
    if (slug === "jd") { name = "Juris Doctor"; }
    else if (slug.endsWith("-llm") || slug === "llm") {
      name = slugToName(slug.replace(/-llm$/, "").replace(/^llm$/, "Law"));
      if (slug === "llm") name = "Master of Laws";
    } else if (slug.endsWith("-certificate")) {
      name = slugToName(slug.replace(/-certificate$/, ""));
      type = "certificate";
    } else {
      name = slugToName(slug);
    }

    return {
      id: crypto.randomUUID(),
      program_name: name,
      program_type: type,
      degree_level: "graduate",
      department: "Law",
      college: "School of Law",
      evidence: {
        snapshot_path: snapshotPath,
        source_url: urlStr,
        evidence_text: `URL found in sitemap.xml: /law/${slug}/`,
        evidence_file: "sitemap.xml",
      },
      extraction_confidence: "high",
      extraction_status: "draft",
      missing_fields: [],
      notes: "",
    };
  }

  // ── Standard CourseLeaf: /undergraduate/... or /graduate/... ─────────────
  if (level !== "undergraduate" && level !== "graduate") return null;

  const degreeLevel: ExtractedDegreeLevel =
    level === "undergraduate" ? "undergraduate" : "graduate";

  // depth-3: /level/col_or_dept/program/  (short paths — certificates/minors at dept level)
  if (segments.length === 3) {
    const col = segments[1];
    const prog = segments[2];
    if (SKIP_SEGMENTS.has(col) || SKIP_SEGMENTS.has(prog)) return null;

    if (prog === "minor" || prog.endsWith("-minor")) {
      const name = prog === "minor" ? slugToName(col) : slugToName(prog.replace(/-minor$/, ""));
      return {
        id: crypto.randomUUID(),
        program_name: name,
        program_type: "minor",
        degree_level: degreeLevel,
        department: slugToName(col),
        college: slugToName(col),
        evidence: {
          snapshot_path: snapshotPath,
          source_url: urlStr,
          evidence_text: `URL found in sitemap.xml: /${level}/${col}/${prog}/`,
          evidence_file: "sitemap.xml",
        },
        extraction_confidence: "high",
        extraction_status: "draft",
        missing_fields: [],
        notes: "",
      };
    }

    if (prog.endsWith("-microcertificate") || prog.endsWith("-certificate")) {
      const stripped = prog.replace(/-microcertificate$/, "").replace(/-certificate$/, "");
      const name = slugToName(stripped);
      return {
        id: crypto.randomUUID(),
        program_name: name,
        program_type: "certificate",
        degree_level: degreeLevel,
        department: slugToName(col),
        college: slugToName(col),
        evidence: {
          snapshot_path: snapshotPath,
          source_url: urlStr,
          evidence_text: `URL found in sitemap.xml: /${level}/${col}/${prog}/`,
          evidence_file: "sitemap.xml",
        },
        extraction_confidence: "high",
        extraction_status: "draft",
        missing_fields: [],
        notes: prog.includes("microcertificate") ? "Classified as microcertificate" : "",
      };
    }

    // Graduate-specific: unknown degree-like slug at depth-3
    if (level === "graduate") {
      const gradSuffix = GRAD_DEGREE_SUFFIXES.find((s) => prog.endsWith(s));
      if (gradSuffix || GRAD_DEGREE_EXACT.has(prog)) {
        const name = gradSuffix
          ? slugToName(prog.slice(0, -gradSuffix.length))
          : slugToName(col);
        return {
          id: crypto.randomUUID(),
          program_name: name,
          program_type: "degree",
          degree_level: "graduate",
          department: slugToName(col),
          college: slugToName(col),
          evidence: {
            snapshot_path: snapshotPath,
            source_url: urlStr,
            evidence_text: `URL found in sitemap.xml: /graduate/${col}/${prog}/`,
            evidence_file: "sitemap.xml",
          },
          extraction_confidence: "high",
          extraction_status: "draft",
          missing_fields: [],
          notes: "",
        };
      }
    }

    // Otherwise: dept overview page — skip
    return null;
  }

  // depth-4: /level/college/dept/program/
  if (segments.length === 4) {
    let [, college, dept, prog] = segments;
    if (SKIP_SEGMENTS.has(college) || SKIP_SEGMENTS.has(dept) || SKIP_SEGMENTS.has(prog)) return null;

    // If dept is a structural segment, use college as dept
    if (STRUCTURAL_SEGMENTS.has(dept)) {
      dept = college;
    }

    return classifyProgramSlug(prog, dept, college, degreeLevel, snapshotPath, urlStr, "sitemap.xml");
  }

  // depth-5+: skip (too deep — sub-pages, not program listings)
  return null;
}

// ── Program slug classifier (shared by CourseLeaf + HTML scan) ────────────────

function classifyProgramSlug(
  slug: string,
  deptSlug: string,
  collegeSlug: string,
  level: ExtractedDegreeLevel,
  snapshotPath: string,
  sourceUrl: string,
  evidenceFile: string
): ExtractedProgram | null {
  if (SKIP_SEGMENTS.has(slug)) return null;

  let programName: string;
  let programType: ExtractedProgramType;
  let confidence: ExtractionConfidence = "high";
  let notes = "";
  let status: ExtractionStatus = "draft";

  // Minor patterns
  if (slug === "minor") {
    programName = slugToName(deptSlug);
    programType = "minor";
  } else if (slug.endsWith("-minor")) {
    programName = slugToName(slug.replace(/-minor$/, ""));
    programType = "minor";
  // Certificate patterns
  } else if (slug.endsWith("-microcertificate")) {
    programName = slugToName(slug.replace(/-microcertificate$/, ""));
    programType = "certificate";
    notes = "Microcertificate";
  } else if (slug.endsWith("-certificate")) {
    programName = slugToName(slug.replace(/-certificate$/, ""));
    programType = "certificate";
  } else if (level === "undergraduate" && UG_DEGREE_EXACT.has(slug)) {
    programName = slugToName(deptSlug);
    programType = "degree";
  } else if (level === "undergraduate") {
    const suf = UG_DEGREE_SUFFIXES.find((s) => slug.endsWith(s));
    if (suf) {
      programName = slugToName(slug.slice(0, -suf.length));
      programType = "degree";
    } else {
      programName = slugToName(slug);
      programType = "other";
      confidence = "medium";
      status = "needs-review";
      notes = "Program type could not be determined from URL; manual review needed";
    }
  } else if (level === "graduate" && GRAD_DEGREE_EXACT.has(slug)) {
    programName = slugToName(deptSlug);
    programType = "degree";
  } else if (level === "graduate") {
    const suf = GRAD_DEGREE_SUFFIXES.find((s) => slug.endsWith(s));
    if (suf) {
      const base = slug.slice(0, -suf.length);
      programName = slugToName(base);
      programType = "degree";
    } else {
      // Unknown graduate slug — classify as degree with medium confidence
      programName = slugToName(slug);
      programType = "degree";
      confidence = "medium";
      status = "needs-review";
      notes = "Graduate program type could not be confirmed from URL pattern";
    }
  } else {
    return null;
  }

  if (!programName || programName.trim() === "") return null;

  return {
    id: crypto.randomUUID(),
    program_name: programName,
    program_type: programType,
    degree_level: level,
    department: slugToName(deptSlug),
    college: slugToName(collegeSlug),
    evidence: {
      snapshot_path: snapshotPath,
      source_url: sourceUrl,
      evidence_text: `URL found in ${evidenceFile}: ${new URL(sourceUrl).pathname}`,
      evidence_file: evidenceFile,
    },
    extraction_confidence: confidence,
    extraction_status: status,
    missing_fields:
      (confidence as string) !== "high"
        ? ["program_type_confirmation"]
        : [],
    notes,
  };
}

// ── Ilisagvik URL classifier ──────────────────────────────────────────────────

function classifyIlisagvikUrl(
  urlStr: string,
  snapshotPath: string
): ExtractedProgram | null {
  let pathname: string;
  try {
    pathname = new URL(urlStr).pathname;
  } catch {
    return null;
  }

  const segments = pathname.replace(/\/$/, "").split("/").filter(Boolean);
  if (segments.length !== 3) return null;

  const [deptSlug, degreeTypeSlug, programSlug] = segments;
  if (SKIP_SEGMENTS.has(deptSlug)) return null;

  let programType: ExtractedProgramType;
  let degreeLevel: ExtractedDegreeLevel;
  let degreeNote = "";

  if (degreeTypeSlug === "certificate") {
    programType = "certificate";
    degreeLevel = "certificate";
  } else if (degreeTypeSlug.startsWith("associate-of-")) {
    programType = "degree";
    degreeLevel = "undergraduate";
    degreeNote = slugToName(degreeTypeSlug);
  } else if (degreeTypeSlug.startsWith("bachelor")) {
    programType = "degree";
    degreeLevel = "undergraduate";
    degreeNote = slugToName(degreeTypeSlug);
  } else {
    programType = "other";
    degreeLevel = "unknown";
    degreeNote = degreeTypeSlug;
  }

  const programName = slugToName(programSlug);
  if (!programName) return null;

  return {
    id: crypto.randomUUID(),
    program_name: programName,
    program_type: programType,
    degree_level: degreeLevel,
    department: slugToName(deptSlug),
    college: null,
    evidence: {
      snapshot_path: snapshotPath,
      source_url: urlStr,
      evidence_text: `URL found in sitemap.xml: /${deptSlug}/${degreeTypeSlug}/${programSlug}`,
      evidence_file: "sitemap.xml",
    },
    extraction_confidence: "high",
    extraction_status: "draft",
    missing_fields: [],
    notes: degreeNote ? `Degree type: ${degreeNote}` : "",
  };
}

// ── HTML link scan (fallback when sitemap is absent or sparse) ────────────────

function extractFromHtmlLinks(
  html: string,
  baseUrl: string,
  snapshotPath: string
): ExtractedProgram[] {
  const programs: ExtractedProgram[] = [];
  const seen = new Set<string>();

  // Extract all href values
  const hrefRe = /href="([^"]{5,200})"/g;
  let m: RegExpExecArray | null;
  while ((m = hrefRe.exec(html)) !== null) {
    const href = m[1];
    if (!href.startsWith("/") && !href.startsWith("http")) continue;

    // Make absolute
    let urlStr: string;
    try {
      urlStr = href.startsWith("/") ? new URL(href, baseUrl).href : href;
      // Allow apex/www subdomain variants of the base host (e.g. alaskacareercollege.edu ↔ www.alaskacareercollege.edu)
      const urlHost = new URL(urlStr).hostname.toLowerCase();
      const baseHost = new URL(baseUrl).hostname.toLowerCase();
      if (urlHost !== baseHost && !urlHost.endsWith("." + baseHost) && !baseHost.endsWith("." + urlHost)) continue;
    } catch {
      continue;
    }

    let pathname: string;
    try {
      pathname = new URL(urlStr).pathname;
    } catch {
      continue;
    }

    if (seen.has(pathname)) continue;
    seen.add(pathname);

    const segs = pathname.split("/").filter(Boolean);
    if (segs.length < 2) continue;

    // Try CourseLeaf-style URL classification
    const prog = classifyCourseleafUrl(urlStr, snapshotPath);
    if (prog) {
      prog.evidence.evidence_file = "homepage.html";
      prog.evidence.evidence_text = `Link found in homepage.html: ${pathname}`;
      prog.extraction_confidence = prog.extraction_confidence === "high"
        ? "medium" // downgrade: HTML links are less authoritative than sitemap
        : prog.extraction_confidence;
      prog.extraction_status =
        prog.extraction_confidence === "medium" ? "needs-review" : prog.extraction_status;
      programs.push(prog);
    } else {
      const genProg = classifyGenericProgramUrl(urlStr, baseUrl, snapshotPath);
      if (genProg) programs.push(genProg);
    }
  }

  return programs;
}

// ── Generic program URL classifier ───────────────────────────────────────────
// Matches URLs that are exactly one path segment deeper than the catalog index URL.
// Used as a fallback for institutions whose program pages follow /programs/{slug} patterns
// that don't match CourseLeaf or other known formats.

function classifyGenericProgramUrl(
  urlStr: string,
  catalogUrl: string,
  snapshotPath: string
): ExtractedProgram | null {
  let pathname: string;
  let catalogPath: string;
  try {
    pathname = new URL(urlStr).pathname;
    catalogPath = new URL(catalogUrl).pathname;
  } catch {
    return null;
  }

  const cleanPath = pathname.replace(/\/$/, "");
  const cleanCatalog = catalogPath.replace(/\/$/, "");

  // Must be exactly one segment deeper than the catalog index (e.g. /programs → /programs/slug)
  if (!cleanPath.startsWith(cleanCatalog + "/")) return null;
  const slug = cleanPath.slice(cleanCatalog.length + 1);
  if (!slug || slug.includes("/")) return null;

  const programName = slugToName(slug);
  const catalogBase = slugToName(cleanCatalog.split("/").filter(Boolean).pop() ?? "programs");

  return {
    id: crypto.randomUUID(),
    program_name: programName,
    program_type: "other",
    degree_level: "unknown",
    department: programName,
    college: catalogBase,
    evidence: {
      snapshot_path: snapshotPath,
      source_url: urlStr,
      evidence_text: `URL found in homepage.html: ${cleanPath}`,
      evidence_file: "homepage.html",
    },
    extraction_confidence: "medium",
    extraction_status: "needs-review",
    missing_fields: [],
    notes: "Program classification needs review from full catalog page content",
  };
}

// ── Sitemap XML parser ────────────────────────────────────────────────────────

function parseSitemapUrls(xml: string): string[] {
  const urls: string[] = [];
  const re = /<loc>(.*?)<\/loc>/g;
  let m: RegExpExecArray | null;
  while ((m = re.exec(xml)) !== null) {
    const url = m[1].trim();
    if (url.startsWith("http")) urls.push(url);
  }
  return urls;
}

// ── Detect catalog format ─────────────────────────────────────────────────────

type CatalogFormat = "courseleaf" | "ilisagvik" | "wix-spa" | "unknown";

function detectCatalogFormat(catalogUrl: string): CatalogFormat {
  try {
    const host = new URL(catalogUrl).hostname.toLowerCase();
    if (host.includes("ilisagvik.edu")) return "ilisagvik";
    if (host.includes("akbible.edu")) return "wix-spa";
    // ASU uses a different platform but we can still try URL patterns
    return "courseleaf";
  } catch {
    return "unknown";
  }
}

// ── Visible-text extraction helpers ──────────────────────────────────────────
// Canonical implementations live in lib/program-extraction.ts.
// These copies are kept here so extraction-runner.ts stays self-contained
// (avoids cross-module import resolution issues in Node CJS scripts).

export function stripHtmlToVisibleText(html: string): string {
  let text = html;
  text = text.replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi, " ");
  text = text.replace(/<style\b[^>]*>[\s\S]*?<\/style>/gi, " ");
  text = text.replace(/<svg\b[^>]*>[\s\S]*?<\/svg>/gi, " ");
  text = text.replace(/<!--[\s\S]*?-->/g, " ");
  text = text.replace(/<[^>]+>/g, " ");
  text = text
    .replace(/&amp;/gi, "&")
    .replace(/&nbsp;/gi, " ")
    .replace(/&lt;/gi, "<")
    .replace(/&gt;/gi, ">")
    .replace(/&quot;/gi, '"')
    .replace(/&#?\w+;/g, " ");
  text = text.replace(/U\+[0-9A-Fa-f]{4}(?:-[0-9A-Fa-f]{4})?/g, " ");
  text = text.replace(/\s+/g, " ").trim();
  return text;
}

const PROGRAM_NAME_STOP_WORDS = new Set([
  "the", "a", "an", "and", "or", "for", "with", "in", "at", "by",
  "from", "of", "to", "on", "your", "our", "this", "that", "which",
]);

const GENERIC_DEGREE_NAMES = new Set([
  "arts", "science", "fine arts", "business", "education", "technology",
  "engineering", "social work", "music", "applied science", "liberal arts",
]);

function cleanProgramName(raw: string | undefined): string | null {
  if (!raw) return null;
  let name = raw
    .replace(/\s+for\s+[a-z].*/i, "")
    .replace(/\s+to\s+[a-z].*/i, "")
    .replace(/\s+at\s+[a-z].*/i, "")
    .replace(/\s+by\s+[a-z].*/i, "")
    .replace(/[.,;:!?]+$/, "")
    .replace(/\s+/g, " ")
    .trim();
  if (name.length < 3) return null;
  const firstWord = name.split(" ")[0].toLowerCase();
  if (PROGRAM_NAME_STOP_WORDS.has(firstWord)) return null;
  if (GENERIC_DEGREE_NAMES.has(name.toLowerCase())) return null;
  if (/\d/.test(name)) return null;
  const words = name.toLowerCase().split(" ");
  const stopCount = words.filter((w) => PROGRAM_NAME_STOP_WORDS.has(w)).length;
  if (stopCount >= 2 && words.length <= 5) return null;
  return name;
}

export function extractProgramsFromVisibleText(
  text: string,
  snapshotPath: string,
  sourceFile: string,
  catalogUrl: string
): ExtractedProgram[] {
  const results: ExtractedProgram[] = [];
  const seen = new Set<string>();

  type PatternDef = {
    pattern: string;
    type: ExtractedProgramType;
    level: ExtractedDegreeLevel;
    nameGroup: number;
  };

  const patterns: PatternDef[] = [
    {
      pattern: String.raw`\bBachelor(?:'s)?\s+of\s+(?:Arts?|Science|Fine\s+Arts?|Music|Business|Education|Technology|Engineering|Social\s+Work)\s+in\s+([A-Z][A-Za-z ,&\/\-]{2,50})`,
      type: "degree", level: "undergraduate", nameGroup: 1,
    },
    {
      pattern: String.raw`\bBachelor(?:'s)?\s+of\s+(?!Arts?\b|Science\b|Fine\s+Arts?\b|Music\b|Business\b|Education\b|Technology\b|Engineering\b|Social\s+Work\b)([A-Z][A-Za-z ,&\/\-]{2,50})`,
      type: "degree", level: "undergraduate", nameGroup: 1,
    },
    {
      pattern: String.raw`\bAssociate(?:'s)?\s+of\s+(?:Arts?|Science|Applied\s+Science|Fine\s+Arts?)\s+in\s+([A-Z][A-Za-z ,&\/\-]{2,50})`,
      type: "degree", level: "undergraduate", nameGroup: 1,
    },
    {
      pattern: String.raw`\bAssociate(?:'s)?\s+of\s+(?!Arts?\b|Science\b|Applied\s+Science\b|Fine\s+Arts?\b)([A-Z][A-Za-z ,&\/\-]{2,50})`,
      type: "degree", level: "undergraduate", nameGroup: 1,
    },
    {
      pattern: String.raw`\bCertificate(?:\s+Program)?\s+in\s+([A-Z][A-Za-z ,&\/\-]{2,50})`,
      type: "certificate", level: "certificate", nameGroup: 1,
    },
    {
      pattern: String.raw`\bMajor\s+in\s+([A-Z][A-Za-z ,&\/\-]{2,50})`,
      type: "major", level: "undergraduate", nameGroup: 1,
    },
    {
      pattern: String.raw`\b([A-Z][A-Za-z ,&\/\-]{2,40}?)\s+Major\b`,
      type: "major", level: "undergraduate", nameGroup: 1,
    },
    {
      pattern: String.raw`\bMinor\s+in\s+([A-Z][A-Za-z ,&\/\-]{2,50})`,
      type: "minor", level: "undergraduate", nameGroup: 1,
    },
    {
      pattern: String.raw`\b([A-Z][A-Za-z ,&\/\-]{2,40}?)\s+Minor\b`,
      type: "minor", level: "undergraduate", nameGroup: 1,
    },
    {
      pattern: String.raw`\bConcentration\s+in\s+([A-Z][A-Za-z ,&\/\-]{2,50})`,
      type: "concentration", level: "undergraduate", nameGroup: 1,
    },
  ];

  for (const { pattern, type, level, nameGroup } of patterns) {
    const re = new RegExp(pattern, "g");
    let m: RegExpExecArray | null;
    while ((m = re.exec(text)) !== null) {
      const name = cleanProgramName(m[nameGroup]);
      if (!name) continue;
      const key = `${type}||${name.toLowerCase()}`;
      if (seen.has(key)) continue;
      seen.add(key);
      results.push({
        id: crypto.randomUUID(),
        program_name: name,
        program_type: type,
        degree_level: level,
        department: null,
        college: null,
        evidence: {
          snapshot_path: snapshotPath,
          source_url: catalogUrl,
          evidence_text: `Found in visible page text of ${sourceFile}: "${m[0].slice(0, 120)}"`,
          evidence_file: sourceFile,
        },
        extraction_confidence: "low",
        extraction_status: "needs-review",
        missing_fields: ["source_url_verification", "program_type_confirmation"],
        notes: "Extracted from visible page text. Requires manual review and verification.",
      });
    }
  }

  return results;
}

// ── Wix page structure extraction ─────────────────────────────────────────────

type WixProgramPattern = {
  re: RegExp;
  type: ExtractedProgramType;
  level: ExtractedDegreeLevel;
  buildName: (subject: string) => string;
};

const WIX_PAGE_TITLE_PATTERNS: WixProgramPattern[] = [
  { re: /^Degree-BA\s+(.+)$/i, type: "degree", level: "undergraduate", buildName: (s) => s.trim() },
  { re: /^Degree-BS\s+(.+)$/i, type: "degree", level: "undergraduate", buildName: (s) => s.trim() },
  { re: /^Degree-BFA\s+(.+)$/i, type: "degree", level: "undergraduate", buildName: (s) => s.trim() },
  { re: /^Degree-BBA\s+(.+)$/i, type: "degree", level: "undergraduate", buildName: (s) => s.trim() },
  { re: /^Degree-AA(?:\s+(.+))?$/i, type: "degree", level: "undergraduate", buildName: (s) => s?.trim() || "Associate of Arts" },
  { re: /^Degree-AS(?:\s+(.+))?$/i, type: "degree", level: "undergraduate", buildName: (s) => s?.trim() || "Associate of Science" },
  { re: /^Degree-Certificate\s+(.+)$/i, type: "certificate", level: "certificate", buildName: (s) => `Certificate (${s.trim()})` },
  { re: /^Degree-MA\s+(.+)$/i, type: "degree", level: "graduate", buildName: (s) => s.trim() },
  { re: /^Degree-MS\s+(.+)$/i, type: "degree", level: "graduate", buildName: (s) => s.trim() },
  { re: /^Degree-MBA(?:\s+(.+))?$/i, type: "degree", level: "graduate", buildName: (s) => s?.trim() || "Master of Business Administration" },
  { re: /^Degree-PhD\s+(.+)$/i, type: "degree", level: "graduate", buildName: (s) => s.trim() },
];

export function extractProgramsFromWixPageStructure(
  html: string,
  snapshotPath: string,
  catalogUrl: string
): ExtractedProgram[] {
  const results: ExtractedProgram[] = [];
  const seen = new Set<string>();

  const scriptRe = /<script\b[^>]*>([\s\S]*?)<\/script>/gi;
  let scriptMatch: RegExpExecArray | null;

  while ((scriptMatch = scriptRe.exec(html)) !== null) {
    const block = scriptMatch[1];
    if (!block.includes('"pageId"') || !block.includes('"title"')) continue;

    const titleRe = /"title":"((?:[^"\\]|\\.)*)"/g;
    let titleMatch: RegExpExecArray | null;

    while ((titleMatch = titleRe.exec(block)) !== null) {
      const title = titleMatch[1]
        .replace(/\\"/g, '"')
        .replace(/\\n/g, " ")
        .trim();

      if (!title || seen.has(title.toLowerCase())) continue;
      seen.add(title.toLowerCase());

      for (const { re, type, level, buildName } of WIX_PAGE_TITLE_PATTERNS) {
        const m = title.match(re);
        if (!m) continue;
        const subject = m[1] ?? "";
        const programName = buildName(subject);
        if (!programName || programName.length < 2) break;

        results.push({
          id: crypto.randomUUID(),
          program_name: programName,
          program_type: type,
          degree_level: level,
          department: null,
          college: null,
          evidence: {
            snapshot_path: snapshotPath,
            source_url: catalogUrl,
            evidence_text: `Wix page title in catalog_source.html embedded data: "${title}"`,
            evidence_file: "catalog_source.html",
          },
          extraction_confidence: "medium",
          extraction_status: "needs-review",
          missing_fields: ["source_url_verification"],
          notes: `Extracted from Wix page structure; page title: "${title}". Requires manual review.`,
        });
        break;
      }
    }
  }

  return results;
}

// ── Check if snapshot has already been extracted ──────────────────────────────

function getExistingExtractionHash(institutionSlug: string): string | null {
  const latestPath = path.join(PROGRAMS_BASE_DIR, institutionSlug, "latest.json");
  if (!fs.existsSync(latestPath)) return null;
  try {
    const data = JSON.parse(fs.readFileSync(latestPath, "utf-8")) as ExtractionOutput;
    return data.extraction_metadata?.snapshot_content_hash ?? null;
  } catch {
    return null;
  }
}

// ── Compute extraction statistics ─────────────────────────────────────────────

function computeStats(
  programs: ExtractedProgram[]
): ExtractionOutput["extraction_statistics"] {
  const by_type: Record<string, number> = {};
  const by_level: Record<string, number> = {};
  let high = 0, medium = 0, low = 0, needs_review = 0, draft = 0;

  for (const p of programs) {
    by_type[p.program_type] = (by_type[p.program_type] ?? 0) + 1;
    by_level[p.degree_level] = (by_level[p.degree_level] ?? 0) + 1;
    if (p.extraction_confidence === "high") high++;
    else if (p.extraction_confidence === "medium") medium++;
    else low++;
    if (p.extraction_status === "needs-review") needs_review++;
    else if (p.extraction_status === "draft") draft++;
  }

  return {
    total_programs: programs.length,
    by_type,
    by_level,
    high_confidence: high,
    medium_confidence: medium,
    low_confidence: low,
    needs_review,
    draft,
  };
}

// ── Update checklist record after extraction ──────────────────────────────────

function updateChecklistAfterExtraction(
  filename: string,
  programOutputPath: string,
  newStatus: string,
  extractionNotes: string,
  programsFound: number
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
  const raw_storage_path = g("raw_storage_path") ?? "";
  const content_hash = g("content_hash") ?? "";

  // Update fields based on programs found
  const baseCompleted = ["catalog_url", "source_snapshot", "content_hash"];
  if (catalog_year) baseCompleted.push("catalog_year");
  const fieldsCompleted = [...baseCompleted];
  const allMissible = [
    "catalog_year",
    "majors",
    "minors",
    "certificates",
    "concentrations_or_tracks_if_available",
    "evidence_record",
  ];

  if (programsFound > 0) {
    fieldsCompleted.push("evidence_record");
    fieldsCompleted.push("majors");
  }

  const missingFields = allMissible.filter((f) => !fieldsCompleted.includes(f));

  const yamlArray = (key: string, items: string[]) =>
    items.length === 0
      ? `${key}: []`
      : `${key}:\n${items.map((i) => `  - ${i}`).join("\n")}`;

  const notesIndented = extractionNotes.replace(/\n/g, "\n  ");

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
    `raw_storage_path: '${raw_storage_path}'`,
    `program_output_path: '${programOutputPath}'`,
    `status: ${newStatus}`,
    `last_researched: '${today}'`,
    `next_review: '${sixMonths}'`,
    `refresh_frequency: ${refresh_frequency}`,
    yamlArray("fields_completed", fieldsCompleted),
    yamlArray("missing_fields", missingFields),
    `content_hash: ${content_hash}`,
    `validation_status: partial`,
    `approved_for_product: false`,
    ...(discovery_method ? [`discovery_method: ${discovery_method}`] : []),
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

// ── Write run log ─────────────────────────────────────────────────────────────

function writeExtractionRunLog(
  result: ExtractionRunResult,
  startedAt: string
): string {
  fs.mkdirSync(RUN_LOG_DIR, { recursive: true });
  const today = new Date().toISOString().split("T")[0];
  const filename = `program-extraction-${today}-${result.unit_id}.json`;
  const logPath = path.join(RUN_LOG_DIR, filename);
  const log = {
    log_type: "program-extraction-run",
    stage: 4,
    unit_id: result.unit_id,
    institution_name: result.institution_name,
    state: result.state,
    catalog_url: result.catalog_url,
    run_status: result.status,
    skip_reason: result.skip_reason,
    extraction_method: result.extraction_method,
    programs_found: result.programs_found,
    high_confidence: result.high_confidence,
    medium_confidence: result.medium_confidence,
    needs_review: result.needs_review,
    output_path: result.output_path,
    checklist_updated: result.checklist_updated,
    eligibility_reason: result.eligibility_reason,
    notes: result.notes,
    started_at: startedAt,
    completed_at: new Date().toISOString(),
    approved_for_product: false,
    web_browsing_performed: false,
    external_api_called: false,
  };
  fs.writeFileSync(logPath, JSON.stringify(log, null, 2), "utf-8");
  return `research/run-logs/${filename}`;
}

// ── Load checklist entries for extraction ─────────────────────────────────────

export function loadExtractionChecklistEntries(): ExtractionChecklistEntry[] {
  if (!fs.existsSync(CHECKLIST_DIR)) return [];
  const files = fs.readdirSync(CHECKLIST_DIR).filter((f) => f.endsWith(".md"));
  const entries: ExtractionChecklistEntry[] = [];
  for (const filename of files) {
    const content = fs.readFileSync(path.join(CHECKLIST_DIR, filename), "utf-8");
    const unit_id = extractFmField(content, "unit_id");
    if (!unit_id) continue;
    entries.push({
      filename,
      unit_id,
      institution_name: extractFmField(content, "institution_name") ?? filename,
      state: extractFmField(content, "state") ?? "",
      catalog_url: extractFmField(content, "catalog_url"),
      catalog_year: extractFmField(content, "catalog_year"),
      status: extractFmField(content, "status") ?? "unknown",
      raw_storage_path: extractFmField(content, "raw_storage_path"),
      content_hash: extractFmField(content, "content_hash"),
      program_output_path: extractFmField(content, "program_output_path"),
      last_researched: extractFmField(content, "last_researched"),
    });
  }
  return entries;
}

// ── Eligibility check ─────────────────────────────────────────────────────────

export function checkExtractionEligibility(
  entry: ExtractionChecklistEntry,
  force = false
): ExtractionEligibility {
  // Normal run: only partial (snapshot taken, extraction not yet run)
  // Force run: also allow extracted-draft and extraction-needs-review for re-extraction
  const normalStatuses = new Set(["partial"]);
  // also accept legacy "needs-review" written by older code versions
  const forceStatuses = new Set(["partial", "extracted-draft", "extraction-needs-review", "needs-review"]);
  const allowedStatuses = force ? forceStatuses : normalStatuses;

  if (!allowedStatuses.has(entry.status)) {
    const hint = force
      ? "must be partial, extracted-draft, or extraction-needs-review"
      : "only partial records are eligible (use force=true to re-extract)";
    return {
      eligible: false,
      reason: `status is "${entry.status}" — ${hint}`,
    };
  }

  if (!entry.raw_storage_path) {
    return { eligible: false, reason: "no raw_storage_path — snapshot not taken yet" };
  }

  if (!entry.content_hash) {
    return { eligible: false, reason: "no content_hash — snapshot may be corrupt" };
  }

  const snapshotDir = path.join(SNAPSHOT_BASE_DIR, entry.raw_storage_path);
  if (!fs.existsSync(snapshotDir)) {
    return {
      eligible: false,
      reason: `snapshot directory not found: ${entry.raw_storage_path}`,
    };
  }

  const hasSitemap = fs.existsSync(path.join(snapshotDir, "sitemap.xml"));
  const hasHomepage = fs.existsSync(path.join(snapshotDir, "homepage.html"));
  const hasCatalogSource = fs.existsSync(path.join(snapshotDir, "catalog_source.html"));
  if (!hasSitemap && !hasHomepage && !hasCatalogSource) {
    return {
      eligible: false,
      reason: "snapshot has no usable content files (needs sitemap.xml, homepage.html, or catalog_source.html)",
    };
  }

  if (!force) {
    const slug = toSlug(entry.institution_name);
    const existingHash = getExistingExtractionHash(slug);
    if (existingHash && existingHash === entry.content_hash) {
      return {
        eligible: false,
        reason: `snapshot already extracted (hash: ${entry.content_hash.slice(0, 12)}…) — use force=true to re-extract`,
      };
    }
  }

  return { eligible: true, reason: "snapshot present and not yet extracted" };
}

// ── Core extraction function ──────────────────────────────────────────────────

export async function extractFromSnapshot(
  entry: ExtractionChecklistEntry,
  force = false
): Promise<ExtractionRunResult> {
  const startedAt = new Date().toISOString();
  const today = new Date().toISOString().split("T")[0];

  const base = {
    unit_id: entry.unit_id,
    institution_name: entry.institution_name,
    state: entry.state,
    catalog_url: entry.catalog_url,
  };

  const eligibility = checkExtractionEligibility(entry, force);
  if (!eligibility.eligible) {
    const result: ExtractionRunResult = {
      ...base,
      status: "skipped",
      skip_reason: eligibility.reason,
      extraction_method: "none",
      programs_found: 0,
      high_confidence: 0,
      medium_confidence: 0,
      needs_review: 0,
      output_path: null,
      checklist_updated: false,
      run_log_path: null,
      notes: `Skipped: ${eligibility.reason}`,
      eligibility_reason: eligibility.reason,
    };
    const logPath = writeExtractionRunLog(result, startedAt);
    return { ...result, run_log_path: logPath };
  }

  const snapshotDir = path.join(SNAPSHOT_BASE_DIR, entry.raw_storage_path!);
  const slug = toSlug(entry.institution_name);
  const catalogUrl = entry.catalog_url ?? "https://unknown.edu/";
  const catalogFormat = detectCatalogFormat(catalogUrl);

  const warnings: string[] = [];
  const missingFields: string[] = [];
  const filesUsed: string[] = [];

  let programs: ExtractedProgram[] = [];
  let extractionMethod: ExtractionMethod = "none";
  let sitemapUrlCount: number | null = null;
  let homepageBytes: number | null = null;

  const sitemapPath = path.join(snapshotDir, "sitemap.xml");
  const homepagePath = path.join(snapshotDir, "homepage.html");
  const catalogSourcePath = path.join(snapshotDir, "catalog_source.html");
  const hasSitemap = fs.existsSync(sitemapPath);
  const hasHomepage = fs.existsSync(homepagePath);
  const hasCatalogSource = fs.existsSync(catalogSourcePath);

  // Read homepage for catalog year (only title tag is read — safe from CSS unicode ranges)
  let homepageHtml = "";
  let catalogYearFromHtml: string | null = null;
  if (hasHomepage) {
    homepageHtml = fs.readFileSync(homepagePath, "utf-8");
    homepageBytes = Buffer.byteLength(homepageHtml, "utf-8");
    catalogYearFromHtml = extractCatalogYearFromHtml(homepageHtml);
  }
  // Fall back to catalog_source.html for year if homepage title had none
  if (!catalogYearFromHtml && hasCatalogSource) {
    const csHtml = fs.readFileSync(catalogSourcePath, "utf-8");
    catalogYearFromHtml = extractCatalogYearFromHtml(csHtml);
  }
  if (catalogYearFromHtml && entry.catalog_year && catalogYearFromHtml !== entry.catalog_year) {
    warnings.push(
      `Catalog year mismatch: checklist says "${entry.catalog_year}" but HTML title indicates "${catalogYearFromHtml}". Review required.`
    );
  }

  // ── Sitemap extraction ──────────────────────────────────────────────────────
  if (hasSitemap && catalogFormat !== "wix-spa") {
    const xml = fs.readFileSync(sitemapPath, "utf-8");
    const urls = parseSitemapUrls(xml);
    sitemapUrlCount = urls.length;
    filesUsed.push("sitemap.xml");

    if (catalogFormat === "ilisagvik") {
      extractionMethod = "sitemap-url-pattern";
      for (const url of urls) {
        const p = classifyIlisagvikUrl(url, entry.raw_storage_path!);
        if (p) programs.push(p);
      }
    } else {
      // CourseLeaf or unknown — try CourseLeaf pattern
      extractionMethod = "sitemap-url-pattern";
      for (const url of urls) {
        const p = classifyCourseleafUrl(url, entry.raw_storage_path!);
        if (p) programs.push(p);
      }

    }
  }

  // ── HTML fallback ───────────────────────────────────────────────────────────
  if (programs.length === 0 && hasHomepage && catalogFormat !== "wix-spa") {
    extractionMethod = "html-link-scan";
    filesUsed.push("homepage.html");
    programs = extractFromHtmlLinks(homepageHtml, catalogUrl, entry.raw_storage_path!);
    if (programs.length === 0) {
      const sitemapNote = hasSitemap && sitemapUrlCount && sitemapUrlCount > 0
        ? ` Sitemap was present (${sitemapUrlCount} URLs) but yielded no programs via URL patterns.`
        : "";
      warnings.push(
        `HTML link scan extracted 0 programs.${sitemapNote} The catalog homepage may require JavaScript rendering ` +
        `or the program index may be on sub-pages not captured in this snapshot.`
      );
      missingFields.push("program_listings");
    }
  }

  // ── Wix SPA extraction ─────────────────────────────────────────────────────
  if (catalogFormat === "wix-spa") {
    // Choose source HTML: prefer catalog_source.html (targeted catalog page) over homepage
    let wixSourceHtml = "";
    let wixSourceFile = "";

    if (hasCatalogSource) {
      wixSourceHtml = fs.readFileSync(catalogSourcePath, "utf-8");
      wixSourceFile = "catalog_source.html";
      filesUsed.push("catalog_source.html");
    } else if (hasHomepage) {
      wixSourceHtml = homepageHtml;
      wixSourceFile = "homepage.html";
      if (!filesUsed.includes("homepage.html")) filesUsed.push("homepage.html");
    }

    if (!wixSourceHtml) {
      extractionMethod = "none";
      warnings.push(
        "Link extraction found no usable program records. " +
        "No HTML snapshot available for Wix SPA extraction. " +
        "Source may require browser rendering or manual extraction."
      );
      missingFields.push("program_listings");
    } else {
      // Path 1: visible-text extraction
      const visibleText = stripHtmlToVisibleText(wixSourceHtml);
      const textPrograms = extractProgramsFromVisibleText(
        visibleText, entry.raw_storage_path!, wixSourceFile, catalogUrl
      );

      if (textPrograms.length > 0) {
        programs = textPrograms;
        extractionMethod = "visible-text-scan";
        warnings.push(
          `Records were extracted from visible text in ${wixSourceFile} and require normal review/verification. ` +
          `${textPrograms.length} record(s) found; confidence is low.`
        );
      } else {
        warnings.push(
          `Link extraction found no usable program records. ` +
          `Visible text extraction found no usable program records in ${wixSourceFile}.`
        );

        // Path 2: Wix embedded page structure
        const wixPrograms = extractProgramsFromWixPageStructure(
          wixSourceHtml, entry.raw_storage_path!, catalogUrl
        );

        if (wixPrograms.length > 0) {
          programs = wixPrograms;
          extractionMethod = "wix-page-structure";
          warnings.push(
            `Records were extracted from Wix page structure data in ${wixSourceFile} and require normal review/verification. ` +
            `${wixPrograms.length} record(s) found; confidence is medium.`
          );
        } else {
          extractionMethod = "none";
          warnings.push(
            "Wix page structure extraction found no usable program records. " +
            "Source may require browser rendering or manual extraction."
          );
          missingFields.push("program_listings");
        }
      }
    }
  }

  // ── Deduplicate ─────────────────────────────────────────────────────────────
  const seen = new Set<string>();
  const deduped: ExtractedProgram[] = [];
  for (const p of programs) {
    const k = dedupKey(p);
    if (!seen.has(k)) {
      seen.add(k);
      deduped.push(p);
    }
  }
  programs = deduped;

  // ── Missing fields analysis ─────────────────────────────────────────────────
  if (!entry.catalog_year && !catalogYearFromHtml) {
    missingFields.push("catalog_year");
  }

  // ── Build extraction output ─────────────────────────────────────────────────
  const extractionId = crypto.randomUUID();
  const output: ExtractionOutput = {
    extraction_metadata: {
      extraction_id: extractionId,
      extracted_at: new Date().toISOString(),
      extractor_version: EXTRACTOR_VERSION,
      extraction_method: extractionMethod,
      snapshot_content_hash: entry.content_hash!,
      forced: force,
    },
    institution_metadata: {
      institution_name: entry.institution_name,
      unit_id: entry.unit_id,
      checklist_filename: entry.filename,
      catalog_url: entry.catalog_url,
      catalog_year: entry.catalog_year,
      catalog_year_from_html: catalogYearFromHtml,
    },
    source_snapshot: {
      snapshot_path: entry.raw_storage_path!,
      snapshot_dir: snapshotDir,
      files_used: filesUsed,
      sitemap_url_count: sitemapUrlCount,
      homepage_html_bytes: homepageBytes,
    },
    program_records: programs,
    warnings,
    missing_fields: missingFields,
    extraction_statistics: computeStats(programs),
  };

  // ── Write output JSON ───────────────────────────────────────────────────────
  const institutionOutputDir = path.join(PROGRAMS_BASE_DIR, slug);
  fs.mkdirSync(institutionOutputDir, { recursive: true });

  const hashPrefix = entry.content_hash!.slice(0, 12);
  const outputFilename = `extraction-${today}-${hashPrefix}.json`;
  const outputPath = path.join(institutionOutputDir, outputFilename);
  const latestPath = path.join(institutionOutputDir, "latest.json");

  fs.writeFileSync(outputPath, JSON.stringify(output, null, 2), "utf-8");
  fs.writeFileSync(latestPath, JSON.stringify(output, null, 2), "utf-8");

  const relativeOutputPath = `research/processed/programs/${slug}/${outputFilename}`;

  // ── Update checklist ─────────────────────────────────────────────────────────
  // "extracted-draft" = extraction ran and found programs (even if some need review)
  // "extraction-needs-review" = extraction ran but found 0 programs or parsing failed
  const hasPrograms = programs.length > 0;
  const newStatus = hasPrograms ? "extracted-draft" : "extraction-needs-review";

  const notes = [
    `Stage 4 extraction ${today}.`,
    `Method: ${extractionMethod}.`,
    `Programs found: ${programs.length}.`,
    hasPrograms
      ? `High-confidence: ${output.extraction_statistics.high_confidence}, needs-review: ${output.extraction_statistics.needs_review}.`
      : "No programs extracted — check warnings in output JSON.",
    warnings.length > 0
      ? `Warnings: ${warnings.length}. See output JSON for details.`
      : "",
    `Output: ${relativeOutputPath}.`,
    "approved_for_product remains false.",
  ]
    .filter(Boolean)
    .join(" ");

  updateChecklistAfterExtraction(
    entry.filename,
    relativeOutputPath,
    newStatus,
    notes,
    programs.length
  );

  const stats = output.extraction_statistics;
  const runResult: ExtractionRunResult = {
    ...base,
    status: "success",
    skip_reason: null,
    extraction_method: extractionMethod,
    programs_found: programs.length,
    high_confidence: stats.high_confidence,
    medium_confidence: stats.medium_confidence,
    needs_review: stats.needs_review,
    output_path: relativeOutputPath,
    checklist_updated: true,
    run_log_path: null,
    notes,
    eligibility_reason: eligibility.reason,
  };

  const logPath = writeExtractionRunLog(runResult, startedAt);
  return { ...runResult, run_log_path: logPath };
}

// ── Get next eligible entry ───────────────────────────────────────────────────

export function getNextEligibleForExtraction(
  force = false
): ExtractionChecklistEntry | null {
  const entries = loadExtractionChecklistEntries();
  return entries.find((e) => checkExtractionEligibility(e, force).eligible) ?? null;
}

// ── Output path lookup ────────────────────────────────────────────────────────

function getLatestOutputMeta(
  slug: string
): { programs_found: number; last_extracted: string } | null {
  const latestPath = path.join(PROGRAMS_BASE_DIR, slug, "latest.json");
  if (!fs.existsSync(latestPath)) return null;
  try {
    const data = JSON.parse(fs.readFileSync(latestPath, "utf-8")) as ExtractionOutput;
    return {
      programs_found: data.extraction_statistics?.total_programs ?? 0,
      last_extracted: data.extraction_metadata?.extracted_at?.split("T")[0] ?? "",
    };
  } catch {
    return null;
  }
}

function getLatestRunLog(unitId: string): boolean {
  if (!fs.existsSync(RUN_LOG_DIR)) return false;
  const files = fs.readdirSync(RUN_LOG_DIR);
  return files.some(
    (f) => f.startsWith("program-extraction-") && f.includes(`-${unitId}.json`)
  );
}

// ── Get extraction summary ────────────────────────────────────────────────────

export function getExtractionSummary(): ExtractionSummary {
  const entries = loadExtractionChecklistEntries();

  let partial = 0,
    extracted_draft = 0,
    needs_review = 0,
    extraction_failed = 0,
    other_statuses = 0;

  for (const e of entries) {
    switch (e.status) {
      case "partial": partial++; break;
      case "extracted-draft": extracted_draft++; break;
      case "needs-review": needs_review++; break;
      case "extraction-failed": extraction_failed++; break;
      default: other_statuses++;
    }
  }

  const enriched = entries.map((e) => {
    const elig = checkExtractionEligibility(e, false);
    const slug = toSlug(e.institution_name);
    const meta = getLatestOutputMeta(slug);
    const runLogExists = getLatestRunLog(e.unit_id);
    return {
      unit_id: e.unit_id,
      institution_name: e.institution_name,
      state: e.state,
      status: e.status,
      catalog_url: e.catalog_url,
      snapshot_path: e.raw_storage_path,
      content_hash: e.content_hash,
      programs_found: meta?.programs_found ?? null,
      last_extracted: meta?.last_extracted ?? null,
      output_path: e.program_output_path,
      run_log_exists: runLogExists,
      eligible: elig.eligible,
      eligibility_reason: elig.reason,
    };
  });

  const nextEntry = entries.find(
    (e) => checkExtractionEligibility(e, false).eligible
  );
  const nextElig = nextEntry
    ? checkExtractionEligibility(nextEntry, false)
    : null;

  return {
    total_checklist: entries.length,
    partial,
    extracted_draft,
    needs_review,
    extraction_failed,
    other_statuses,
    next_eligible:
      nextEntry && nextElig
        ? {
            unit_id: nextEntry.unit_id,
            institution_name: nextEntry.institution_name,
            state: nextEntry.state,
            catalog_url: nextEntry.catalog_url,
            snapshot_path: nextEntry.raw_storage_path,
            eligibility_reason: nextElig.reason,
          }
        : null,
    checklist_entries: enriched,
  };
}

// ── Read all program outputs ──────────────────────────────────────────────────

// Scans PathivonData/research/processed/programs/ for all institution directories
// and returns a summary of every latest.json found.
// Read-only. Never modifies files.
export function readProgramOutputs(): ProgramOutputsReport {
  const institutions: ProgramOutputSummary[] = [];

  if (!fs.existsSync(PROGRAMS_BASE_DIR)) {
    return { total_institutions: 0, total_programs: 0, total_needs_review: 0, by_type: {}, institutions: [] };
  }

  const dirs = fs
    .readdirSync(PROGRAMS_BASE_DIR, { withFileTypes: true })
    .filter((d) => d.isDirectory())
    .map((d) => d.name);

  for (const slug of dirs) {
    const latestPath = path.join(PROGRAMS_BASE_DIR, slug, "latest.json");
    if (!fs.existsSync(latestPath)) continue;
    try {
      const data = JSON.parse(fs.readFileSync(latestPath, "utf-8")) as ExtractionOutput;
      const stats = data.extraction_statistics;
      const meta = data.extraction_metadata;
      const instMeta = data.institution_metadata;

      institutions.push({
        institution_slug: slug,
        institution_name: instMeta.institution_name,
        unit_id: instMeta.unit_id,
        catalog_url: instMeta.catalog_url,
        catalog_year: instMeta.catalog_year,
        catalog_year_from_html: instMeta.catalog_year_from_html,
        extraction_method: meta.extraction_method,
        extracted_at: meta.extracted_at,
        total_programs: stats.total_programs,
        by_type: stats.by_type ?? {},
        by_level: stats.by_level ?? {},
        high_confidence: stats.high_confidence,
        medium_confidence: stats.medium_confidence,
        low_confidence: stats.low_confidence,
        needs_review: stats.needs_review,
        draft: stats.draft,
        warnings: data.warnings ?? [],
        output_path: `research/processed/programs/${slug}/latest.json`,
        snapshot_content_hash: meta.snapshot_content_hash,
        approved_for_product: false,
      });
    } catch {
      // skip unreadable files
    }
  }

  // Aggregate totals across all institutions
  let total_programs = 0;
  let total_needs_review = 0;
  const by_type: Record<string, number> = {};

  for (const inst of institutions) {
    total_programs += inst.total_programs;
    total_needs_review += inst.needs_review;
    for (const [type, count] of Object.entries(inst.by_type)) {
      by_type[type] = (by_type[type] ?? 0) + count;
    }
  }

  return { total_institutions: institutions.length, total_programs, total_needs_review, by_type, institutions };
}
