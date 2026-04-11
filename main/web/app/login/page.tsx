import Link from "next/link";
import { BrandMark } from "@/components/brand-mark";
import { homeMetrics, homeSnapshot } from "@/lib/mock-data";

export default function LoginPage() {
  return (
    <main className="auth-layout">
      <section className="hero-panel">
        <div className="poster-grid" />
        <BrandMark />
        <div className="hero-copy">
          <p className="kicker">Major decisions without guesswork</p>
          <h1>See the cost, timing, and payoff of your next academic move before you commit.</h1>
          <p className="lead">
            A calm decision surface for students comparing majors, tracking readiness, and choosing
            the next move with clearer tradeoffs.
          </p>
        </div>
        <div className="hero-summary">
          <div>
            <p className="eyebrow">Today&apos;s strongest signal</p>
            <h2>{homeSnapshot.headline}</h2>
            <p>{homeSnapshot.subhead}</p>
          </div>
          <div className="metric-list">
            {homeMetrics.map((metric) => (
              <div key={metric.label} className="metric-row">
                <div>
                  <strong>{metric.label}</strong>
                  <p>{metric.note}</p>
                </div>
                <span>{metric.value}</span>
              </div>
            ))}
          </div>
        </div>
      </section>

      <section className="auth-panel">
        <div className="section-header">
          <p className="eyebrow">Account access</p>
          <h2>Sign in to start your profile.</h2>
          <p className="data-note">
            Version 1 uses email-first access and keeps the product gated before analytics unlock.
          </p>
        </div>

        <form action="/onboarding" className="auth-form">
          <label>
            Full name
            <input name="name" type="text" placeholder="Jordan Lee" />
          </label>
          <label>
            Email
            <input name="email" type="email" placeholder="jordan@school.edu" />
          </label>
          <label>
            Password
            <input name="password" type="password" placeholder="••••••••" />
          </label>
          <button type="submit">Continue to onboarding</button>
        </form>

        <div className="inline-actions">
          <span className="data-note">Provider auth can be added later.</span>
          <Link href="/app" className="text-link">
            Skip to prototype
          </Link>
        </div>
      </section>
    </main>
  );
}

