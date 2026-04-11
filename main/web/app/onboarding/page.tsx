"use client";

import Link from "next/link";
import type { ChangeEvent } from "react";
import { useMemo, useState, useTransition } from "react";

const steps = [
  { label: "Account", title: "Confirm the basics." },
  { label: "School", title: "Place the student in context." },
  { label: "Path", title: "Define the current and alternate directions." },
  { label: "Goals", title: "Capture what success should look like." },
];

type FormState = {
  fullName: string;
  email: string;
  school: string;
  standing: string;
  currentMajor: string;
  alternateMajor: string;
  graduationYear: string;
  careerInterests: string;
};

const initialState: FormState = {
  fullName: "Jordan Lee",
  email: "jordan@school.edu",
  school: "North Coast University",
  standing: "Sophomore",
  currentMajor: "Economics",
  alternateMajor: "Computer Science",
  graduationYear: "2028",
  careerInterests: "Product strategy, analytics, operations",
};

export default function OnboardingPage() {
  const [stepIndex, setStepIndex] = useState(0);
  const [form, setForm] = useState<FormState>(initialState);
  const [isPending, startTransition] = useTransition();

  const step = steps[stepIndex];

  const summary = useMemo(
    () => [
      form.school,
      `${form.standing} in ${form.currentMajor}`,
      `Target graduation ${form.graduationYear}`,
    ],
    [form.currentMajor, form.graduationYear, form.school, form.standing],
  );

  const updateField =
    (field: keyof FormState) =>
    (event: ChangeEvent<HTMLInputElement | HTMLTextAreaElement>) => {
      const value = event.target.value;

      setForm((current) => ({
        ...current,
        [field]: value,
      }));
    };

  const move = (direction: "forward" | "back") => {
    startTransition(() => {
      setStepIndex((current) => {
        if (direction === "back") {
          return Math.max(0, current - 1);
        }

        return Math.min(steps.length - 1, current + 1);
      });
    });
  };

  return (
    <main className="step-shell">
      <section className="step-sidebar">
        <p className="kicker">Onboarding</p>
        <h1>Build a profile that can support actual comparisons.</h1>
        <p className="lead">
          Keep the setup short. Only collect details that meaningfully improve the next
          recommendation.
        </p>
        <div className="step-list" aria-label="Setup progress">
          {steps.map((item, index) => (
            <div key={item.label} className={index === stepIndex ? "step-chip active" : "step-chip"}>
              <span>{item.label}</span>
              <strong>{item.title}</strong>
            </div>
          ))}
        </div>
      </section>

      <section className="step-main">
        <div className="section-header">
          <p className="eyebrow">
            Step {stepIndex + 1} of {steps.length}
          </p>
          <h2>{step.title}</h2>
          <p className="data-note">This prototype keeps profile capture deliberately compact.</p>
        </div>

        {stepIndex === 0 ? (
          <div className="field-grid">
            <label>
              Full name
              <input value={form.fullName} onChange={updateField("fullName")} />
            </label>
            <label>
              Email
              <input value={form.email} onChange={updateField("email")} />
            </label>
          </div>
        ) : null}

        {stepIndex === 1 ? (
          <div className="field-grid">
            <label>
              School
              <input value={form.school} onChange={updateField("school")} />
            </label>
            <label>
              Academic standing
              <input value={form.standing} onChange={updateField("standing")} />
            </label>
            <label>
              Expected graduation year
              <input value={form.graduationYear} onChange={updateField("graduationYear")} />
            </label>
          </div>
        ) : null}

        {stepIndex === 2 ? (
          <div className="field-grid">
            <label>
              Current major
              <input value={form.currentMajor} onChange={updateField("currentMajor")} />
            </label>
            <label>
              Possible alternate major
              <input value={form.alternateMajor} onChange={updateField("alternateMajor")} />
            </label>
          </div>
        ) : null}

        {stepIndex === 3 ? (
          <div className="field-grid">
            <label className="full-span">
              Career interests
              <textarea
                rows={5}
                value={form.careerInterests}
                onChange={updateField("careerInterests")}
              />
            </label>
          </div>
        ) : null}

        <div className="summary-panel">
          <p className="eyebrow">Live profile summary</p>
          <h3>
            {form.fullName} is comparing {form.currentMajor} with {form.alternateMajor}.
          </h3>
          <ul className="summary-list">
            {summary.map((item) => (
              <li key={item}>{item}</li>
            ))}
          </ul>
        </div>

        <div className="step-actions">
          <button type="button" className="secondary-action" onClick={() => move("back")}>
            Back
          </button>
          {stepIndex < steps.length - 1 ? (
            <button type="button" onClick={() => move("forward")}>
              {isPending ? "Moving…" : "Continue"}
            </button>
          ) : (
            <Link href="/app" className="button-link">
              Open dashboard
            </Link>
          )}
        </div>
      </section>
    </main>
  );
}
