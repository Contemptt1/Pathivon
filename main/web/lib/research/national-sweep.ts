// National Sweep — processes the full institution index in the background.
// Calls runNationalBatch() one institution at a time, honouring the
// per-domain cooldown so we don't hammer any single .edu server.
//
// Usage: call startSweep() to kick off; call stopSweep() to abort.
// Progress is persisted to queue-snapshot.json after each institution so the
// sweep is resumable — restart the server and call startSweep() again.
//
// Server-side only. Do NOT import in client components.

import { loadInstitutionIndex } from "./catalog-discovery";
import { runNationalBatch, type NationalRunnerFinalState } from "./national-runner";
import fs from "fs";
import path from "path";

// ── Constants ─────────────────────────────────────────────────────────────────

// Milliseconds to wait between institutions from the same domain.
const PER_DOMAIN_COOLDOWN_MS = 15_000;

// States that indicate the institution is already fully processed — skip.
const TERMINAL_STATES = new Set<NationalRunnerFinalState>([
  "product_ready",
  "promotion_candidate_ready",
]);

// States that are retryable (not terminal, not plain not_started).
const RETRYABLE_STATES = new Set<NationalRunnerFinalState>([
  "discovery_blocked",
  "snapshot_skipped",
  "snapshot_failed",
  "extraction_skipped",
  "extraction_failed",
  "review_failed",
  "verification_failed",
  "promotion_candidates_failed",
  "no_candidates",
  "credential_evidence_needed",
]);

const MAX_RETRIES = 2;

const CWD = process.cwd();
const DATA_PATH =
  process.env.PATHIVON_DATA_PATH ?? path.join(CWD, "../../../PathivonData");
const QUEUE_SNAPSHOT_PATH = path.join(
  DATA_PATH,
  "research/national-runner/queue-snapshot.json"
);
const ATTEMPTS_PATH = path.join(
  DATA_PATH,
  "research/national-runner/attempts.json"
);

// ── Types ─────────────────────────────────────────────────────────────────────

export interface SweepProgress {
  running: boolean;
  processed: number;
  total: number;
  product_ready: number;
  promotion_candidate_ready: number;
  no_candidates: number;
  failed: number;
  current_institution: string | null;
  started_at: string | null;
  stopped_at: string | null;
  error: string | null;
}

// ── Module-level singleton ────────────────────────────────────────────────────

let sweepController: AbortController | null = null;
let sweepProgress: SweepProgress = {
  running: false,
  processed: 0,
  total: 0,
  product_ready: 0,
  promotion_candidate_ready: 0,
  no_candidates: 0,
  failed: 0,
  current_institution: null,
  started_at: null,
  stopped_at: null,
  error: null,
};

export function getSweepProgress(): SweepProgress {
  return { ...sweepProgress };
}

export function isSweepRunning(): boolean {
  return sweepProgress.running;
}

// ── Helpers ───────────────────────────────────────────────────────────────────

function loadQueueStates(): Map<string, string> {
  const map = new Map<string, string>();
  if (!fs.existsSync(QUEUE_SNAPSHOT_PATH)) return map;
  try {
    const raw = JSON.parse(fs.readFileSync(QUEUE_SNAPSHOT_PATH, "utf-8")) as {
      states?: Array<{ unit_id: string; state: string }>;
    };
    for (const s of raw.states ?? []) {
      map.set(s.unit_id, s.state);
    }
  } catch { /* ignore */ }
  return map;
}

function loadAttemptCounts(): Map<string, number> {
  const map = new Map<string, number>();
  if (!fs.existsSync(ATTEMPTS_PATH)) return map;
  try {
    const raw = JSON.parse(fs.readFileSync(ATTEMPTS_PATH, "utf-8")) as Record<
      string,
      { count: number }
    >;
    for (const [id, val] of Object.entries(raw)) {
      map.set(id, val.count ?? 0);
    }
  } catch { /* ignore */ }
  return map;
}

function extractDomain(url: string | null): string | null {
  if (!url) return null;
  try {
    return new URL(url).hostname.toLowerCase();
  } catch {
    return null;
  }
}

function delay(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

// ── Main sweep ────────────────────────────────────────────────────────────────

export async function startSweep(): Promise<{ started: boolean; reason?: string }> {
  if (sweepProgress.running) {
    return { started: false, reason: "Sweep is already running." };
  }

  const controller = new AbortController();
  sweepController = controller;

  sweepProgress = {
    running: true,
    processed: 0,
    total: 0,
    product_ready: 0,
    promotion_candidate_ready: 0,
    no_candidates: 0,
    failed: 0,
    current_institution: null,
    started_at: new Date().toISOString(),
    stopped_at: null,
    error: null,
  };

  // Run in background — do not await
  runSweepLoop(controller.signal).catch((err) => {
    sweepProgress.running = false;
    sweepProgress.error = err instanceof Error ? err.message : String(err);
  });

  return { started: true };
}

export function stopSweep(): { stopped: boolean; reason?: string } {
  if (!sweepProgress.running) {
    return { stopped: false, reason: "Sweep is not running." };
  }
  sweepController?.abort();
  sweepController = null;
  sweepProgress.running = false;
  sweepProgress.stopped_at = new Date().toISOString();
  return { stopped: true };
}

async function runSweepLoop(signal: AbortSignal): Promise<void> {
  const { institutions } = loadInstitutionIndex();
  sweepProgress.total = institutions.length;

  const lastDomainTime = new Map<string, number>();

  for (const inst of institutions) {
    if (signal.aborted) break;

    // Check queue state and retry count
    const queueStates = loadQueueStates();
    const currentState = queueStates.get(inst.unit_id);

    // Skip if already in a terminal state
    if (currentState && TERMINAL_STATES.has(currentState as NationalRunnerFinalState)) {
      sweepProgress.processed++;
      if (currentState === "product_ready") sweepProgress.product_ready++;
      if (currentState === "promotion_candidate_ready") sweepProgress.promotion_candidate_ready++;
      continue;
    }

    // Skip if past max retries for retryable failures
    if (currentState && RETRYABLE_STATES.has(currentState as NationalRunnerFinalState)) {
      const attempts = loadAttemptCounts();
      const retryCount = attempts.get(inst.unit_id) ?? 0;
      if (retryCount >= MAX_RETRIES) {
        sweepProgress.processed++;
        sweepProgress.failed++;
        continue;
      }
    }

    // Enforce per-domain cooldown
    const domain = extractDomain(inst.homepage_url);
    if (domain) {
      const lastTime = lastDomainTime.get(domain) ?? 0;
      const elapsed = Date.now() - lastTime;
      if (elapsed < PER_DOMAIN_COOLDOWN_MS) {
        const waitMs = PER_DOMAIN_COOLDOWN_MS - elapsed;
        await delay(waitMs);
        if (signal.aborted) break;
      }
    }

    sweepProgress.current_institution = inst.institution_name;

    try {
      const result = await runNationalBatch(inst.unit_id);

      sweepProgress.processed++;
      if (result.final_state === "product_ready") sweepProgress.product_ready++;
      else if (result.final_state === "promotion_candidate_ready") sweepProgress.promotion_candidate_ready++;
      else if (result.final_state === "no_candidates" || result.final_state === "credential_evidence_needed") sweepProgress.no_candidates++;
      else if (result.run_status === "failed") sweepProgress.failed++;

      if (domain) lastDomainTime.set(domain, Date.now());
    } catch (err) {
      sweepProgress.processed++;
      sweepProgress.failed++;
      if (domain) lastDomainTime.set(domain, Date.now());
    }
  }

  sweepProgress.running = false;
  sweepProgress.current_institution = null;
  sweepProgress.stopped_at = new Date().toISOString();
}
