# Project Summary

> **2026-07-01 note:** This is the historical Codex handoff dossier. The current canonical instructions live in the repo root `CLAUDE.md` and the vault's `build-status.md`. Where this document disagrees with them (notably: the active Xcode project is `main.xcodeproj`, scheme `main` — `Pathivon.xcodeproj` and `project.yml` were removed 2026-07-01), trust `CLAUDE.md`.

This document is the canonical AI-to-AI handoff brief for `/Users/lukelemay/Documents/ProjectGrad`.

It is intended to save future assistants from re-discovering project context by
describing the product, current architecture, implemented behavior, data
pipeline, known risks, and the next recommended moves with file-level grounding.

## 1. Executive Brief

`Pathivon` is a college decision-support product. The intended value proposition
is described in [README.md](../README.md) and
[product-foundation.md](./product-foundation.md): help students compare majors,
understand timing tradeoffs, and choose next actions without pretending to offer
high-confidence prediction.

The repository has two app surfaces:

- iOS app in [main/ios](../main/ios)
- web shell in [main/web](../main/web)

The iOS app is the real working surface today.

The web app is still mostly a shell and is now partially stale relative to the
iOS app and product decisions.

The largest active implementation theme is the school/program/path lookup
pipeline.

Current priority:

- national major coverage
- official major override pipeline
- Supabase-backed lookup and profile sync

Deferred for now:

- large-scale secondary credential expansion

Repository-state note:

- the repo is now published to GitHub as `Contemptt1/Pathivon`
- `main` is pushed to `origin/main`
- GitHub access is configured, but code-search indexing may lag behind the most
  recent push

## 2. Repository Map

Top-level folders:

- [main/ios](../main/ios): SwiftUI app, Xcode project, assets, Supabase wiring
- [main/web](../main/web): Next.js shell, mostly mock/static
- [docs](./): product docs, schema SQL, generated SQL seeds, workflow docs
- [data/official_secondary_paths](../data/official_secondary_paths): curated
  one-file-per-school secondary path source data
- [tools](../tools): data importers, seed generators, and validation utilities

Notable files:

- [README.md](../README.md): top-level project positioning and run notes
- [docs/product-foundation.md](./product-foundation.md): MVP/product thesis
- [docs/design-system.md](./design-system.md): shared visual direction
- [docs/supabase-profile-schema.sql](./supabase-profile-schema.sql): current
  schema and RLS for profile + catalog tables
- [docs/supabase-reference-seed.sql](./supabase-reference-seed.sql): generated
  institution + taxonomy reference seed
- [docs/supabase-institution-programs-seed.sql](./supabase-institution-programs-seed.sql):
  generated institution program seed
- [docs/supabase-secondary-paths-seed.sql](./supabase-secondary-paths-seed.sql):
  generated institution secondary path seed
- [docs/worktree-school-import-workflow.md](./worktree-school-import-workflow.md):
  current Git/worktree workflow for school research
- [tools/validate_secondary_paths.py](../tools/validate_secondary_paths.py):
  new validator for future school JSON handoff quality
- [tools/generate_supabase_lookup_seed.py](../tools/generate_supabase_lookup_seed.py):
  lookup-seed generator, now updated to use repo-relative root resolution

## 3. Product State

### 3.1 Product thesis

The official thesis is in [docs/product-foundation.md](./product-foundation.md).
The product is supposed to answer:

- stay in current major or switch
- what a switch costs in timing and effort
- which experiences/readiness gaps matter
- what to do next semester

The branded product name is now `Pathivon`, reflected in
[README.md](../README.md). (project.yml removed 2026-07-01.)

### 3.2 What is actually implemented

The app has:

- a sign up / login screen in [LoginView.swift](../main/ios/Features/Authentication/LoginView.swift)
- a four-step onboarding flow in [OnboardingView.swift](../main/ios/Features/Onboarding/OnboardingView.swift)
- a main tab shell in [MainTabView.swift](../main/ios/App/MainTabView.swift)
- Home, Compare, Plan, and Profile tabs in [Features](../main/ios/Features)

However, only some parts are live:

- Auth is live via Supabase in [SupabaseAuthService.swift](../main/ios/App/SupabaseAuthService.swift)
- Profile persistence is live via Supabase in [SupabaseProfileService.swift](../main/ios/App/SupabaseProfileService.swift)
- School/major/path lookups are live via Supabase, with fallbacks, in
  [SupabaseLookupService.swift](../main/ios/App/SupabaseLookupService.swift)
  and [CollegeScorecardProgramsService.swift](../main/ios/App/CollegeScorecardProgramsService.swift)
- Official major overrides are now being introduced through
  `public.official_institution_majors`, with UT Knoxville as the first migrated
  school under the new pipeline
- Core dashboard analytics content is still mock/sample data in
  [StudentModels.swift](../main/ios/App/StudentModels.swift) and consumed by
  [HomeView.swift](../main/ios/Features/Home/HomeView.swift),
  [CompareView.swift](../main/ios/Features/Compare/CompareView.swift), and
  [PlanView.swift](../main/ios/Features/Plan/PlanView.swift)

So the product is best described as:

- live auth + profile + onboarding + lookup-backed path selection
- majors-first national coverage with an emerging official-major override layer
- mock recommendation engine and mock downstream comparison/plan insights

## 4. iOS App: How It Works

### 4.1 Entry point and root routing

The app entry point is [mainApp.swift](../main/ios/App/mainApp.swift), which
creates a single `AppSession` and passes it into
[RootView.swift](../main/ios/App/RootView.swift).

[RootView.swift](../main/ios/App/RootView.swift) gates the app as:

- unauthenticated -> `LoginView`
- authenticated but not onboarded -> `OnboardingView`
- authenticated and onboarded -> `MainTabView`

This reflects the user-requested behavior that the app should open directly to
sign-in instead of a marketing/dashboard shell.

### 4.2 Session model

The central state container is [AppSession.swift](../main/ios/App/AppSession.swift).

It owns:

- auth state
- onboarding completion state
- `StudentProfile`
- Supabase status and sync messages
- school / major / path suggestion catalogs
- cached school-specific major/path options

Important behavior:

- If Supabase config loads successfully, `AppSession` builds a real
  `SupabaseClient` and uses live auth/profile/lookup services.
- If Supabase config is missing or invalid, it falls back to demo services.
- Session state is persisted locally in `UserDefaults` under
  `pathivon.session`, but [restore()](../main/ios/App/AppSession.swift) forces
  `isAuthenticated = false` on launch, so login is intentionally required after
  relaunch even if profile state is retained.

Implication:

- local session restore is partial by design
- this is not full auth-session restoration
- the app currently behaves more like a prototype login gate than a production
  remembered session flow

### 4.3 Authentication flow

[LoginView.swift](../main/ios/Features/Authentication/LoginView.swift) contains
the current sign-up / log-in UI.

Implemented characteristics:

- top navy hero with centered transparent logo asset
- segmented sign-up / log-in toggle
- `.edu`-based school verification for U.S. schools
- institutional-domain verification for `Out of country`
- school suggestion dropdown backed by `session.schoolOptions`
- no scrolling layout by design
- tap-outside-to-dismiss keyboard behavior through `focusedField = nil`

Sign-up flow:

- full name
- school email
- verified school selection
- password

The `Create account` button calls `AppSession.signUp(...)`, which:

- signs up via Supabase auth
- stores profile seed values locally
- sets school verification based on email + school selection
- attempts initial Supabase profile write if a session exists

Log-in flow:

- email
- password

The `Log in` button calls `AppSession.logIn(...)`, which:

- signs in via Supabase
- loads profile + onboarding state from Supabase if available
- refreshes lookups after login

### 4.4 Onboarding flow

[OnboardingView.swift](../main/ios/Features/Onboarding/OnboardingView.swift)
implements four steps:

- Account
- School
- Path
- Goals

Important behavior:

- the top app bar from the earlier shell is gone
- the onboarding page is intended to fit on-screen without scrolling
- the school step uses dropdown-style suggestion/selection behavior
- current year and expected graduation year are dropdown-only selections
- the path step supports:
  - current major
  - one optional primary alternate path
  - up to three additional paths
  - typed `AcademicPathType` per path

The current path step draws from:

- `session.majorOptions`
- `session.pathOptions`

These are school-sensitive and fetched dynamically.

### 4.5 Tabs and downstream screens

[MainTabView.swift](../main/ios/App/MainTabView.swift) defines four tabs:

- Home
- Compare
- Plan
- Profile

Current maturity level:

- [HomeView.swift](../main/ios/Features/Home/HomeView.swift): mock insight
  summary + saved scenarios
- [CompareView.swift](../main/ios/Features/Compare/CompareView.swift): mock
  comparison cards between current vs alternate major
- [PlanView.swift](../main/ios/Features/Plan/PlanView.swift): mock semester
  milestones
- [ProfileView.swift](../main/ios/Features/Profile/ProfileView.swift): real
  profile display, Supabase status, resync button, sign out, and local reset

The Profile tab is the most operationally useful screen right now because it
exposes:

- Supabase connection status
- resync action
- sign out
- local reset

### 4.6 Design system and branding

The active iOS design tokens live in
[AppTheme.swift](../main/ios/Design/AppTheme.swift).

Key points:

- theme adapts to light/dark mode with separate token values
- app background uses `AppBackdrop`, not a flat color
- form fields use shared `appFieldStyle()`
- assets include:
  - app icon in [AppIcon.appiconset](../main/ios/Resources/Assets.xcassets/AppIcon.appiconset)
  - in-app dark/light logo in [BrandLogo.imageset](../main/ios/Resources/Assets.xcassets/BrandLogo.imageset)
  - login hero logo in [AuthHeroLogo.imageset](../main/ios/Resources/Assets.xcassets/AuthHeroLogo.imageset)

Branding state:

- the iOS app appears to have been updated to the navy/white logo direction
- the web app still contains older `main / Student Path Analytics` branding in
  [brand-mark.tsx](../main/web/components/brand-mark.tsx)

## 5. Domain Model and Lookup Logic

### 5.1 Student model

[StudentModels.swift](../main/ios/App/StudentModels.swift) defines:

- `AcademicPathType`
- `AcademicPathOption`
- `VerifiedSchool`
- `StudentProfile`
- `SessionSnapshot`
- `SchoolDirectory`
- `OnboardingOptions`

Important implementation details:

- `StudentProfile` supports one primary alternate path plus an array of
  additional paths and corresponding path types
- `hasCompletedOnboarding` requires school, standing, current major,
  graduation year, and non-empty goals
- `SchoolDirectory.isVerifiedSchoolEmail(...)` is intentionally simple:
  - U.S. schools: `.edu`
  - out-of-country: any institutional-looking non-consumer domain

That means school verification is heuristic, not institution-domain matched to a
specific school.

### 5.2 Major and secondary path lookup order

The current lookup sequence in [AppSession.swift](../main/ios/App/AppSession.swift)
is:

1. Try Supabase lookup tables through
   [SupabaseLookupService.swift](../main/ios/App/SupabaseLookupService.swift)
2. If that fails or returns no school-specific majors, try live College
   Scorecard via
   [CollegeScorecardProgramsService.swift](../main/ios/App/CollegeScorecardProgramsService.swift)
3. If that fails too:
   - for known U.S. institutions, show empty school-specific major/path options
   - for unknown or international contexts, fall back to default static options

This is an important product behavior:

- for a known U.S. school, blank dropdowns are treated as a data problem, not a
  reason to inject fake global majors
- for unknown contexts, broad fallback options are still allowed

### 5.3 Supabase lookup behavior

[SupabaseLookupService.swift](../main/ios/App/SupabaseLookupService.swift)
queries:

- `institutions`
- `program_taxonomy`
- `institution_programs`
- `institution_secondary_paths`

`fetchPaths(forSchool:)` first attempts curated entries from
`institution_secondary_paths`.

If none exist, it synthesizes fallback path suggestions from
`institution_programs` credential titles, producing labels like:

- `Certificate in X`
- `Alternative major in X`
- `Graduate path in X`

Implication:

- curated secondary path data has priority
- derived program-based suggestions are a fallback, not the target end state

### 5.4 College Scorecard fallback

[CollegeScorecardProgramsService.swift](../main/ios/App/CollegeScorecardProgramsService.swift)
is a live API fallback and not just a static seed reader.

It:

- queries the College Scorecard API at runtime
- matches schools by display name, city/state, or unitid suffix
- formats program names
- infers alternate paths from credential titles

Current limitations:

- uses `DEMO_KEY` unless a real API key is discovered or injected
- runtime dependence on external API availability
- path derivation remains heuristic, not curated

## 6. Supabase State

### 6.1 Configuration

Supabase bundle loading is implemented in
[SupabaseConfig.swift](../main/ios/App/SupabaseConfig.swift).

The app expects [SupabaseConfig.plist](../main/ios/Resources/SupabaseConfig.plist)
in the app bundle.

At the time of this summary, that file is populated with a real project URL and
anon key, meaning the local app is configured for an actual Supabase project.

### 6.2 Schema

The authoritative schema file is
[docs/supabase-profile-schema.sql](./supabase-profile-schema.sql).

Current tables:

- `user_profiles`
- `user_alternative_paths`
- `institutions`
- `program_taxonomy`
- `institution_programs`
- `institution_secondary_paths`

RLS posture:

- profile tables are owner-scoped via `auth.uid()`
- institution/program/path lookup tables are public-read for `anon` and
  `authenticated`

This matches the app’s current usage pattern.

### 6.3 Profile persistence

[SupabaseProfileService.swift](../main/ios/App/SupabaseProfileService.swift)
persists:

- one row in `user_profiles`
- one ordered list in `user_alternative_paths`

The save behavior deletes existing `user_alternative_paths` rows for the user
then re-inserts the current ordered set.

### 6.4 Known auth behavior

[SupabaseAuthService.swift](../main/ios/App/SupabaseAuthService.swift) maps:

- email-not-confirmed
- email rate limit exceeded

This aligns with past user-reported issues during setup.

However, `restoreSession()` is implemented but is not used by
[AppSession.swift](../main/ios/App/AppSession.swift) during startup, so the app
does not currently attempt a true Supabase-auth session restore.

## 7. Data Pipeline

### 7.1 Institutions

[import_institutions.py](../tools/import_institutions.py) pulls active
institutions from the College Scorecard API and generates
[InstitutionDirectory.swift](../main/ios/App/InstitutionDirectory.swift).

Important details:

- duplicate school names are disambiguated by city/state or unitid
- the generated institution list feeds app school suggestions

[import_institutions_from_bigfuture.py](../tools/import_institutions_from_bigfuture.py)
is an alternative scraper-based source using College Board BigFuture. It writes
to the same target file. This appears to be a fallback/alternate ingestion path,
not the primary institutional source of truth.

### 7.2 Institution and program seeds

[import_institution_programs.py](../tools/import_institution_programs.py)
generates:

- [supabase-reference-seed.sql](./supabase-reference-seed.sql)
- [supabase-institution-programs-seed.sql](./supabase-institution-programs-seed.sql)

The resulting data populates:

- `institutions`
- `program_taxonomy`
- `institution_programs`

These files are large and are intended as import artifacts, not hand-edited
source files.

### 7.2.1 Lookup seed portability fix

[generate_supabase_lookup_seed.py](../tools/generate_supabase_lookup_seed.py)
was fixed in commit `f331147` (`Make lookup seed script use repo-relative root`)
to replace a brittle absolute repo path with:

```python
ROOT = Path(__file__).resolve().parents[1]
```

This was a tooling portability and worktree-safety fix only. It does not change
product behavior, but it does allow the script to run correctly from moved
checkouts, sibling worktrees, and other machines.

The script was re-run successfully after the fix, so
[supabase-reference-seed.sql](./supabase-reference-seed.sql) may legitimately
show a regenerated diff after that commit.

### 7.3 Curated official secondary paths

This is the most manual and most strategically important data layer right now.

Source-of-truth directory:

- [data/official_secondary_paths](../data/official_secondary_paths)

Aggregate artifact:

- [data/official_secondary_paths.json](../data/official_secondary_paths.json)

Generated SQL:

- [docs/supabase-secondary-paths-seed.sql](./supabase-secondary-paths-seed.sql)

[generate_secondary_paths_seed.py](../tools/generate_secondary_paths_seed.py):

- reads every school JSON file in deterministic filename order
- rewrites the aggregate JSON
- generates SQL for `institution_secondary_paths`
- uses relative repo resolution now via `Path(__file__).resolve().parents[1]`

This relative-root fix matters because earlier versions wrote into the wrong
checkout when run from worktrees.

### 7.4 Validation

[validate_secondary_paths.py](../tools/validate_secondary_paths.py) is the new
quality gate for school JSON files.

It validates:

- JSON structure
- required keys
- supported `path_type` values
- institution name membership in the seed
- duplicate labels within a path type
- source URL validity
- broad-source warnings
- suspicious certificate labels

It should now be part of every school agent handoff.

## 8. Parallel School Import Workflow

The school-research workflow is documented in
[docs/worktree-school-import-workflow.md](./worktree-school-import-workflow.md).

Current operating model:

- one branch/worktree per school
- one JSON file per school
- do not hand-edit generated aggregate artifacts during parallel work
- merge school branches into an integration branch
- regenerate once centrally

Current branch shape in the repository:

- `main`
- `codex/school-split-workflow`
- `codex/secondary-paths-batch-1`
- `codex/secondary-paths-batch-2`
- multiple `school/<slug>` branches

There are active sibling worktrees recorded under `.git/worktrees`, including
school worktrees and integration worktrees.

### 8.1 Current coverage

At the time of this summary:

- `43` school files exist under [data/official_secondary_paths](../data/official_secondary_paths)
- `166` grouped source blocks exist in the aggregate
- [supabase-secondary-paths-seed.sql](./supabase-secondary-paths-seed.sql)
  currently contains `200211` insert rows

Coverage is still tiny relative to the institution universe. The practical
strategy has been:

- prioritize high-signal major public universities first
- review agent output before merging
- reject weak provenance files instead of padding the dataset carelessly

### 8.2 Accepted vs rejected recent work

Recent accepted files include:

- [utah-state-university.json](../data/official_secondary_paths/utah-state-university.json)
- [university-of-kansas.json](../data/official_secondary_paths/university-of-kansas.json)
- [university-of-kentucky.json](../data/official_secondary_paths/university-of-kentucky.json)
- [michigan-state-university.json](../data/official_secondary_paths/michigan-state-university.json)
- [university-of-colorado-boulder.json](../data/official_secondary_paths/university-of-colorado-boulder.json)

A Minnesota file exists only in a school worktree and was intentionally held
back from `main` because provenance quality did not meet the review bar:

- worktree copy:
  `/Users/lukelemay/Documents/ProjectGrad-university-of-minnesota-twin-cities/data/official_secondary_paths/university-of-minnesota-twin-cities.json`

That file is not present in `main` and should not be treated as accepted.

## 9. Web App State

The web app in [main/web](../main/web) is a Next.js App Router shell with
React 19 and Next 16 per [package.json](../main/web/package.json).

Current behavior:

- `/` redirects to `/login` in [app/page.tsx](../main/web/app/page.tsx)
- login page is still a stylized marketing/auth shell in
  [app/login/page.tsx](../main/web/app/login/page.tsx)
- onboarding page remains client-side mock state in
  [app/onboarding/page.tsx](../main/web/app/onboarding/page.tsx)
- in-app navigation shell is in
  [components/app-shell.tsx](../main/web/components/app-shell.tsx)
- data is entirely mock in [lib/mock-data.ts](../main/web/lib/mock-data.ts)

Important mismatch:

- the web brand component [brand-mark.tsx](../main/web/components/brand-mark.tsx)
  still uses the old `main / Student Path Analytics` wording
- the iOS app has already moved to `Pathivon`

Conclusion:

- the web app is currently not the source of truth for product state
- it likely needs a future alignment pass or could be treated as low-priority

## 10. Unfinished Work

### 10.1 Product/UX

Not done yet:

- real recommendation engine
- real compare calculations
- real plan sequencing logic
- school-specific degree map / prerequisite intelligence
- institution-specific verification beyond `.edu` heuristics
- polished profile editing consistency with onboarding constraints

### 10.2 Auth/session

Not done yet:

- true session restoration on app relaunch
- robust email confirmation UX beyond surfaced error text
- production-grade account recovery flows

### 10.3 Data

Not done yet:

- broad national secondary path coverage
- systematic provenance preservation for every school
- automated ingestion for curated secondary paths
- major/minor/certificate semantics that are fully normalized across schools

### 10.4 Web parity

Not done yet:

- Pathivon rebrand completion in web
- Supabase auth in web
- shared live school/major/path lookup in web
- parity between iOS onboarding and web onboarding

## 11. Risks and Technical Debt

### 11.1 App logic still over-promises maturity

The iOS app can feel more real than it is because auth/profile/lookups are live,
but the dashboard logic after onboarding is still mock/sample content from
[StudentModels.swift](../main/ios/App/StudentModels.swift).

Risk:

- users may assume recommendations are data-backed when they are not yet

### 11.2 School verification is coarse

[SchoolDirectory.isVerifiedSchoolEmail(...)](../main/ios/App/StudentModels.swift)
effectively treats `.edu` as school verification for U.S. institutions.

Risk:

- verification is not tied to the selected school
- a valid `.edu` from one institution can verify a different selected school

### 11.3 Data provenance quality is still mixed

The curated secondary path pipeline is improving, but some accepted files still
rely on broad official pages instead of specific program URLs.

Risk:

- future maintenance cost
- ambiguous categorization
- harder auditability

### 11.4 Multiple Xcode projects exist

The repo contains:

- [main.xcodeproj](../main/ios/main.xcodeproj) — the only project since 2026-07-01

The active project is `main.xcodeproj` (scheme `main`). The legacy
`Pathivon.xcodeproj` and its XcodeGen spec `project.yml` were removed 2026-07-01
(recoverable from git history).

Risk:

- future assistants may open or edit the wrong project

### 11.5 Some tooling still has absolute-path assumptions

[generate_secondary_paths_seed.py](../tools/generate_secondary_paths_seed.py)
was fixed to use relative root resolution.

[generate_supabase_lookup_seed.py](../tools/generate_supabase_lookup_seed.py)
has also now been fixed on `main` in commit `f331147`, so this particular
worktree-portability problem is no longer outstanding.

### 11.6 Working tree noise

The main checkout currently has a persistent local Xcode state modification:

- [UserInterfaceState.xcuserstate](../main/ios/Pathivon.xcodeproj/project.xcworkspace/xcuserdata/lukelemay.xcuserdatad/UserInterfaceState.xcuserstate)

This should generally be ignored and not treated as product work.

## 12. Recommended Next Moves

### 12.1 Highest-value product move

Stop expanding UI shells for now and improve the truthfulness of the app:

1. replace mock compare/plan/home outputs with deterministic rule-based logic
   sourced from profile + lookup data
2. make recommendation confidence explicit and honest

Relevant files:

- [StudentModels.swift](../main/ios/App/StudentModels.swift)
- [HomeView.swift](../main/ios/Features/Home/HomeView.swift)
- [CompareView.swift](../main/ios/Features/Compare/CompareView.swift)
- [PlanView.swift](../main/ios/Features/Plan/PlanView.swift)

### 12.2 Highest-value data move

Continue curated school imports in small parallel batches using:

- the stricter agent prompt from
  [worktree-school-import-workflow.md](./worktree-school-import-workflow.md)
- [validate_secondary_paths.py](../tools/validate_secondary_paths.py)

Best current process:

1. choose 3 clean-catalog schools
2. one school per worktree/agent
3. agent must run validator before returning
4. main thread reviews only flagged or ambiguous cases
5. merge accepted schools into an integration branch
6. regenerate once

### 12.3 Highest-value auth move

Add real auth session restoration on launch and reconcile local-vs-remote state.

Relevant files:

- [AppSession.swift](../main/ios/App/AppSession.swift)
- [SupabaseAuthService.swift](../main/ios/App/SupabaseAuthService.swift)

### 12.4 Cleanup move

Align or de-scope the web app.

Right now it is a stale shell with old branding and mock state. Either:

- update it to match Pathivon and current onboarding behavior, or
- explicitly treat it as non-priority scaffolding

## 13. Operational Commands

Run web:

```bash
cd /Users/lukelemay/Documents/ProjectGrad/main/web
npm install
npm run dev
```

Regenerate secondary path aggregate + SQL:

```bash
python3 /Users/lukelemay/Documents/ProjectGrad/tools/generate_secondary_paths_seed.py
```

Validate secondary path files:

```bash
python3 /Users/lukelemay/Documents/ProjectGrad/tools/validate_secondary_paths.py
python3 /Users/lukelemay/Documents/ProjectGrad/tools/validate_secondary_paths.py --strict /path/to/school.json
```

Open the active iOS project:

```bash
open /Users/lukelemay/Documents/ProjectGrad/main/ios/main.xcodeproj
```

## 14. Handoff Guidance for the Next Assistant

If a future assistant is asked to continue work:

1. Treat the iOS app as the primary product surface.
2. Treat the web app as lower-priority and partially stale.
3. Do not assume dashboard recommendations are live; they are mostly mock.
4. Use the Supabase schema and seed files as the current backend contract.
5. For school import work, use the worktree workflow and validator before
   merging anything.
6. Be suspicious of broad provenance sources and selector pages.
7. Do not waste time on the local Xcode UI-state file.
8. Open this file first when asked for “Project Summary.”
