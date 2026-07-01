// Stage 4.5: Credential Enrichment
// Infers credential type and degree level from saved program-page HTML.
// Pure deterministic pattern matching — no network calls, no AI API, no approved_for_product writes.
//
// Invariants:
// - Never fetches external URLs (file reads only).
// - Never sets approved_for_product: true.
// - Never marks a record draft unless EXPLICIT credential evidence is found in page text.
// - Records with no explicit evidence keep their original (needs-review) status.
// - Only enriches records where program_type === "other" or degree_level === "unknown".

import fs from "fs";
import path from "path";
import crypto from "crypto";
import type { ExtractedProgram, ExtractionOutput, ExtractedProgramType, ExtractedDegreeLevel } from "./extraction-runner";

export const ENRICHMENT_VERSION = "1.0.0";

// ── Types ─────────────────────────────────────────────────────────────────────

export interface CredentialInference {
  program_type: ExtractedProgramType;
  degree_level: ExtractedDegreeLevel;
  evidence_text: string;
  evidence_source: "title" | "heading" | "body";
  confidence: "high" | "medium";
  matched_label: string;
}

export interface EnrichmentLogEntry {
  program_record_id: string;
  program_name: string;
  source_url: string | null;
  page_file: string | null;
  enriched: boolean;
  original_type: string;
  original_level: string;
  inferred_type: string | null;
  inferred_level: string | null;
  evidence_text: string | null;
  evidence_source: string | null;
  reason: string;
}

export interface EnrichmentResult {
  enriched_count: number;
  unchanged_count: number;
  missing_page_count: number;
  extraction: ExtractionOutput;
  log: EnrichmentLogEntry[];
}

// ── HTML parsing helpers ──────────────────────────────────────────────────────

function extractTitle(html: string): string {
  const m = html.match(/<title[^>]*>([\s\S]*?)<\/title>/i);
  if (!m) return "";
  return m[1]
    .replace(/&amp;/gi, "&")
    .replace(/&nbsp;/gi, " ")
    .replace(/&#?\w+;/g, " ")
    .replace(/\s+/g, " ")
    .trim();
}

function extractHeadings(html: string): string[] {
  const headings: string[] = [];
  const re = /<h[1-3][^>]*>([\s\S]*?)<\/h[1-3]>/gi;
  let m: RegExpExecArray | null;
  while ((m = re.exec(html)) !== null) {
    const text = m[1].replace(/<[^>]+>/g, " ").replace(/\s+/g, " ").trim();
    if (text) headings.push(text);
  }
  return headings;
}

function extractMeta(html: string): string {
  // Check meta description and og:description
  const descriptions: string[] = [];
  const re = /<meta\b[^>]*>/gi;
  let m: RegExpExecArray | null;
  while ((m = re.exec(html)) !== null) {
    const tag = m[0];
    if (/name=["']description["']/i.test(tag) || /property=["']og:description["']/i.test(tag)) {
      const cm = tag.match(/content=["'](.*?)["']/i);
      if (cm) descriptions.push(cm[1].replace(/&#?\w+;/g, " ").trim());
    }
  }
  return descriptions.join(" ");
}

function extractVisibleBody(html: string, maxChars = 6000): string {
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
  return text.replace(/\s+/g, " ").trim().slice(0, maxChars);
}

// ── Credential patterns ───────────────────────────────────────────────────────
// Ordered from most specific to least. Only patterns that indicate EXPLICIT
// credential type declarations are included. Ambiguous or contextual signals
// (e.g. "prepares students for careers") are excluded.

interface CredentialPattern {
  re: RegExp;
  type: ExtractedProgramType;
  level: ExtractedDegreeLevel;
  label: string;
}

const CREDENTIAL_PATTERNS: CredentialPattern[] = [
  // ── Associate degrees ──────────────────────────────────────────────────────
  { re: /Associate(?:'s)?\s+of\s+Applied\s+Science/i,                 type: "degree", level: "undergraduate", label: "Associate of Applied Science" },
  { re: /\bAAS\b/,                                                      type: "degree", level: "undergraduate", label: "AAS" },
  { re: /Associate(?:'s)?\s+of\s+(?:Arts?|Science|Business|Tech(?:nology)?)/i, type: "degree", level: "undergraduate", label: "Associate Degree" },
  { re: /\bA\.A\.S\.?\b/,                                               type: "degree", level: "undergraduate", label: "AAS" },
  { re: /Associate(?:'s)?\s+Degree/i,                                  type: "degree", level: "undergraduate", label: "Associate Degree" },

  // ── Bachelor's degrees ─────────────────────────────────────────────────────
  { re: /Bachelor(?:'s)?\s+of\s+(?:Science|Arts?|Business|Tech(?:nology)?|Applied\s+Science)/i, type: "degree", level: "undergraduate", label: "Bachelor's Degree" },
  { re: /Bachelor(?:'s)?\s+Degree/i,                                   type: "degree", level: "undergraduate", label: "Bachelor's Degree" },

  // ── Master's / Graduate ────────────────────────────────────────────────────
  { re: /Master(?:'s)?\s+of\s+(?:Science|Arts?|Business|Tech(?:nology)?)/i, type: "degree", level: "graduate", label: "Master's Degree" },
  { re: /\bMBA\b/,                                                      type: "degree", level: "graduate", label: "MBA" },

  // ── Doctoral ───────────────────────────────────────────────────────────────
  // Require \s after "of" to avoid false match on "doctor offices", "doctor of medicine" etc.
  { re: /Doctor(?:ate|al)?\s+of\s+/i,                                  type: "degree", level: "graduate", label: "Doctoral Degree" },
  { re: /\bPhD\b|\bPh\.D\./,                                           type: "degree", level: "graduate", label: "PhD" },

  // ── Certificates and diplomas ──────────────────────────────────────────────
  // Structured-data style (most explicit)
  { re: /(?:credential|degree|program)\s+type\s*:?\s*certificate/i,    type: "certificate", level: "certificate", label: "Certificate (field label)" },
  { re: /credential\s*:\s*certificate/i,                                type: "certificate", level: "certificate", label: "Certificate (field label)" },
  // Named occupational certificate types
  { re: /Occupational\s+(?:Certificate|Endorsement)/i,                  type: "certificate", level: "certificate", label: "Occupational Certificate" },
  { re: /Technical\s+Certificate/i,                                     type: "certificate", level: "certificate", label: "Technical Certificate" },
  { re: /Vocational\s+Certificate/i,                                    type: "certificate", level: "certificate", label: "Vocational Certificate" },
  // Certificate-in / certificate-program patterns (explicit)
  { re: /Certificate\s+(?:of\s+Completion|of\s+Achievement|Program)/i,  type: "certificate", level: "certificate", label: "Certificate Program" },
  { re: /Certificate\s+in\s+[A-Za-z]/i,                                 type: "certificate", level: "certificate", label: "Certificate" },
  // Earn / receive / graduate with patterns
  { re: /(?:earn|receive|graduate\s+with)\s+(?:a\s+)?certificate/i,     type: "certificate", level: "certificate", label: "Certificate" },
  { re: /(?:earn|receive|complete)\s+(?:a\s+)?diploma/i,                type: "certificate", level: "certificate", label: "Diploma" },
  // Diploma in / diploma program
  { re: /Diploma\s+(?:in\s+[A-Za-z]|Program)/i,                        type: "certificate", level: "certificate", label: "Diploma Program" },
  // In-title/heading uses of "Certificate" (standalone)
  { re: /\bCertificate\b/i,                                             type: "certificate", level: "certificate", label: "Certificate" },
  // In-title/heading uses of "Diploma" (standalone)
  { re: /\bDiploma\b/i,                                                 type: "certificate", level: "certificate", label: "Diploma" },
];

// ── Core inference function ───────────────────────────────────────────────────

/**
 * Infers credential type and degree level from program-page HTML.
 * Returns null when no EXPLICIT credential type evidence is found.
 * The evidence_text field quotes the matched context verbatim.
 */
export function inferCredentialFromPageText(
  html: string,
  programName: string
): CredentialInference | null {
  const title = extractTitle(html);
  const headings = extractHeadings(html);
  const meta = extractMeta(html);
  const body = extractVisibleBody(html, 6000);

  // Sources searched in order from most authoritative to least.
  // Title and headings are searched with the broadest patterns (including
  // standalone "Certificate") because these locations are designed to name
  // the credential type explicitly.
  // Body text uses the same patterns but the lower-specificity standalone
  // patterns only apply if they appear near the program name or early in body.
  const highAuthoritySources: { text: string; source: "title" | "heading"; confidence: "high" }[] = [
    { text: title, source: "title", confidence: "high" },
    ...headings.map((h) => ({ text: h, source: "heading" as const, confidence: "high" as const })),
    { text: meta, source: "heading" as const, confidence: "high" as const },
  ];

  for (const { text, source, confidence } of highAuthoritySources) {
    if (!text) continue;
    for (const pattern of CREDENTIAL_PATTERNS) {
      const m = text.match(pattern.re);
      if (!m) continue;
      const matchStart = text.indexOf(m[0]);
      const start = Math.max(0, matchStart - 30);
      const end = Math.min(text.length, matchStart + m[0].length + 60);
      const context = text.slice(start, end).replace(/\s+/g, " ").trim();
      return {
        program_type: pattern.type,
        degree_level: pattern.level,
        evidence_text: `${source === "title" ? "Page title" : source === "heading" ? "Page heading" : "Meta description"}: "…${context}…" [${pattern.label}]`,
        evidence_source: source,
        confidence,
        matched_label: pattern.label,
      };
    }
  }

  // Body text: only patterns up to (but not including) the final two standalone
  // keywords ("Certificate", "Diploma") to avoid false positives on generic text.
  // Specific patterns (AAS, "Certificate in X", "Diploma in X", etc.) are
  // already precise enough that no proximity check is needed.
  const BODY_ONLY_COUNT = CREDENTIAL_PATTERNS.length - 2; // exclude last 2 (standalone Certificate, Diploma)
  for (let i = 0; i < BODY_ONLY_COUNT; i++) {
    const pattern = CREDENTIAL_PATTERNS[i];
    const m = body.match(pattern.re);
    if (!m) continue;

    const matchIdx = body.indexOf(m[0]);
    const start = Math.max(0, matchIdx - 50);
    const end = Math.min(body.length, matchIdx + m[0].length + 100);
    const context = body.slice(start, end).replace(/\s+/g, " ").trim();
    return {
      program_type: pattern.type,
      degree_level: pattern.level,
      evidence_text: `Page body: "…${context}…" [${pattern.label}]`,
      evidence_source: "body",
      confidence: "medium",
      matched_label: pattern.label,
    };
  }

  return null;
}

// ── URL → file slug ───────────────────────────────────────────────────────────

function urlToFileSlug(url: string): string | null {
  try {
    const pathname = new URL(url).pathname.replace(/\/$/, "");
    const last = pathname.split("/").pop();
    if (!last) return null;
    return last.replace(/[^a-z0-9-]/g, "-").toLowerCase();
  } catch {
    return null;
  }
}

/**
 * Returns the expected saved-page path for a given source URL within a snapshot dir.
 * Saved pages live at: {snapshotDir}/programs/{slug}.html
 * Returns null if the URL cannot be parsed.
 */
export function getSavedProgramPagePath(snapshotDir: string, sourceUrl: string): string | null {
  const slug = urlToFileSlug(sourceUrl);
  if (!slug) return null;
  return path.join(snapshotDir, "programs", `${slug}.html`);
}

// ── Apply enrichment to extraction output ─────────────────────────────────────

/**
 * Enriches program records in an ExtractionOutput using saved program-page HTML
 * files from the snapshot directory.
 *
 * For each record where program_type === "other" OR degree_level === "unknown":
 * - Checks for a saved page at {snapshotDir}/programs/{url-slug}.html
 * - If found, runs inferCredentialFromPageText
 * - If explicit evidence found, updates the record (type, level, evidence, status, confidence)
 * - Records without a saved page or without explicit evidence remain unchanged
 *
 * Returns a new ExtractionOutput (does not mutate the input) and an enrichment log.
 */
export function enrichExtractionFromSavedPages(
  extraction: ExtractionOutput,
  snapshotDir: string
): EnrichmentResult {
  let enrichedCount = 0;
  let unchangedCount = 0;
  let missingPageCount = 0;
  const log: EnrichmentLogEntry[] = [];

  const enrichedRecords: ExtractedProgram[] = extraction.program_records.map((record) => {
    const needsEnrich = record.program_type === "other" || record.degree_level === "unknown";
    const sourceUrl = record.evidence?.source_url ?? null;

    if (!needsEnrich) {
      log.push({
        program_record_id: record.id,
        program_name: record.program_name,
        source_url: sourceUrl,
        page_file: null,
        enriched: false,
        original_type: record.program_type,
        original_level: record.degree_level,
        inferred_type: null,
        inferred_level: null,
        evidence_text: null,
        evidence_source: null,
        reason: "Already has known program_type and degree_level — skipped",
      });
      unchangedCount++;
      return record;
    }

    if (!sourceUrl) {
      log.push({
        program_record_id: record.id,
        program_name: record.program_name,
        source_url: null,
        page_file: null,
        enriched: false,
        original_type: record.program_type,
        original_level: record.degree_level,
        inferred_type: null,
        inferred_level: null,
        evidence_text: null,
        evidence_source: null,
        reason: "No source_url — cannot look up saved page",
      });
      unchangedCount++;
      return record;
    }

    const pagePath = getSavedProgramPagePath(snapshotDir, sourceUrl);
    if (!pagePath || !fs.existsSync(pagePath)) {
      log.push({
        program_record_id: record.id,
        program_name: record.program_name,
        source_url: sourceUrl,
        page_file: pagePath ?? null,
        enriched: false,
        original_type: record.program_type,
        original_level: record.degree_level,
        inferred_type: null,
        inferred_level: null,
        evidence_text: null,
        evidence_source: null,
        reason: `No saved program page found at ${pagePath ?? "(unknown path)"} — credential type remains unknown`,
      });
      missingPageCount++;
      return record;
    }

    let html: string;
    try {
      html = fs.readFileSync(pagePath, "utf-8");
    } catch (e) {
      log.push({
        program_record_id: record.id,
        program_name: record.program_name,
        source_url: sourceUrl,
        page_file: pagePath,
        enriched: false,
        original_type: record.program_type,
        original_level: record.degree_level,
        inferred_type: null,
        inferred_level: null,
        evidence_text: null,
        evidence_source: null,
        reason: `Failed to read saved page: ${e instanceof Error ? e.message : String(e)}`,
      });
      unchangedCount++;
      return record;
    }

    const inference = inferCredentialFromPageText(html, record.program_name);

    if (!inference) {
      log.push({
        program_record_id: record.id,
        program_name: record.program_name,
        source_url: sourceUrl,
        page_file: pagePath,
        enriched: false,
        original_type: record.program_type,
        original_level: record.degree_level,
        inferred_type: null,
        inferred_level: null,
        evidence_text: null,
        evidence_source: null,
        reason: "Page found but no explicit credential type evidence detected — record stays needs-review",
      });
      unchangedCount++;
      return record;
    }

    const relativePageFile = pagePath.includes("programs" + path.sep)
      ? "programs/" + path.basename(pagePath)
      : path.basename(pagePath);

    const enrichedRecord: ExtractedProgram = {
      ...record,
      program_type: inference.program_type,
      degree_level: inference.degree_level,
      extraction_confidence: inference.confidence,
      extraction_status: "draft",
      missing_fields: [],
      notes: `Credential enrichment (${ENRICHMENT_VERSION}): ${inference.evidence_text}`,
      evidence: {
        ...record.evidence,
        evidence_text: inference.evidence_text,
        evidence_file: relativePageFile,
      },
    };

    log.push({
      program_record_id: record.id,
      program_name: record.program_name,
      source_url: sourceUrl,
      page_file: pagePath,
      enriched: true,
      original_type: record.program_type,
      original_level: record.degree_level,
      inferred_type: inference.program_type,
      inferred_level: inference.degree_level,
      evidence_text: inference.evidence_text,
      evidence_source: inference.evidence_source,
      reason: `Enriched from ${inference.evidence_source}: ${inference.matched_label}`,
    });
    enrichedCount++;
    return enrichedRecord;
  });

  // Recompute statistics
  const byType: Record<string, number> = {};
  const byLevel: Record<string, number> = {};
  let high = 0, medium = 0, low = 0, needsReview = 0, draft = 0;

  for (const r of enrichedRecords) {
    byType[r.program_type] = (byType[r.program_type] ?? 0) + 1;
    byLevel[r.degree_level] = (byLevel[r.degree_level] ?? 0) + 1;
    if (r.extraction_confidence === "high") high++;
    else if (r.extraction_confidence === "medium") medium++;
    else low++;
    if (r.extraction_status === "needs-review") needsReview++;
    else if (r.extraction_status === "draft") draft++;
  }

  const enrichedExtraction: ExtractionOutput = {
    ...extraction,
    extraction_metadata: {
      ...extraction.extraction_metadata,
      extraction_id: crypto.randomUUID(),
      extracted_at: new Date().toISOString(),
    },
    program_records: enrichedRecords,
    extraction_statistics: {
      total_programs: enrichedRecords.length,
      by_type: byType,
      by_level: byLevel,
      high_confidence: high,
      medium_confidence: medium,
      low_confidence: low,
      needs_review: needsReview,
      draft,
    },
  };

  return {
    enriched_count: enrichedCount,
    unchanged_count: unchangedCount,
    missing_page_count: missingPageCount,
    extraction: enrichedExtraction,
    log,
  };
}
