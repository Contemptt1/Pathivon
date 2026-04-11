import { semesterPlan } from "@/lib/mock-data";

export default function PlanPage() {
  return (
    <div className="page-stack">
      <section className="section-header">
        <p className="eyebrow">Plan</p>
        <h1>Turn the comparison into one manageable semester plan.</h1>
        <p className="lead">
          The product should leave the student with actions, sequencing, and timing clarity rather
          than a pile of numbers.
        </p>
      </section>

      <section className="timeline">
        {semesterPlan.map((item) => (
          <article key={item.title} className="timeline-row">
            <div className="timeline-phase">{item.phase}</div>
            <div>
              <h2>{item.title}</h2>
              <p>{item.detail}</p>
            </div>
          </article>
        ))}
      </section>
    </div>
  );
}

