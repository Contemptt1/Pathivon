// Stage 8: Product Dataset Ingestion
// Reads approved Stage 7 export files and converts them into product-ready local dataset files.
// Server-side only. Do NOT import in client components.
//
// Invariants:
// - Never ingests unapproved export files.
// - Never ingests export files where approval_decision !== "approved".
// - Never writes blocked records — they must not appear in Stage 7 exports.
// - Never writes to production Supabase or any external service.
// - Never creates or modifies approval records.
// - Never scrapes data or creates fake data.
// - Output is local only: PathivonData/product/programs/[slug]/
// - Every output file and record carries not_yet_in_product_app: true.

import fs from "fs";
import path from "path";
import crypto from "crypto";
import type {
  ExportFile,
  PromotionInstitutionMetadata,
} from "./program-promotion";

// ── Paths ──────────────────────────────────────────────────────────────────────

const CWD = process.cwd();

const DATA_PATH =
  process.env.PATHIVON_DATA_PATH ??
  path.join(CWD, "../../../PathivonData");

const EXPORTS_BASE_DIR = path.join(DATA_PATH, "research/exports/programs");
const PRODUCT_BASE_DIR = path.join(DATA_PATH, "product/programs");

// ── Product-ready record types ─────────────────────────────────────────────────

export interface ProductReadyRecord {
  program_record_id: string;
  institution_name: string;
  institution_slug: string;
  unit_id: string;
  catalog_year: string;
  program_name: string;
  program_type: string;
  degree_level: string;
  department: string | null;
  college: string | null;
  source_url: string;
  evidence_text: string | null;
  approval_record_path: string;
  export_file_path: string;
  imported_at: string;
  approved_for_product: true;
  not_yet_in_product_app: true;
}

export interface DatasetMetadata {
  dataset_id: string;
  stage: 8;
  created_at: string;
  institution_slug: string;
  institution_name: string;
  source_export_path: string;
  source_approval_path: string;
  source_promotion_path: string;
  export_hash: string;
  record_count: number;
  approved_for_product: true;
  not_yet_in_product_app: true;
}

export interface ProductDatasetFile {
  dataset_metadata: DatasetMetadata;
  institution_metadata: PromotionInstitutionMetadata;
  stage: 8;
  approved_for_product: true;
  not_yet_in_product_app: true;
  records: ProductReadyRecord[];
}

// ── Status types ───────────────────────────────────────────────────────────────

export interface InstitutionIngestionStatus {
  institution_slug: string;
  institution_name: string;
  unit_id: string;
  // Export state
  has_approved_export: boolean;
  export_path: string | null;
  export_record_count: number;
  export_approved_for_product: boolean;
  exported_at: string | null;
  // Import state
  is_imported: boolean;
  import_path: string | null;
  import_record_count: number;
  imported_at: string | null;
  // Readiness
  can_ingest: boolean;
  ingestion_block_reason: string | null;
  ingestion_block_reasons: string[];
}

export interface ProductIngestionStatus {
  total_institutions: number;
  total_approved_exports: number;
  total_imported: number;
  total_not_yet_imported: number;
  total_product_ready_records: number;
  institutions: InstitutionIngestionStatus[];
}

// ── File I/O ───────────────────────────────────────────────────────────────────

function readLatestExportFile(
  institutionSlug: string
): { file: ExportFile; relativePath: string; rawContent: string } | null {
  const dir = path.join(EXPORTS_BASE_DIR, institutionSlug);
  if (!fs.existsSync(dir)) return null;

  // Prefer latest.json if it exists; otherwise take the newest timestamped file.
  const allEntries = fs
    .readdirSync(dir)
    .filter((f) => f.endsWith(".json") && f !== ".gitkeep");

  const latestFile = allEntries.includes("latest.json")
    ? "latest.json"
    : allEntries.sort().reverse()[0];

  if (!latestFile) return null;

  try {
    const rawContent = fs.readFileSync(path.join(dir, latestFile), "utf-8");
    const file = JSON.parse(rawContent) as ExportFile;
    return {
      file,
      relativePath: `research/exports/programs/${institutionSlug}/${latestFile}`,
      rawContent,
    };
  } catch {
    return null;
  }
}

function readLatestProductDataset(
  institutionSlug: string
): { file: ProductDatasetFile; relativePath: string } | null {
  const dir = path.join(PRODUCT_BASE_DIR, institutionSlug);
  if (!fs.existsSync(dir)) return null;

  // Prefer latest.json (canonical pointer written by ingestApprovedExport).
  if (fs.existsSync(path.join(dir, "latest.json"))) {
    try {
      const file = JSON.parse(
        fs.readFileSync(path.join(dir, "latest.json"), "utf-8")
      ) as ProductDatasetFile;
      return { file, relativePath: `product/programs/${institutionSlug}/latest.json` };
    } catch {
      // fall through to timestamped scan
    }
  }

  const entries = fs
    .readdirSync(dir)
    .filter((f) => f.endsWith(".json") && f !== ".gitkeep" && f !== "latest.json")
    .sort()
    .reverse();

  if (entries.length === 0) return null;

  try {
    const file = JSON.parse(
      fs.readFileSync(path.join(dir, entries[0]), "utf-8")
    ) as ProductDatasetFile;
    return { file, relativePath: `product/programs/${institutionSlug}/${entries[0]}` };
  } catch {
    return null;
  }
}

// ── Validation ─────────────────────────────────────────────────────────────────

export interface IngestionValidation {
  valid: boolean;
  block_reasons: string[];
}

export function validateExportForIngestion(ef: ExportFile): IngestionValidation {
  const reasons: string[] = [];

  // Gate 1: top-level approved_for_product flag
  if (ef.approved_for_product !== true) {
    reasons.push("Export file does not have approved_for_product: true.");
  }

  // Gate 2: approval decision
  if (ef.export_metadata.approval_decision !== "approved") {
    reasons.push(
      `approval_decision is "${ef.export_metadata.approval_decision}", not "approved".`
    );
  }

  // Gate 3 & 4: source paths must be non-empty
  if (!ef.export_metadata.approval_record_path?.trim()) {
    reasons.push("Export metadata is missing a valid approval_record_path.");
  }
  if (!ef.export_metadata.source_promotion_file_path?.trim()) {
    reasons.push("Export metadata is missing a valid source_promotion_file_path.");
  }

  // Gate 5: records array must be non-empty
  if (!Array.isArray(ef.records) || ef.records.length === 0) {
    reasons.push("Export file has no records.");
  } else {
    // Gate 6: no record should be missing required fields
    const missingName = ef.records.filter((r) => !r.program_name?.trim());
    const missingType = ef.records.filter((r) => !r.program_type?.trim());
    const missingDegree = ef.records.filter((r) => !r.degree_level?.trim());
    const missingSourceUrl = ef.records.filter((r) => !r.source_url?.trim());
    const missingCatalogYear = ef.records.filter((r) => !r.catalog_year?.trim());

    if (missingName.length > 0)
      reasons.push(`${missingName.length} record(s) missing program_name.`);
    if (missingType.length > 0)
      reasons.push(`${missingType.length} record(s) missing program_type.`);
    if (missingDegree.length > 0)
      reasons.push(`${missingDegree.length} record(s) missing degree_level.`);
    if (missingSourceUrl.length > 0)
      reasons.push(`${missingSourceUrl.length} record(s) missing source_url — ingestion refused.`);
    if (missingCatalogYear.length > 0)
      reasons.push(`${missingCatalogYear.length} record(s) missing catalog_year — ingestion refused.`);
  }

  // Gate 7: blocked_records must not be present (Stage 7 export should never contain them)
  const efAny = ef as unknown as Record<string, unknown>;
  if (Array.isArray(efAny["blocked_records"]) && (efAny["blocked_records"] as unknown[]).length > 0) {
    reasons.push(
      "Export file contains blocked_records — only fully approved records may be ingested."
    );
  }

  return { valid: reasons.length === 0, block_reasons: reasons };
}

// ── Status ─────────────────────────────────────────────────────────────────────

export function getProductIngestionStatus(): ProductIngestionStatus {
  const exportSlugs: string[] = fs.existsSync(EXPORTS_BASE_DIR)
    ? fs
        .readdirSync(EXPORTS_BASE_DIR, { withFileTypes: true })
        .filter((d) => d.isDirectory())
        .map((d) => d.name)
    : [];

  const institutions: InstitutionIngestionStatus[] = [];
  let totalApprovedExports = 0;
  let totalImported = 0;
  let totalNotYetImported = 0;
  let totalProductReadyRecords = 0;

  for (const slug of exportSlugs) {
    const exportResult = readLatestExportFile(slug);
    if (!exportResult) continue;

    const { file: ef, relativePath: exportPath } = exportResult;
    const productResult = readLatestProductDataset(slug);

    const isApproved =
      ef.approved_for_product === true &&
      ef.export_metadata.approval_decision === "approved";

    if (isApproved) totalApprovedExports++;

    const isImported = !!productResult;
    if (isImported) {
      totalImported++;
      totalProductReadyRecords += productResult.file.dataset_metadata.record_count;
    } else if (isApproved) {
      totalNotYetImported++;
    }

    let canIngest = false;
    let ingestionBlockReason: string | null = null;
    let ingestionBlockReasons: string[] = [];

    if (!isApproved) {
      ingestionBlockReason =
        "Export is not approved. approved_for_product must be true and approval_decision must be approved.";
      ingestionBlockReasons = [ingestionBlockReason];
    } else if (isImported) {
      ingestionBlockReason =
        "Already imported. Delete the product dataset file to re-ingest.";
      ingestionBlockReasons = [ingestionBlockReason];
    } else {
      const validation = validateExportForIngestion(ef);
      if (!validation.valid) {
        ingestionBlockReasons = validation.block_reasons;
        ingestionBlockReason = validation.block_reasons.join(" ");
      } else {
        canIngest = true;
      }
    }

    institutions.push({
      institution_slug: slug,
      institution_name: ef.institution_metadata.institution_name,
      unit_id: ef.institution_metadata.unit_id,
      has_approved_export: isApproved,
      export_path: exportPath,
      export_record_count: ef.records.length,
      export_approved_for_product: ef.approved_for_product === true,
      exported_at: ef.export_metadata.exported_at,
      is_imported: isImported,
      import_path: productResult?.relativePath ?? null,
      import_record_count: productResult?.file.dataset_metadata.record_count ?? 0,
      imported_at: productResult?.file.dataset_metadata.created_at ?? null,
      can_ingest: canIngest,
      ingestion_block_reason: ingestionBlockReason,
      ingestion_block_reasons: ingestionBlockReasons,
    });
  }

  return {
    total_institutions: institutions.length,
    total_approved_exports: totalApprovedExports,
    total_imported: totalImported,
    total_not_yet_imported: totalNotYetImported,
    total_product_ready_records: totalProductReadyRecords,
    institutions,
  };
}

// ── Ingest ─────────────────────────────────────────────────────────────────────

export interface IngestResult {
  success: boolean;
  dataset_path: string | null;
  latest_path: string | null;
  ingested_count: number;
  error: string | null;
  block_reason: string | null;
  block_reasons: string[];
}

export function ingestApprovedExport(institutionSlug: string): IngestResult {
  const exportResult = readLatestExportFile(institutionSlug);
  if (!exportResult) {
    const msg = `No export file found for "${institutionSlug}". Run Stage 7 export first.`;
    return { success: false, dataset_path: null, latest_path: null, ingested_count: 0, error: null, block_reason: msg, block_reasons: [msg] };
  }

  const { file: ef, relativePath: exportRelPath, rawContent } = exportResult;

  // Block if already imported
  const existing = readLatestProductDataset(institutionSlug);
  if (existing) {
    const msg = `Already imported — ${existing.relativePath}. Delete the product dataset file to re-ingest.`;
    return { success: false, dataset_path: existing.relativePath, latest_path: null, ingested_count: 0, error: null, block_reason: msg, block_reasons: ["Already imported."] };
  }

  // Run all validation gates
  const validation = validateExportForIngestion(ef);
  if (!validation.valid) {
    return {
      success: false,
      dataset_path: null,
      latest_path: null,
      ingested_count: 0,
      error: null,
      block_reason: "Ingestion refused: " + validation.block_reasons.join(" "),
      block_reasons: validation.block_reasons,
    };
  }

  // Compute export hash (SHA-256 of raw export file bytes)
  const exportHash = crypto.createHash("sha256").update(rawContent, "utf-8").digest("hex").slice(0, 12);

  const now = new Date().toISOString();
  const approvalRecordPath = ef.export_metadata.approval_record_path;
  const promotionPath = ef.export_metadata.source_promotion_file_path;

  // Build product-ready records — only records passing all field checks
  const productRecords: ProductReadyRecord[] = ef.records
    .filter(
      (r) =>
        r.program_name?.trim() &&
        r.program_type?.trim() &&
        r.degree_level?.trim() &&
        r.source_url?.trim() &&
        r.catalog_year?.trim()
    )
    .map((r) => ({
      program_record_id: r.program_record_id,
      institution_name: ef.institution_metadata.institution_name,
      institution_slug: institutionSlug,
      unit_id: ef.institution_metadata.unit_id,
      catalog_year: r.catalog_year!,
      program_name: r.program_name,
      program_type: r.program_type,
      degree_level: r.degree_level,
      department: r.department ?? null,
      college: r.college ?? null,
      source_url: r.source_url!,
      evidence_text: r.evidence_text ?? null,
      approval_record_path: approvalRecordPath,
      export_file_path: exportRelPath,
      imported_at: now,
      approved_for_product: true as const,
      not_yet_in_product_app: true as const,
    }));

  if (productRecords.length === 0) {
    const msg = "No records passed all field checks. All records were missing required fields.";
    return { success: false, dataset_path: null, latest_path: null, ingested_count: 0, error: null, block_reason: msg, block_reasons: [msg] };
  }

  const datasetId = crypto.randomUUID();
  const datasetFile: ProductDatasetFile = {
    dataset_metadata: {
      dataset_id: datasetId,
      stage: 8,
      created_at: now,
      institution_slug: institutionSlug,
      institution_name: ef.institution_metadata.institution_name,
      source_export_path: exportRelPath,
      source_approval_path: approvalRecordPath,
      source_promotion_path: promotionPath,
      export_hash: exportHash,
      record_count: productRecords.length,
      approved_for_product: true,
      not_yet_in_product_app: true,
    },
    institution_metadata: ef.institution_metadata,
    stage: 8,
    approved_for_product: true,
    not_yet_in_product_app: true,
    records: productRecords,
  };

  const dateStamp = now.slice(0, 10);
  const timestampedName = `dataset-${dateStamp}-${exportHash}.json`;
  const dir = path.join(PRODUCT_BASE_DIR, institutionSlug);
  fs.mkdirSync(dir, { recursive: true });

  const content = JSON.stringify(datasetFile, null, 2);
  fs.writeFileSync(path.join(dir, timestampedName), content, "utf-8");
  fs.writeFileSync(path.join(dir, "latest.json"), content, "utf-8");

  const timestampedRelPath = `product/programs/${institutionSlug}/${timestampedName}`;
  const latestRelPath = `product/programs/${institutionSlug}/latest.json`;

  return {
    success: true,
    dataset_path: timestampedRelPath,
    latest_path: latestRelPath,
    ingested_count: productRecords.length,
    error: null,
    block_reason: null,
    block_reasons: [],
  };
}
