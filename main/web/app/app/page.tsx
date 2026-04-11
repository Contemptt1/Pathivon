import { homeMetrics, homeSnapshot, nextMoves, savedScenarios, studentProfile } from "@/lib/mock-data";

export default function DashboardPage() {
  return (
    <div className="page-stack">
      <section className="hero-insight">
        <div>
          <p className="eyebrow">Current profile</p>
          <h1>
            {studentProfile.name} is on a controlled decision path between {studentProfile.currentMajor} and{" "}
            {studentProfile.alternateMajor}.
          </h1>
          <p className="lead">{homeSnapshot.subhead}</p>
        </div>
        <div className="insight-meta">
          <span>{homeSnapshot.tradeoff}</span>
          <span>{homeSnapshot.upside}</span>
          <span>{homeSnapshot.confidence}</span>
        </div>
      </section>

      <section className="overview-grid">
        {homeMetrics.map((metric) => (
          <article key={metric.label} className="surface-block">
            <p className="eyebrow">{metric.label}</p>
            <h2>{metric.value}</h2>
            <p>{metric.note}</p>
          </article>
        ))}
      </section>

      <section className="two-column">
        <article className="surface-block">
          <p className="eyebrow">Best next move</p>
          <h2>{homeSnapshot.headline}</h2>
          <ul className="action-list">
            {nextMoves.map((item) => (
              <li key={item}>{item}</li>
            ))}
          </ul>
        </article>

        <article className="surface-block">
          <p className="eyebrow">Saved scenarios</p>
          <h2>Three reusable what-if paths</h2>
          <ul className="summary-list">
            {savedScenarios.map((scenario) => (
              <li key={scenario}>{scenario}</li>
            ))}
          </ul>
        </article>
      </section>
    </div>
  );
}

