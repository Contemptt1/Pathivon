import {
  EXECUTION_CONFIG,
  DEFAULT_BATCH_POLICY,
  PIPELINE_STAGES,
  FORBIDDEN_AGENT_ACTIONS,
} from "@/lib/research/config";

export default function AgentConfigPage() {
  return (
    <div>
      <div className="ops-page-header">
        <h1>Agent Execution Config</h1>
        <p>Research agent model, limits, and behavior policy. Controls must be changed in config — not from this UI.</p>
      </div>

      <div className="ops-section">
        <div className="ops-section-header">
          <h2>Model Configuration</h2>
          <span className="ops-badge not-started">Agent Disabled</span>
        </div>
        <div className="ops-section-body">
          <div className="ops-config-grid">
            <div className="ops-config-row">
              <span className="ops-config-key">provider</span>
              <span className="ops-config-value">{EXECUTION_CONFIG.provider}</span>
            </div>
            <div className="ops-config-row">
              <span className="ops-config-key">default_model</span>
              <span className="ops-config-value ok">{EXECUTION_CONFIG.default_model}</span>
            </div>
            <div className="ops-config-row">
              <span className="ops-config-key">fallback_model</span>
              <span className="ops-config-value none">none — no fallback configured</span>
            </div>
            <div className="ops-config-row">
              <span className="ops-config-key">escalation_model</span>
              <span className="ops-config-value none">none — no escalation model</span>
            </div>
            <div className="ops-config-row">
              <span className="ops-config-key">escalation_behavior</span>
              <span className="ops-config-value warning">{EXECUTION_CONFIG.escalation_behavior}</span>
            </div>
            <div className="ops-config-row">
              <span className="ops-config-key">enabled</span>
              <span className="ops-config-value warning">{String(EXECUTION_CONFIG.enabled)}</span>
            </div>
          </div>
          <p style={{ fontSize: "0.78rem", color: "var(--muted)", marginTop: "1rem", lineHeight: 1.5 }}>
            Sonnet only. Opus, Gemini, and OpenAI are not configured. If Sonnet is uncertain, blocked, or sees
            conflicting evidence, it must not guess — it must stop and mark the job{" "}
            <code style={{ background: "var(--paper)", padding: "0 0.25rem", borderRadius: "4px" }}>needs-review</code>.
          </p>
        </div>
      </div>

      <div className="ops-section">
        <div className="ops-section-header">
          <h2>Batch Limits</h2>
        </div>
        <div className="ops-section-body">
          <div className="ops-config-grid">
            <div className="ops-config-row">
              <span className="ops-config-key">max_batch_size</span>
              <span className="ops-config-value">{DEFAULT_BATCH_POLICY.max_batch_size}</span>
            </div>
            <div className="ops-config-row">
              <span className="ops-config-key">max_sources_per_job</span>
              <span className="ops-config-value">{DEFAULT_BATCH_POLICY.max_sources_per_job}</span>
            </div>
            <div className="ops-config-row">
              <span className="ops-config-key">max_catalog_pages_per_job</span>
              <span className="ops-config-value">{DEFAULT_BATCH_POLICY.max_catalog_pages_per_job}</span>
            </div>
            <div className="ops-config-row">
              <span className="ops-config-key">max_runtime_minutes</span>
              <span className="ops-config-value">{DEFAULT_BATCH_POLICY.max_runtime_minutes}</span>
            </div>
            <div className="ops-config-row">
              <span className="ops-config-key">requires_source_url</span>
              <span className="ops-config-value ok">{String(DEFAULT_BATCH_POLICY.requires_source_url)}</span>
            </div>
            <div className="ops-config-row">
              <span className="ops-config-key">refresh_frequency_months</span>
              <span className="ops-config-value">{DEFAULT_BATCH_POLICY.refresh_frequency_months}</span>
            </div>
            <div className="ops-config-row">
              <span className="ops-config-key">allow_full_national_run</span>
              <span className="ops-config-value warning">{String(DEFAULT_BATCH_POLICY.allow_full_national_run)}</span>
            </div>
            <div className="ops-config-row">
              <span className="ops-config-key">allow_auto_promote</span>
              <span className="ops-config-value warning">{String(DEFAULT_BATCH_POLICY.allow_auto_promote)}</span>
            </div>
          </div>
        </div>
      </div>

      <div className="ops-section">
        <div className="ops-section-header">
          <h2>Uncertainty Behavior</h2>
        </div>
        <div className="ops-section-body">
          <div className="ops-config-grid">
            <div className="ops-config-row">
              <span className="ops-config-key">on_uncertainty</span>
              <span className="ops-config-value warning">{EXECUTION_CONFIG.on_uncertainty}</span>
            </div>
            <div className="ops-config-row">
              <span className="ops-config-key">on_conflict</span>
              <span className="ops-config-value warning">{EXECUTION_CONFIG.on_conflict}</span>
            </div>
            <div className="ops-config-row">
              <span className="ops-config-key">on_missing_catalog</span>
              <span className="ops-config-value warning">{EXECUTION_CONFIG.on_missing_catalog}</span>
            </div>
          </div>
        </div>
      </div>

      <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: "1rem" }}>
        <div className="ops-section">
          <div className="ops-section-header">
            <h2>Allowed Agent Actions</h2>
          </div>
          <div className="ops-section-body">
            <ul className="ops-allowed-actions">
              {EXECUTION_CONFIG.allowed_actions.map((action) => (
                <li key={action}>{action}</li>
              ))}
            </ul>
          </div>
        </div>

        <div className="ops-section">
          <div className="ops-section-header">
            <h2>Forbidden Actions</h2>
          </div>
          <div className="ops-section-body">
            <ul className="ops-forbidden-actions">
              {FORBIDDEN_AGENT_ACTIONS.map((action) => (
                <li key={action}>{action}</li>
              ))}
            </ul>
          </div>
        </div>
      </div>

      <div className="ops-section">
        <div className="ops-section-header">
          <h2>Controls</h2>
        </div>
        <div className="ops-controls-row">
          <button className="ops-btn" disabled>Enable Agent (requires provider setup)</button>
          <button className="ops-btn" disabled>Pause All Jobs</button>
          <button className="ops-btn" disabled>Retry Blocked</button>
          <button className="ops-btn" disabled>Create Validation Jobs</button>
        </div>
        <div style={{ padding: "0 1.25rem 1rem" }}>
          <p className="ops-disabled-note">
            Controls disabled. Provider credentials must be configured before any agent jobs can run.
            There is no "run everything" action — all jobs are batched and bounded.
          </p>
        </div>
      </div>

      <div className="ops-section">
        <div className="ops-section-header">
          <h2>Pipeline Stage Execution Map</h2>
        </div>
        <div className="ops-section-body">
          <table className="ops-table">
            <thead>
              <tr>
                <th>#</th>
                <th>Stage</th>
                <th>Executor</th>
                <th>Approval Required</th>
                <th>Auto-Promote</th>
                <th>Status</th>
              </tr>
            </thead>
            <tbody>
              {PIPELINE_STAGES.map((stage) => (
                <tr key={stage.stage_id}>
                  <td style={{ color: "var(--muted)" }}>{stage.stage_number}</td>
                  <td style={{ fontWeight: 500 }}>{stage.name}</td>
                  <td>
                    <span className={`ops-badge ${stage.executor === "founder-approval" ? "needs-review" : stage.executor === "agent" ? "running" : "fresh"}`}>
                      {stage.executor}
                    </span>
                  </td>
                  <td>{stage.requires_approval ? "Yes" : "No"}</td>
                  <td style={{ color: "#dc2626", fontWeight: 600 }}>Never</td>
                  <td><span className={`ops-badge ${stage.status}`}>{stage.status}</span></td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
}
