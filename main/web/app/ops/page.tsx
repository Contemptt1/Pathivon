import Link from "next/link";
import { EXECUTION_CONFIG, DEFAULT_BATCH_POLICY, PIPELINE_STAGES, AUTOMATION_MODE } from "@/lib/research/config";

export default function OpsOverviewPage() {
  return (
    <div>
      <div className="ops-page-header">
        <h1>Pathivon Ops</h1>
        <p>
          Automated catalog research pipeline. Processes {(6243).toLocaleString()} institutions
          end-to-end — discover → snapshot → extract → verify → product-ready.
        </p>
      </div>

      {/* Quick navigation */}
      <div style={{ display: "grid", gridTemplateColumns: "repeat(3, 1fr)", gap: "1px", background: "var(--line)", marginBottom: "2rem" }}>
        {[
          {
            href: "/ops/research/national-runner",
            label: "Catalog Runner",
            desc: "Run the full pipeline across all institutions. Start, stop, and monitor progress.",
          },
          {
            href: "/research/programs",
            label: "Catalogs",
            desc: "All product-ready program records extracted from institution catalogs.",
          },
          {
            href: "/ops/research/agent-config",
            label: "Settings",
            desc: "Automation policy, model config, and pipeline stage status.",
          },
        ].map((item) => (
          <Link
            key={item.href}
            href={item.href}
            style={{
              display: "block",
              padding: "1.25rem 1.5rem",
              background: "var(--white)",
            }}
          >
            <strong style={{ fontSize: "0.9rem", color: "var(--ink)" }}>{item.label}</strong>
            <p style={{ fontSize: "0.78rem", color: "var(--muted)", marginTop: "0.3rem" }}>{item.desc}</p>
          </Link>
        ))}
      </div>

      {/* Automation status */}
      <div className="ops-section">
        <div className="ops-section-header">
          <h2>Automation Status</h2>
          <span className={`ops-badge ${AUTOMATION_MODE ? "complete" : "not-started"}`}>
            {AUTOMATION_MODE ? "automation on" : "manual mode"}
          </span>
        </div>
        <div className="ops-section-body">
          <div className="ops-config-grid">
            <div className="ops-config-row">
              <span className="ops-config-key">automation_mode</span>
              <span className={`ops-config-value ${AUTOMATION_MODE ? "ok" : "warning"}`}>
                {String(AUTOMATION_MODE)}
              </span>
            </div>
            <div className="ops-config-row">
              <span className="ops-config-key">allow_auto_promote</span>
              <span className={`ops-config-value ${DEFAULT_BATCH_POLICY.allow_auto_promote ? "ok" : "warning"}`}>
                {String(DEFAULT_BATCH_POLICY.allow_auto_promote)}
              </span>
            </div>
            <div className="ops-config-row">
              <span className="ops-config-key">allow_full_national_run</span>
              <span className={`ops-config-value ${DEFAULT_BATCH_POLICY.allow_full_national_run ? "ok" : "warning"}`}>
                {String(DEFAULT_BATCH_POLICY.allow_full_national_run)}
              </span>
            </div>
            <div className="ops-config-row">
              <span className="ops-config-key">default_model</span>
              <span className="ops-config-value ok">{EXECUTION_CONFIG.default_model}</span>
            </div>
          </div>
        </div>
      </div>

      {/* Pipeline stages */}
      <div className="ops-section">
        <div className="ops-section-header">
          <h2>Pipeline Stages</h2>
          <span style={{ fontSize: "0.8rem", color: "var(--muted)" }}>
            {PIPELINE_STAGES.filter((s) => s.auto_promote).length} automated
          </span>
        </div>
        <div className="ops-section-body">
          <div className="ops-pipeline-stages">
            {PIPELINE_STAGES.map((stage) => (
              <div key={stage.stage_id} className="ops-pipeline-stage">
                <div className="ops-pipeline-stage-num">{stage.stage_number}</div>
                <div>
                  <div style={{ display: "flex", alignItems: "center", gap: "0.5rem" }}>
                    <span className="ops-pipeline-stage-name">{stage.name}</span>
                    <span className={`ops-badge ${stage.status}`}>{stage.status}</span>
                    {stage.auto_promote && (
                      <span className="ops-badge complete">auto</span>
                    )}
                  </div>
                  <p className="ops-pipeline-stage-desc">{stage.description}</p>
                  {stage.blocked_reason && (
                    <p style={{ fontSize: "0.75rem", color: "#dc2626", marginTop: "0.25rem" }}>
                      ⚠ {stage.blocked_reason}
                    </p>
                  )}
                </div>
              </div>
            ))}
          </div>
        </div>
      </div>
    </div>
  );
}
