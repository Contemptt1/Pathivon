# Pathivon MVP Surface Contract

## Purpose

This document defines what the first real Pathivon product loop must do after onboarding.

The loop is:

1. user completes onboarding
2. engine generates a deterministic recommendation
3. user compares current path vs alternate path
4. user gets a concrete next-step plan
5. user can save the scenario

The screens are not generic tabs. Each one has a single job.

## Core Question

Pathivon v1 answers:

`Given my current situation, should I stay, switch, or explore a secondary path next?`

It does not try to answer:

- every catalog question
- every certification question
- perfect long-term life prediction
- complete academic advising

## Shared Engine Contract

The deterministic engine currently lives in [PathScenarioEngine.swift](/Users/lukelemay/Documents/ProjectGrad/main/ios/App/PathScenarioEngine.swift).

Current shared output object:

- `PathScenario`
  - `primaryRecommendation`
  - `backupRecommendation`
  - `confidenceLabel`
  - `confidenceValue`
  - `rationale`
  - `tradeoffs`
  - `comparison`
  - `plan`

This is the canonical source for post-onboarding surfaces.

UI work should consume this object. New UI should not invent parallel recommendation logic in views.

## Home

### Single Job

`Home` answers:

`What is my best next move right now?`

### What Home must show

- top recommendation
- overall score
- confidence level
- short explanation of why it won
- backup option
- first 2 to 3 next moves
- access to saved scenarios

### What Home should not do

- full metric-by-metric comparison
- long explanation walls
- too many alternate paths at once
- full action timeline

### Required emotional outcome

The user should leave Home understanding:

- what Pathivon recommends
- why that answer is currently leading
- what to click next if they want more detail

### Engine fields Home should consume

- `scenario.primaryRecommendation`
- `scenario.backupRecommendation`
- `scenario.confidenceLabel`
- `scenario.confidenceValue`
- `scenario.rationale`
- `scenario.primaryRecommendation.nextSteps`

## Compare

### Single Job

`Compare` answers:

`Why is option A better or worse than option B for me?`

### What Compare must show

- current path vs alternate path
- winner under current rule set
- dimension breakdown
  - fit
  - efficiency
  - outcome
  - flexibility
  - switching friction
- tradeoff interpretation
- what could change the call

### What Compare should not do

- present itself like a final verdict page
- repeat Home’s entire recommendation summary
- turn into a dense spreadsheet

### Required emotional outcome

The user should leave Compare understanding:

- what they gain by switching or staying
- what they give up
- where uncertainty or friction actually sits

### Engine fields Compare should consume

- `scenario.comparison`
- `scenario.tradeoffs`

## Plan

### Single Job

`Plan` answers:

`What should I do next if I take this recommendation seriously?`

### What Plan must show

- short execution framing
- 3-step action sequence
- time framing
  - this week
  - before registration
  - this semester
- validation-first logic

### What Plan should not do

- become a productivity app
- show dozens of tasks
- imply certainty where there is still strategic uncertainty

### Required emotional outcome

The user should leave Plan understanding:

- the first few moves to make
- what to verify before committing harder
- how to create a feedback loop after those actions

### Engine fields Plan should consume

- `scenario.plan`
- `scenario.primaryRecommendation.nextSteps`

## Profile

### Single Job

`Profile` answers:

`What assumptions is Pathivon using about me?`

### What Profile must show

- school context
- academic starting point
- current path data if relevant
- location preferences
- decision priorities
- account basics

### What Profile should do later

- allow edits that trigger a scenario refresh
- hold optional personal factors outside onboarding core flow

## MVP Data Truths

The current engine is deterministic and rule-based, not predictive AI.

That is correct for v1.

The user-facing product claim should remain:

`Pathivon gives a directional recommendation using your inputs plus a deterministic scoring model.`

Do not overstate confidence.

## Immediate Product Gaps

These are the current gaps between the existing implementation and the intended MVP behavior.

1. `Home` still needs tighter evidence language.

The UI baseline is better, but the copy still describes the rule set more than it proves the recommendation.

2. `Compare` still needs stronger gain-vs-sacrifice framing.

The underlying rows exist in [PathScenarioEngine.swift](/Users/lukelemay/Documents/ProjectGrad/main/ios/App/PathScenarioEngine.swift), but the screen still reads partly like a score report instead of a decision explanation.

3. `Plan` still needs validation vs commitment distinction.

The action list exists, but the screen should explicitly separate:

- prove this is worth doing
- then execute on it

4. evidence strength is still too generic.

`confidenceLabel` exists, but there is not yet a cleaner user-facing explanation of why confidence is high, moderate, or directional.

## Next Implementation Steps

These should happen in order.

1. tighten the scenario copy emitted by the engine

Target file:

- [PathScenarioEngine.swift](/Users/lukelemay/Documents/ProjectGrad/main/ios/App/PathScenarioEngine.swift)

Focus:

- make `summary`
- `rationale`
- `tradeoffs`
- `nextSteps`
- `comparison.summary`

read more like product output and less like scaffolding.

2. make Compare explicitly frame gains and losses

Target file:

- [CompareView.swift](/Users/lukelemay/Documents/ProjectGrad/main/ios/Features/Compare/CompareView.swift)

Focus:

- what gets better
- what gets worse
- which dimension is doing the most work

3. make Plan explicitly separate validation from execution

Target file:

- [PlanView.swift](/Users/lukelemay/Documents/ProjectGrad/main/ios/Features/Plan/PlanView.swift)

Focus:

- first prove
- then commit

4. keep saved scenarios central

Target files:

- [AppSession.swift](/Users/lukelemay/Documents/ProjectGrad/main/ios/App/AppSession.swift)
- [SupabaseProfileService.swift](/Users/lukelemay/Documents/ProjectGrad/main/ios/App/SupabaseProfileService.swift)

Focus:

- the saved scenario is the return loop
- that is the sticky behavior after onboarding

## Non-Goals Right Now

Do not let these interrupt MVP loop work:

- nationwide perfect school/path completeness
- fully public-data-backed earnings layer
- exhaustive credential coverage
- polished account personalization beyond core assumptions
- broad visual experimentation disconnected from product behavior
