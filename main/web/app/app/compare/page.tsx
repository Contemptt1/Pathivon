import { compareRows, studentProfile } from "@/lib/mock-data";

export default function ComparePage() {
  return (
    <div className="page-stack">
      <section className="section-header">
        <p className="eyebrow">Compare</p>
        <h1>
          Current path versus alternate path for {studentProfile.currentMajor} and{" "}
          {studentProfile.alternateMajor}.
        </h1>
        <p className="lead">
          The comparison is directional: enough to guide the decision, not enough to pretend to know
          the future exactly.
        </p>
      </section>

      <section className="compare-grid">
        <div className="compare-head">
          <span>Metric</span>
          <span>{studentProfile.currentMajor}</span>
          <span>{studentProfile.alternateMajor}</span>
        </div>
        {compareRows.map((row) => (
          <article key={row.metric} className="compare-row">
            <strong>{row.metric}</strong>
            <span>{row.current}</span>
            <span>{row.alternate}</span>
            <p>{row.reading}</p>
          </article>
        ))}
      </section>
    </div>
  );
}

