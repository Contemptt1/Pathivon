"use client";

import { useEffect, useState, useCallback } from "react";
import type { ProgramOutputsReport } from "@/lib/research/extraction-runner";

function fmt(n: number): string {
  return n.toLocaleString();
}

const TYPE_ORDER = ["degree", "major", "minor", "certificate", "certification", "concentration", "track", "other"];

export default function ResearchProgramsPage() {
  const [report, setReport] = useState<ProgramOutputsReport | null>(null);
  const [loadError, setLoadError] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);

  const fetchReport = useCallback(async () => {
    setLoadError(null);
    setLoading(true);
    try {
      const res = await fetch("/api/research/program-extraction/outputs");
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      setReport((await res.json()) as ProgramOutputsReport);
    } catch (e) {
      setLoadError(e instanceof Error ? e.message : "Failed to load");
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    fetchReport();
  }, [fetchReport]);

  const activeTypes = report
    ? TYPE_ORDER.filter((t) => (report.by_type[t] ?? 0) > 0)
    : [];

  const hasData = !loading && report && report.total_institutions > 0;

  return (
    <div>
      <div className="ops-page-header">
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "flex-start" }}>
          <div>
            <h1>Program Output</h1>
            <p>
              Draft program records extracted from saved catalog snapshots (Stage 4).
              All records are draft only — none are approved for product use without
              explicit founder review and sign-off.
            </p>
          </div>
          <button className="ops-btn" onClick={fetchReport} disabled={loading} style={{ marginTop: "0.25rem" }}>
            {loading ? "Loading…" : "Refresh"}
          </button>
        </div>
      </div>

      {/* Draft-only notice */}
      <div style={{
        margin: "0 0 1.5rem",
        padding: "0.75rem 1.25rem",
        background: "#f0f9ff",
        border: "1px solid #bae6fd",
        borderRadius: "8px",
        fontSize: "0.8rem",
        color: "#0369a1",
        lineHeight: 1.6,
      }}>
        <strong>Draft output only.</strong>{" "}
        Records shown here are extraction drafts from Stage 4.{" "}
        <strong>approved_for_product is false on all records.</strong>{" "}
        Approval requires Stage 5 validation and Stage 7 founder sign-off.
        To run an extraction, go to{" "}
        <a href="/research/program-extraction" style={{ color: "var(--navy)", fontWeight: 600 }}>
          Program Extraction Runner
        </a>.
      </div>

      {loadError && (
        <div style={{
          padding: "0.75rem 1.25rem", marginBottom: "1rem",
          background: "#fef2f2", border: "1px solid #fecaca",
          borderRadius: "8px", fontSize: "0.8rem", color: "#dc2626",
        }}>
          Error loading output data: {loadError}
        </div>
      )}

      {/* Aggregate stats */}
      <div className="ops-stats-row">
        <div className="ops-stat-card">
          <div className="stat-label">Total Output Files</div>
          <div className="stat-value">{loading ? "—" : fmt(report?.total_institutions ?? 0)}</div>
        </div>
        <div className="ops-stat-card">
          <div className="stat-label">Total Draft Programs</div>
          <div className="stat-value">{loading ? "—" : fmt(report?.total_programs ?? 0)}</div>
        </div>
        <div className="ops-stat-card">
          <div className="stat-label">Needs Review</div>
          <div className="stat-value">{loading ? "—" : fmt(report?.total_needs_review ?? 0)}</div>
        </div>
        <div className="ops-stat-card">
          <div className="stat-label">Approved for Product</div>
          <div className="stat-value" style={{ color: "#dc2626" }}>0</div>
        </div>
        {activeTypes.map((type) => (
          <div key={type} className="ops-stat-card">
            <div className="stat-label" style={{ textTransform: "capitalize" }}>{type}</div>
            <div className="stat-value">{loading ? "—" : fmt(report?.by_type[type] ?? 0)}</div>
          </div>
        ))}
      </div>

      {/* Institution summaries */}
      <div className="ops-section">
        <div className="ops-section-header">
          <h2>Institution Summaries</h2>
          {hasData && (
            <span style={{ fontSize: "0.78rem", color: "var(--muted)" }}>
              {report.total_institutions} institution{report.total_institutions !== 1 ? "s" : ""} ·{" "}
              {fmt(report.total_programs)} programs
            </span>
          )}
        </div>

        {loading ? (
          <div className="ops-section-body">
            <p style={{ fontSize: "0.85rem", color: "var(--muted)" }}>Loading…</p>
          </div>
        ) : !hasData ? (
          <div className="ops-section-body">
            <div className="ops-empty-state">
              <p className="empty-label">No extraction output found</p>
              <p>
                No program output files exist yet in PathivonData. Run a Stage 4 extraction from the{" "}
                <a href="/research/program-extraction" style={{ color: "var(--navy)", fontWeight: 600 }}>
                  Program Extraction Runner
                </a>{" "}
                to generate draft records from saved catalog snapshots.
              </p>
            </div>
          </div>
        ) : (
          <table className="ops-table">
            <thead>
              <tr>
                <th>Institution</th>
                <th>Extracted</th>
                <th>Total Programs</th>
                <th>High Conf.</th>
                <th>Needs Review</th>
                <th>By Type</th>
                <th>Extraction Timestamp</th>
                <th>Output Path</th>
                <th>approved_for_product</th>
              </tr>
            </thead>
            <tbody>
              {report.institutions.map((inst) => (
                <tr key={inst.institution_slug}>
                  <td>
                    <div style={{ fontWeight: 500 }}>{inst.institution_name}</div>
                    <div style={{ fontSize: "0.73rem", color: "var(--muted)" }}>
                      UNITID {inst.unit_id}
                      {inst.catalog_year && ` · ${inst.catalog_year}`}
                      {inst.catalog_year_from_html &&
                        inst.catalog_year_from_html !== inst.catalog_year && (
                          <span style={{ color: "#d97706" }}>
                            {" "}(HTML title: {inst.catalog_year_from_html})
                          </span>
                        )}
                    </div>
                    {inst.warnings.length > 0 && (
                      <div style={{ fontSize: "0.7rem", color: "#d97706", marginTop: "0.15rem" }}>
                        ⚠ {inst.warnings[0]}
                      </div>
                    )}
                  </td>
                  <td style={{ fontSize: "0.73rem", color: "var(--muted)" }}>
                    {inst.extracted_at.split("T")[0]}
                  </td>
                  <td style={{
                    fontWeight: 600,
                    color: inst.total_programs > 0 ? "#15803d" : "var(--muted)",
                  }}>
                    {fmt(inst.total_programs)}
                  </td>
                  <td style={{ color: "#15803d", fontSize: "0.85rem" }}>
                    {fmt(inst.high_confidence)}
                  </td>
                  <td style={{
                    fontSize: "0.85rem",
                    color: inst.needs_review > 0 ? "#d97706" : "var(--muted)",
                    fontWeight: inst.needs_review > 0 ? 600 : 400,
                  }}>
                    {fmt(inst.needs_review)}
                  </td>
                  <td style={{ fontSize: "0.73rem" }}>
                    {Object.entries(inst.by_type)
                      .sort(([, a], [, b]) => b - a)
                      .map(([type, count]) => (
                        <span key={type} style={{ marginRight: "0.4rem" }}>
                          <span style={{ color: "var(--muted)" }}>{type}: </span>
                          <strong style={{ color: "var(--ink)" }}>{count}</strong>
                        </span>
                      ))}
                  </td>
                  <td style={{ fontSize: "0.73rem", color: "var(--muted)" }}>
                    {inst.extracted_at.replace("T", " ").slice(0, 19)} UTC
                  </td>
                  <td style={{
                    fontSize: "0.7rem", color: "var(--navy)",
                    wordBreak: "break-all", maxWidth: "200px",
                  }}>
                    {inst.output_path}
                  </td>
                  <td>
                    <span style={{ fontSize: "0.73rem", color: "#dc2626", fontWeight: 600 }}>
                      false
                    </span>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </div>

      {/* By-type breakdown (aggregate) */}
      {hasData && Object.keys(report.by_type).length > 0 && (
        <div className="ops-section">
          <div className="ops-section-header">
            <h2>Program Counts by Type</h2>
          </div>
          <div className="ops-section-body">
            <div style={{ display: "flex", flexWrap: "wrap", gap: "1rem" }}>
              {Object.entries(report.by_type)
                .sort(([, a], [, b]) => b - a)
                .map(([type, count]) => (
                  <div key={type} style={{
                    padding: "0.75rem 1.25rem",
                    background: "var(--paper)",
                    borderRadius: "8px",
                    border: "1px solid var(--line)",
                    minWidth: "100px",
                    textAlign: "center",
                  }}>
                    <div style={{ fontSize: "1.5rem", fontWeight: 700, color: "var(--ink)" }}>
                      {fmt(count)}
                    </div>
                    <div style={{ fontSize: "0.75rem", color: "var(--muted)", textTransform: "capitalize", marginTop: "0.2rem" }}>
                      {type}
                    </div>
                  </div>
                ))}
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
