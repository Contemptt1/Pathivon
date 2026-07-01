"use client";

import { useEffect, useState, useCallback, useRef } from "react";

// ── Types ─────────────────────────────────────────────────────────────────────

interface SweepProgress {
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

interface QueueSummary {
  total_known: number;
  not_started_count: number;
  product_ready_count?: number;
  promotion_candidate_ready_count: number;
  blocked_count: number;
  credential_evidence_needed_count?: number;
  failed_count: number;
  complete_for_cycle_count: number;
}

interface SweepStatus {
  progress: SweepProgress;
  queue_summary: QueueSummary | null;
}

// ── Helpers ───────────────────────────────────────────────────────────────────

function fmt(n: number | undefined): string {
  if (n === undefined) return "—";
  return n.toLocaleString();
}

function pct(a: number, total: number): string {
  if (!total) return "0%";
  return Math.round((a / total) * 100) + "%";
}

// ── Page ──────────────────────────────────────────────────────────────────────

export default function NationalRunnerPage() {
  const [status, setStatus] = useState<SweepStatus | null>(null);
  const [loadError, setLoadError] = useState<string | null>(null);
  const [actionError, setActionError] = useState<string | null>(null);
  const [actionMsg, setActionMsg] = useState<string | null>(null);
  const pollRef = useRef<ReturnType<typeof setInterval> | null>(null);

  const fetchStatus = useCallback(async () => {
    setLoadError(null);
    try {
      const res = await fetch("/api/research/national-runner/sweep-status");
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      setStatus((await res.json()) as SweepStatus);
    } catch (e) {
      setLoadError(e instanceof Error ? e.message : "Failed to load status");
    }
  }, []);

  // Poll while sweep is running
  useEffect(() => {
    fetchStatus();
  }, [fetchStatus]);

  useEffect(() => {
    if (status?.progress.running) {
      pollRef.current = setInterval(fetchStatus, 3000);
    } else {
      if (pollRef.current) clearInterval(pollRef.current);
    }
    return () => {
      if (pollRef.current) clearInterval(pollRef.current);
    };
  }, [status?.progress.running, fetchStatus]);

  async function startSweep() {
    setActionError(null);
    setActionMsg(null);
    try {
      const res = await fetch("/api/research/national-runner/start", { method: "POST" });
      const data = (await res.json()) as { started?: boolean; message?: string; error?: string };
      if (data.error) throw new Error(data.error);
      setActionMsg(data.message ?? "Sweep started.");
      await fetchStatus();
    } catch (e) {
      setActionError(e instanceof Error ? e.message : "Failed to start");
    }
  }

  async function stopSweep() {
    setActionError(null);
    setActionMsg(null);
    try {
      const res = await fetch("/api/research/national-runner/stop", { method: "POST" });
      const data = (await res.json()) as { stopped?: boolean; message?: string; error?: string };
      if (data.error) throw new Error(data.error);
      setActionMsg(data.message ?? "Sweep stopped.");
      await fetchStatus();
    } catch (e) {
      setActionError(e instanceof Error ? e.message : "Failed to stop");
    }
  }

  const progress = status?.progress;
  const queue = status?.queue_summary;
  const isRunning = progress?.running ?? false;
  const total = queue?.total_known ?? 6243;

  return (
    <div>
      {/* Header */}
      <div className="ops-page-header">
        <h1>Catalog Runner</h1>
        <p>
          Runs the full research pipeline end-to-end: discover → snapshot → extract →
          verify → auto-approve → product-ready. Processes all 6,243 institutions in the background.
        </p>
      </div>

      {loadError && (
        <div style={{
          margin: "0 0 1rem", padding: "0.75rem 1.25rem",
          background: "#fef2f2", border: "1px solid #fecaca",
          borderRadius: "8px", fontSize: "0.8rem", color: "#dc2626",
        }}>
          {loadError}
        </div>
      )}

      {/* Queue summary stats */}
      <div className="ops-stats-row">
        <div className="ops-stat-card">
          <div className="stat-label">Total Institutions</div>
          <div className="stat-value">{fmt(queue?.total_known ?? 6243)}</div>
        </div>
        <div className="ops-stat-card">
          <div className="stat-label">Not Started</div>
          <div className="stat-value">{fmt(queue?.not_started_count)}</div>
        </div>
        <div className="ops-stat-card">
          <div className="stat-label">Product Ready</div>
          <div className="stat-value" style={{ color: "#15803d" }}>
            {fmt(queue?.product_ready_count ?? 0)}
          </div>
        </div>
        <div className="ops-stat-card">
          <div className="stat-label">Awaiting Auto-Promote</div>
          <div className="stat-value">{fmt(queue?.promotion_candidate_ready_count)}</div>
        </div>
        <div className="ops-stat-card">
          <div className="stat-label">No Programs Found</div>
          <div className="stat-value" style={{ color: "var(--muted)" }}>
            {fmt(queue?.blocked_count)}
          </div>
        </div>
        <div className="ops-stat-card">
          <div className="stat-label">Failed</div>
          <div className="stat-value" style={{ color: "#dc2626" }}>
            {fmt(queue?.failed_count)}
          </div>
        </div>
      </div>

      {/* Overall progress bar */}
      {queue && (
        <div style={{ marginBottom: "1.5rem" }}>
          {(() => {
            const done = (queue.product_ready_count ?? 0) +
              queue.promotion_candidate_ready_count +
              queue.blocked_count +
              (queue.credential_evidence_needed_count ?? 0) +
              queue.failed_count +
              queue.complete_for_cycle_count;
            const pctDone = Math.round((done / total) * 100);
            return (
              <div>
                <div style={{
                  display: "flex", justifyContent: "space-between",
                  fontSize: "0.78rem", color: "var(--muted)", marginBottom: "0.4rem",
                }}>
                  <span>{done.toLocaleString()} of {total.toLocaleString()} processed</span>
                  <span>{pctDone}%</span>
                </div>
                <div style={{
                  height: "8px", background: "#e5e7eb", borderRadius: "99px", overflow: "hidden",
                }}>
                  <div style={{
                    height: "100%",
                    width: `${pctDone}%`,
                    background: "#16a34a",
                    borderRadius: "99px",
                    transition: "width 0.4s ease",
                  }} />
                </div>
              </div>
            );
          })()}
        </div>
      )}

      {/* Controls */}
      <div className="ops-section">
        <div className="ops-section-header">
          <h2>Sweep Controls</h2>
          <span className={`ops-badge ${isRunning ? "running" : "ready"}`}>
            {isRunning ? "running" : "idle"}
          </span>
        </div>
        <div className="ops-controls-row">
          <button
            className="ops-btn primary"
            onClick={startSweep}
            disabled={isRunning}
          >
            {isRunning ? "Running…" : "Run all remaining"}
          </button>
          <button
            className="ops-btn"
            onClick={stopSweep}
            disabled={!isRunning}
            style={{ color: isRunning ? "#dc2626" : undefined }}
          >
            Stop
          </button>
          <button className="ops-btn" onClick={fetchStatus}>
            Refresh
          </button>
        </div>
        <div style={{ padding: "0 1.25rem 1rem" }}>
          <p className="ops-disabled-note">
            The sweep processes institutions one at a time with a 15-second per-domain cooldown.
            6,243 institutions takes many hours. Progress persists across server restarts —
            already-complete institutions are skipped automatically.
          </p>
        </div>

        {actionError && (
          <div style={{
            margin: "0 1.25rem 1rem", padding: "0.75rem 1rem",
            background: "#fef2f2", border: "1px solid #fecaca",
            borderRadius: "8px", fontSize: "0.8rem", color: "#dc2626",
          }}>
            {actionError}
          </div>
        )}
        {actionMsg && (
          <div style={{
            margin: "0 1.25rem 1rem", padding: "0.75rem 1rem",
            background: "#f0fdf4", border: "1px solid #bbf7d0",
            borderRadius: "8px", fontSize: "0.8rem", color: "#15803d",
          }}>
            {actionMsg}
          </div>
        )}
      </div>

      {/* Live progress (visible while running) */}
      {progress && (progress.running || progress.processed > 0) && (
        <div className="ops-section">
          <div className="ops-section-header">
            <h2>Live Progress</h2>
            {progress.started_at && (
              <span style={{ fontSize: "0.75rem", color: "var(--muted)" }}>
                Started {new Date(progress.started_at).toLocaleTimeString()}
              </span>
            )}
          </div>
          <div className="ops-section-body">
            {progress.current_institution && (
              <div style={{
                marginBottom: "1rem", padding: "0.75rem 1rem",
                background: "#f0f9ff", border: "1px solid #bae6fd",
                borderRadius: "8px", fontSize: "0.85rem",
              }}>
                <span style={{ color: "var(--muted)", fontSize: "0.75rem" }}>Currently running: </span>
                <strong>{progress.current_institution}</strong>
              </div>
            )}
            <div className="ops-stats-row">
              <div className="ops-stat-card">
                <div className="stat-label">Processed this run</div>
                <div className="stat-value">{progress.processed.toLocaleString()}</div>
                <div style={{ fontSize: "0.72rem", color: "var(--muted)", marginTop: "0.2rem" }}>
                  of {progress.total.toLocaleString()} ({pct(progress.processed, progress.total)})
                </div>
              </div>
              <div className="ops-stat-card">
                <div className="stat-label">Product Ready</div>
                <div className="stat-value" style={{ color: "#15803d" }}>
                  +{progress.product_ready}
                </div>
              </div>
              <div className="ops-stat-card">
                <div className="stat-label">No Programs</div>
                <div className="stat-value" style={{ color: "var(--muted)" }}>
                  +{progress.no_candidates}
                </div>
              </div>
              <div className="ops-stat-card">
                <div className="stat-label">Failed</div>
                <div className="stat-value" style={{ color: "#dc2626" }}>
                  +{progress.failed}
                </div>
              </div>
            </div>
            {progress.error && (
              <div style={{
                marginTop: "0.75rem", padding: "0.75rem 1rem",
                background: "#fef2f2", border: "1px solid #fecaca",
                borderRadius: "8px", fontSize: "0.8rem", color: "#dc2626",
              }}>
                Last error: {progress.error}
              </div>
            )}
            {progress.stopped_at && !progress.running && (
              <div style={{
                marginTop: "0.75rem", fontSize: "0.78rem", color: "var(--muted)",
              }}>
                Stopped at {new Date(progress.stopped_at).toLocaleTimeString()}
              </div>
            )}
          </div>
        </div>
      )}

      {/* What the pipeline does */}
      <div className="ops-section">
        <div className="ops-section-header">
          <h2>Pipeline Stages</h2>
        </div>
        <div className="ops-section-body">
          <ol style={{ paddingLeft: "1.25rem", display: "grid", gap: "0.4rem" }}>
            {[
              "Stage 3 — Catalog discovery: find the official program catalog URL.",
              "Stage 3b — Snapshot: download catalog HTML and compute content hash.",
              "Stage 4 — Extraction: parse program names, types, and degree levels from catalog pages.",
              "Stage 4.5 — Credential enrichment: infer credential type from program page text where missing.",
              "Stage 5b — Deterministic verification: validate source URL, name match, domain match. No AI calls.",
              "Stage 6 — Promotion: build the list of eligible program records.",
              "Stage 7 — Auto-approve: create approval record, approve automatically (deterministic checks passed).",
              "Stage 8 — Ingest: write product-ready local dataset (not_yet_in_product_app: true).",
            ].map((stage, i) => (
              <li key={i} style={{ fontSize: "0.8rem", color: "var(--ink)" }}>{stage}</li>
            ))}
          </ol>
        </div>
      </div>
    </div>
  );
}
