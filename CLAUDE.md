---
type: repository-instructions
project: main (Pathivon)
updated: 2026-06-13
---

# CLAUDE.md — ProjectGrad Repository

> [!important] Technical instructions only.
> This file covers repository-specific engineering rules. For the full business operating system, read the vault first:
> - `../Pathivon Vault/agents.md` — operating manual (read this before any meaningful task)
> - `../Pathivon Vault/memory.md` — durable founder preferences
> - `../Pathivon Vault/context/product/build-status.md` — live technical snapshot
> - `../Pathivon Vault/context/product/product.md` — product definition
> - `../Pathivon Vault/context/company/decision-rights.md` — what requires approval

---

## Project naming — critical constraint

- **Internal project/repo/target/bundle name stays `main`.** Never rename it to "Pathivon."
- `Pathivon` is the **public-facing brand name only.**

---

## Repository structure

```
main/
├── ios/          — SwiftUI iOS app (primary, ~10 surfaces built)
├── web/          — Next.js web app (currently stale shell, being rebuilt)
data/             — Curated JSON (institutions, majors, secondary paths, market updates)
tools/            — Python scripts (seed generation, data import, dataset validation)
```

---

## Architecture essentials

- **Entry:** `ios/App/mainApp.swift` → `PathivonApp` (portrait-locked) → `RootView`
- **Router:** `ios/App/RootView.swift` — `AppLaunchState` gatekeeper
- **Central state:** `ios/App/AppSession.swift` — large `@MainActor` observable; owns auth, profile, lookups, recommendations, feed, creator + admin state. **Handle with care — brittle.**
- **Decision engine:** `ios/App/PathScenarioEngine.swift` — **deterministic, rule-based scoring. NOT an LLM.** Never describe it as AI.
- **Design tokens:** `ios/Design/AppTheme.swift` — `AppPalette`, `AppTypography`. Expand from here.
- **Key model:** `ios/App/StudentModels.swift` — domain models, seed, and preview data.

---

## Build & verification

### Build the iOS app
Open `main.xcodeproj` (or `main.xcworkspace`), scheme `main`, target simulator **iPhone 17 Pro**.

### Screenshot workflow (DEBUG auto-login)
```
simctl launch <udid> com.projectgrad.main -PathivonDebugAutoLogin
```
Use `-PathivonDebugInitialTab explore|simulator|dm|profile` to open a specific tab.

### Verification requirement
Before any task is marked done: **the iOS app (scheme `main`) must build clean.** End every task with a short report — what changed, which files, and how it was verified.

---

## DEBUG bypass — keep, never ship

All edits below are `#if DEBUG` only. Do not remove them; do not include them in release builds.

| File | What it adds |
|---|---|
| `ios/App/AppSession.swift` | `-PathivonDebugAutoLogin` launch arg → mock authenticated student session |
| `ios/App/StudentModels.swift` | `StudentProfile.debugAutoLoginStudent` (Avery, Finance→CS at U of Iowa) |
| `ios/App/MainTabView.swift` | `-PathivonDebugInitialTab` launch arg → open specific tab for screenshots |
| `ios/App/AppSession.swift` | `-PathivonDebugEmailVerification` launch arg → opens the D12 email verification cover reachable headlessly (screenshot hook) |
| `ios/App/AppSession.swift` | `-PathivonDebugAutoVerifyEmailOTP` launch arg → any 6-digit entry completes verification without a real Supabase round trip (real OTP delivery can't be exercised headlessly) |

---

## Technical constraints

- **Portrait-locked** on iOS.
- `AppSession.swift` is large and central — incremental decomposition only; avoid untested sweeping changes.
- `SupabaseLookupService.swift` is very broad — likely future split, but not now.
- iOS is the primary surface; web (`main/web`) is secondary and currently stale.
- Data pipeline scripts in `tools/` are tightly coupled to app seed generation — test after changes.

---

## Decision rights summary

Full list: `../Pathivon Vault/context/company/decision-rights.md`

**Never without approval:** push to remote, modify production data, change prod database schemas, delete work Claude didn't create, remove major features.
