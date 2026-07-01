// lib/program-extraction.ts
// Focused extraction helpers: visible-text cleaning, catalog-year inference,
// program-record extraction from visible text, and Wix page-structure parsing.
//
// Server-side only. Do NOT import in client components.
// Invariants:
// - Never calls external APIs.
// - Never sets approved_for_product: true.
// - All records produced are draft / needs-review only.

import crypto from "crypto";

// ── Types ─────────────────────────────────────────────────────────────────────

export type ExtractedProgramType =
  | "major" | "minor" | "certificate" | "concentration" | "degree" | "other";

export type ExtractedDegreeLevel =
  | "undergraduate" | "graduate" | "certificate" | "unknown";

export type ExtractionConfidence = "high" | "medium" | "low";
export type ExtractionStatus = "draft" | "needs-review" | "failed";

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

// ── HTML → visible text ───────────────────────────────────────────────────────

/**
 * Strips all script, style, SVG, HTML tags, and known noise patterns from raw
 * HTML and returns the remaining visible text.  Critically, this removes CSS
 * unicode-range declarations such as `U+2013-2014` that are frequently found in
 * Wix/font-face definitions and that naive year-inference regex would otherwise
 * misread as the year range 2013–2014.
 */
export function extractVisibleText(html: string): string {
  let text = html;
  // Remove script blocks first (largest source of noise)
  text = text.replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi, " ");
  // Remove style/CSS blocks
  text = text.replace(/<style\b[^>]*>[\s\S]*?<\/style>/gi, " ");
  // Remove SVG blobs
  text = text.replace(/<svg\b[^>]*>[\s\S]*?<\/svg>/gi, " ");
  // Remove HTML comments
  text = text.replace(/<!--[\s\S]*?-->/g, " ");
  // Remove remaining HTML tags
  text = text.replace(/<[^>]+>/g, " ");
  // Decode basic HTML entities
  text = text
    .replace(/&amp;/gi, "&")
    .replace(/&nbsp;/gi, " ")
    .replace(/&lt;/gi, "<")
    .replace(/&gt;/gi, ">")
    .replace(/&quot;/gi, '"')
    .replace(/&#?\w+;/g, " ");
  // Strip CSS unicode-range tokens (e.g. U+2013-2014, U+0020-007E)
  text = text.replace(/U\+[0-9A-Fa-f]{4}(?:-[0-9A-Fa-f]{4})?/g, " ");
  // Collapse whitespace
  return text.replace(/\s+/g, " ").trim();
}

// ── Catalog year inference ────────────────────────────────────────────────────

/**
 * Infers a catalog year string (e.g. "2024-25") from visible page text.
 *
 * Operates on cleaned visible text only — never on raw HTML — so CSS
 * unicode-range patterns such as U+2013-2014 cannot produce false year values.
 * If no plausible academic-year range is found, returns null.
 */
export function inferCatalogYearFromHtml(html: string): string | null {
  // Strip all scripts/styles/tags first so we only scan user-visible copy
  const visible = extractVisibleText(html);

  // Look for explicit year-range patterns like "2024-2025" or "2024-25"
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

  // Fallback: single 4-digit year in visible text that looks like a catalog year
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

// ── Program-name cleanup ──────────────────────────────────────────────────────

const STOP_WORDS = new Set([
  "the", "a", "an", "and", "or", "for", "with", "in", "at", "by",
  "from", "of", "to", "on", "your", "our", "this", "that", "which",
]);

const GENERIC_DEGREE_TYPES = new Set([
  "arts", "science", "fine arts", "business", "education", "technology",
  "engineering", "social work", "music", "applied science", "liberal arts",
]);

function cleanName(raw: string | undefined): string | null {
  if (!raw) return null;
  let name = raw
    // Trim at lowercase sentence-continuation words that bleed past the real name
    .replace(/\s+for\s+[a-z].*/i, "")
    .replace(/\s+to\s+[a-z].*/i, "")
    .replace(/\s+at\s+[a-z].*/i, "")
    .replace(/\s+by\s+[a-z].*/i, "")
    .replace(/[.,;:!?]+$/, "")
    .replace(/\s+/g, " ")
    .trim();
  if (name.length < 3) return null;
  if (STOP_WORDS.has(name.split(" ")[0].toLowerCase())) return null;
  if (GENERIC_DEGREE_TYPES.has(name.toLowerCase())) return null;
  // Reject if it contains digits (course codes, years)
  if (/\d/.test(name)) return null;
  // Reject if too many stop words inside (marketing copy)
  const words = name.toLowerCase().split(" ");
  const stopCount = words.filter((w) => STOP_WORDS.has(w)).length;
  if (stopCount >= 2 && words.length <= 5) return null;
  return name;
}

// ── Visible-text program extraction ──────────────────────────────────────────

interface PatternDef {
  pattern: string;
  type: ExtractedProgramType;
  level: ExtractedDegreeLevel;
  nameGroup: number;
}

const TEXT_PATTERNS: PatternDef[] = [
  // "Bachelor of Arts/Science/etc. in [SUBJECT]"
  {
    pattern: String.raw`\bBachelor(?:'s)?\s+of\s+(?:Arts?|Science|Fine\s+Arts?|Music|Business|Education|Technology|Engineering|Social\s+Work)\s+in\s+([A-Z][A-Za-z ,&\/\-]{2,50})`,
    type: "degree", level: "undergraduate", nameGroup: 1,
  },
  // "Bachelor of [SUBJECT]" — not preceded by a generic degree type
  {
    pattern: String.raw`\bBachelor(?:'s)?\s+of\s+(?!Arts?\b|Science\b|Fine\s+Arts?\b|Music\b|Business\b|Education\b|Technology\b|Engineering\b|Social\s+Work\b)([A-Z][A-Za-z ,&\/\-]{2,50})`,
    type: "degree", level: "undergraduate", nameGroup: 1,
  },
  // "Associate of Arts/Science in [SUBJECT]"
  {
    pattern: String.raw`\bAssociate(?:'s)?\s+of\s+(?:Arts?|Science|Applied\s+Science|Fine\s+Arts?)\s+in\s+([A-Z][A-Za-z ,&\/\-]{2,50})`,
    type: "degree", level: "undergraduate", nameGroup: 1,
  },
  // "Associate of [SUBJECT]"
  {
    pattern: String.raw`\bAssociate(?:'s)?\s+of\s+(?!Arts?\b|Science\b|Applied\s+Science\b|Fine\s+Arts?\b)([A-Z][A-Za-z ,&\/\-]{2,50})`,
    type: "degree", level: "undergraduate", nameGroup: 1,
  },
  // "Certificate in [SUBJECT]"
  {
    pattern: String.raw`\bCertificate(?:\s+Program)?\s+in\s+([A-Z][A-Za-z ,&\/\-]{2,50})`,
    type: "certificate", level: "certificate", nameGroup: 1,
  },
  // "Major in [SUBJECT]"
  {
    pattern: String.raw`\bMajor\s+in\s+([A-Z][A-Za-z ,&\/\-]{2,50})`,
    type: "major", level: "undergraduate", nameGroup: 1,
  },
  // "[SUBJECT] Major"
  {
    pattern: String.raw`\b([A-Z][A-Za-z ,&\/\-]{2,40}?)\s+Major\b`,
    type: "major", level: "undergraduate", nameGroup: 1,
  },
  // "Minor in [SUBJECT]"
  {
    pattern: String.raw`\bMinor\s+in\s+([A-Z][A-Za-z ,&\/\-]{2,50})`,
    type: "minor", level: "undergraduate", nameGroup: 1,
  },
  // "[SUBJECT] Minor"
  {
    pattern: String.raw`\b([A-Z][A-Za-z ,&\/\-]{2,40}?)\s+Minor\b`,
    type: "minor", level: "undergraduate", nameGroup: 1,
  },
  // "Concentration in [SUBJECT]"
  {
    pattern: String.raw`\bConcentration\s+in\s+([A-Z][A-Za-z ,&\/\-]{2,50})`,
    type: "concentration", level: "undergraduate", nameGroup: 1,
  },
];

/**
 * Extracts conservative program records from cleaned visible-text content.
 * Input must already be stripped of scripts/styles via extractVisibleText().
 * Returns only low-confidence, needs-review records — never approved ones.
 */
export function extractProgramsFromText(
  visibleText: string,
  snapshotPath: string,
  sourceFile: string,
  catalogUrl: string
): ExtractedProgram[] {
  const results: ExtractedProgram[] = [];
  const seen = new Set<string>();

  for (const { pattern, type, level, nameGroup } of TEXT_PATTERNS) {
    const re = new RegExp(pattern, "g");
    let m: RegExpExecArray | null;
    while ((m = re.exec(visibleText)) !== null) {
      const name = cleanName(m[nameGroup]);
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

// ── Wix page-structure extraction ─────────────────────────────────────────────

type WixPat = {
  re: RegExp;
  type: ExtractedProgramType;
  level: ExtractedDegreeLevel;
  buildName: (subject: string) => string;
};

const WIX_PATTERNS: WixPat[] = [
  { re: /^Degree-BA\s+(.+)$/i,  type: "degree",      level: "undergraduate", buildName: (s) => s.trim() },
  { re: /^Degree-BS\s+(.+)$/i,  type: "degree",      level: "undergraduate", buildName: (s) => s.trim() },
  { re: /^Degree-BFA\s+(.+)$/i, type: "degree",      level: "undergraduate", buildName: (s) => s.trim() },
  { re: /^Degree-BBA\s+(.+)$/i, type: "degree",      level: "undergraduate", buildName: (s) => s.trim() },
  { re: /^Degree-AA(?:\s+(.+))?$/i, type: "degree",  level: "undergraduate", buildName: (s) => s?.trim() || "Associate of Arts" },
  { re: /^Degree-AS(?:\s+(.+))?$/i, type: "degree",  level: "undergraduate", buildName: (s) => s?.trim() || "Associate of Science" },
  { re: /^Degree-Certificate\s+(.+)$/i, type: "certificate", level: "certificate", buildName: (s) => `Certificate (${s.trim()})` },
  { re: /^Degree-MA\s+(.+)$/i,  type: "degree",      level: "graduate",      buildName: (s) => s.trim() },
  { re: /^Degree-MS\s+(.+)$/i,  type: "degree",      level: "graduate",      buildName: (s) => s.trim() },
  { re: /^Degree-MBA(?:\s+(.+))?$/i, type: "degree", level: "graduate",      buildName: (s) => s?.trim() || "Master of Business Administration" },
  { re: /^Degree-PhD\s+(.+)$/i, type: "degree",      level: "graduate",      buildName: (s) => s.trim() },
];

/**
 * Scans raw HTML for Wix site-structure JSON embedded in <script> blocks and
 * extracts program records from page titles matching known degree-page naming
 * conventions (e.g. "Degree-BA Biblical Studies", "Degree-Certificate 1 year").
 *
 * Returns medium-confidence, needs-review records. Never approves anything.
 */
export function extractProgramsFromWixStructure(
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
    // Only process blocks containing Wix page-structure JSON markers
    if (!block.includes('"pageId"') || !block.includes('"title"')) continue;

    const titleRe = /"title":"((?:[^"\\]|\\.)*)"/g;
    let tm: RegExpExecArray | null;

    while ((tm = titleRe.exec(block)) !== null) {
      const title = tm[1].replace(/\\"/g, '"').replace(/\\n/g, " ").trim();
      if (!title || seen.has(title.toLowerCase())) continue;
      seen.add(title.toLowerCase());

      for (const { re, type, level, buildName } of WIX_PATTERNS) {
        const m = title.match(re);
        if (!m) continue;
        const programName = buildName(m[1] ?? "");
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
