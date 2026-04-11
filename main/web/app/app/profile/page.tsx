import { dataSources, studentProfile } from "@/lib/mock-data";

export default function ProfilePage() {
  return (
    <div className="page-stack">
      <section className="section-header">
        <p className="eyebrow">Profile</p>
        <h1>Profile context should stay editable and lightweight.</h1>
        <p className="lead">
          The account stores only what improves comparisons, recommendation quality, and saved path
          history.
        </p>
      </section>

      <section className="profile-grid">
        <article className="surface-block">
          <p className="eyebrow">Student</p>
          <h2>{studentProfile.name}</h2>
          <ul className="summary-list">
            <li>{studentProfile.school}</li>
            <li>{studentProfile.standing}</li>
            <li>{studentProfile.currentMajor}</li>
            <li>Expected graduation {studentProfile.graduationYear}</li>
          </ul>
        </article>

        <article className="surface-block">
          <p className="eyebrow">Career interests</p>
          <h2>Current focus</h2>
          <ul className="pill-list">
            {studentProfile.interests.map((interest) => (
              <li key={interest}>{interest}</li>
            ))}
          </ul>
        </article>

        <article className="surface-block full-span">
          <p className="eyebrow">Data sources</p>
          <h2>Trust layer for the first release</h2>
          <ul className="summary-list">
            {dataSources.map((item) => (
              <li key={item}>{item}</li>
            ))}
          </ul>
        </article>
      </section>
    </div>
  );
}

