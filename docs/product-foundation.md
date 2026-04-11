# Product Foundation

## Product thesis

`Pathivon` is a calm, premium decision-support product for college students who need clearer tradeoffs around majors, semesters, and early-career readiness.

The MVP should answer:

- Should I stay in my current major or switch?
- What does that choice cost in time and effort?
- Which experiences are missing from my target path?
- What is the best next move this semester?

## MVP scope

- Auth gate before product access
- Four-step onboarding
- Home dashboard with one dominant recommendation
- Compare flow for current path versus alternate path
- Plan flow for next-semester actions and timing risk
- Profile and saved-path context

## Product principles

- Keep the interface concise and high-signal.
- Avoid fake precision.
- Show directional comparisons, not absolute promises.
- Make each screen answer one question quickly.
- Keep the system brand-agnostic at the code level.

## Data strategy

Version 1 is structured around two layers:

1. Public outcome data
2. Student-entered profile data

Planned public data sources:

- College Scorecard
- BLS
- O*NET

Future layers:

- Curated degree maps and prerequisite chains
- In-product behavioral data such as saved comparisons and repeated simulations

## Proposed code structure

```text
main/
  web/   -> Next.js App Router shell
  ios/   -> SwiftUI source shell
docs/
  product-foundation.md
  design-system.md
```

## Domain model

- StudentProfile
- PathScenario
- ReadinessSignal
- NextMove
- DataSourceAttribution

## Suggested backend sequence

1. Auth and profile store
2. Mock analytics service with deterministic comparison rules
3. Public outcome-data normalization
4. Saved scenarios and recommendation history
