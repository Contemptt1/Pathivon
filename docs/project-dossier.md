# Pathivon Project Dossier

Last updated: June 12, 2026  
Workspace root: `/Users/lukelemay/Documents/ProjectGrad`

## 1. Executive Summary

This repository contains the Pathivon product, a student decision-support platform centered on one core question: given a student's current school context, major context, goals, and constraints, should they stay on their current path, switch majors, or add a secondary path such as a minor or certificate.

The repo is not a generic starter app. It is a product repository with:

- a primary native iOS SwiftUI application in `main/ios`
- a secondary, partially stale web shell in `main/web`
- product and system documentation in `docs`
- institutional and path-reference data in `data`
- import, transformation, seed, and validation scripts in `tools`

The current center of gravity is the iOS app. It is the most complete product surface, the most actively edited area, and the place where recent interaction, loading, feed, authentication, and intro-transition work has been happening.

Pathivon's current product character is:

- premium and quiet rather than loud or gamified
- navy-forward branding
- dashboard-first and recommendation-first
- trust-oriented, especially around verified students and verified creators
- designed to reduce anxiety around academic decisions by turning ambiguity into a concrete comparison and a short action plan

## 2. Top-Level Repository Structure

### `README.md`

Top-level orientation for the project. It explains that Pathivon is a greenfield MVP for student path analytics and that the repo includes:

- `main/web`
- `main/ios`
- product/design docs
- official secondary path data in `data/official_secondary_paths/`

### `main/`

Main product code. This contains both the iOS application and the web implementation.

### `docs/`

Working product, design, architecture, SQL schema, and operating docs. This is not filler documentation. It acts as the durable product memory for the repo.

### `data/`

Curated content and institutional/path reference data used for lookup, secondary-path coverage, and market updates.

### `tools/`

Python scripts that generate seeds, import institutional data, promote candidate content, and validate curated datasets.

### Hidden/support directories

- `.agents/`: local agent instructions/skills and marketing assets
- `.derived/`: generated local artifacts
- `.git/`: version control metadata

## 3. Product Thesis

The repo's documentation consistently frames Pathivon as a calm, premium, trust-first student platform. The app is not trying to predict life outcomes with false certainty. Its job is to support a student through a real decision moment:

- stay in the current major
- switch to another major
- add a second path
- validate the decision before committing too hard

The product avoids a noisy "social app first" framing. Even where the feed and creator ecosystem now exist, they are meant to support student decision-making, not replace it.

## 4. Current Product Surfaces

### 4.1 iOS app: primary working surface

Location: `main/ios`

This is the main product surface. It contains:

- app lifecycle
- authentication
- onboarding
- account setup
- student dashboard/feed
- comparison tools
- plan generation
- profile/settings
- creator surface
- admin routing
- Supabase-backed persistence and content access

### 4.2 Web app: secondary shell

Location: `main/web`

This exists as a parallel product shell, but current docs explicitly describe it as partially stale relative to the iOS app. It still reflects the older dashboard-first concept and mock-data-driven layout, but it is no longer the authoritative implementation of the product's latest behavior.

## 5. iOS Architecture Overview

### Entry point

File: `main/ios/App/mainApp.swift`

The iOS app launches through `PathivonApp`, which:

- locks interface orientation to portrait via `AppDelegate`
- owns a single `@StateObject` `AppSession`
- passes that session into `RootView`

This means `AppSession` is the central state container for the entire product shell.

### Root router

File: `main/ios/App/RootView.swift`

`RootView` is the app's gatekeeper. It decides which full-screen experience the user sees based on session and routing state. It uses an internal `AppLaunchState` with these states:

- `checkingSession`
- `unauthenticated`
- `preparingAuthenticatedHome`
- `showingIntro`
- `showingHome`

This file is responsible for:

- restoring session state
- showing the global Pathivon loading screen during bootstrap
- showing the login flow if the user is signed out
- showing the intro overlay transition before the main app
- routing the authenticated user to the correct destination

Authenticated destinations are:

- admin root
- creator root
- onboarding
- account setup
- main student app tab shell

### Global state container

File: `main/ios/App/AppSession.swift`

`AppSession` is the operational heart of the app. It is a large `@MainActor` observable object that owns:

- authentication state
- onboarding completion state
- profile state
- session bootstrap state
- route resolution state
- Supabase sync status
- school/major/path lookup state
- current recommendation scenario
- saved scenarios and recommendation history
- dashboard feed content
- creator follows, student follows, saves, likes, dislikes, reposts, comments
- creator application/admin state
- content moderation/admin review data

It also owns service dependencies:

- `AuthServicing`
- `ProfileServicing`
- `LookupServicing`
- `ContentServicing`
- `OfficialProgramsServicing`

It chooses between real Supabase services and demo/local fallback services depending on configuration availability.

Important architectural point: this app is not split into many small view models yet. `AppSession` is the central orchestration layer, so a large amount of state and behavior lives there.

## 6. iOS Design System

Primary design file: `main/ios/Design/AppTheme.swift`

The design system is intentionally compact and product-specific.

### Palette

- `AppPalette.homeHeroNavy`: dark navy used heavily on the home/feed surface
- `AppPalette.authHeroNavy`: dark navy used for auth, intro, and full-screen loading
- `AppPalette.pageBackground`: white in light mode, navy in dark mode
- `AppPalette.ink`: dark text in light mode, pale text in dark mode
- `AppPalette.navy` and `navySoft`: brand accents
- `AppPalette.paper`, `mist`, `surface`, `surfaceRaised`, `surfaceSolid`: layered neutral surfaces
- `AppPalette.line`: subtle separators
- `AppPalette.success`: green for positive indicators

### Typography

- `heroTitle`
- `screenTitle`
- `sectionTitle`
- `label`
- `bodyStrong`
- adaptive onboarding title sizing

### Global reusable UI primitives

- `AppSurface`: section container that ends with a divider instead of a rounded card block
- `AppBackdrop`: root background
- `SectionEyebrow`: uppercase overline label
- `MetricPill`: compact metric/value pair
- `ScoreBar`: simple bar visualization
- `ProgressDots`: onboarding step indicator
- `appFieldStyle()`: standard field chrome
- `rootChromeVisibilityDrag(...)`: drag-based top chrome show/hide support

This design system matches the written docs: open layouts, quiet premium tone, strong use of negative space, and a preference for sections and rails over stacked bubble cards.

## 7. iOS Loading and Intro System

File: `main/ios/App/PathivonLoadingTransitionView.swift`

This file now defines the reusable app-wide loading and introduction behavior.

### `PathivonLoadingView`

This is the unified loading component the app uses for major loading states. Its structure is:

- full-screen `AppPalette.authHeroNavy` background
- centered Pathivon wordmark using `BrandLogo` if present
- optional progress spinner
- optional message text, only shown if progress is enabled

The current visual style intentionally mirrors the intro's opening frame.

### `PathivonIntroTransitionView`

This is the full-screen overlay intro transition shown above the real authenticated destination. Its behavior:

- renders the destination underneath
- draws two diagonal navy panels as an overlay
- places the Pathivon wordmark centered across both panels
- waits until the underlying destination is ready
- pauses
- splits the top-right and bottom-left diagonal panels away
- briefly keeps a backing layer to hide seam artifacts
- fades out the overlay entirely

Important current behavior:

- the split reveals the actual main page underneath, not a fake navy placeholder
- the wordmark is intentionally oversized relative to the standard nav wordmark
- the motion is tuned to start quickly and slow as the panels reach the corners

## 8. Student Flow: Authentication to Main App

### Login

File: `main/ios/Features/Authentication/LoginView.swift`

The login screen is a SwiftUI auth form with:

- sign up / log in mode switching
- school email entry
- date of birth for sign-up
- school selection and verification logic
- password entry
- terms/community guidelines acknowledgment
- non-student auth entry point
- timeout handling around auth actions

UI character:

- navy hero region at top
- form content in a lighter surface section below
- premium but direct rather than highly decorative

### Onboarding

File: `main/ios/Features/Onboarding/OnboardingView.swift`

Onboarding is a 3-step flow in the current code:

- Identity
- Academic
- Decision

It includes:

- animated rotating onboarding hero messages
- compact step chips
- progressive validation
- dynamic alternate-path controls depending on academic starting point
- home location and preferred location handling
- major loading based on selected school

This screen is where the student profile becomes decision-engine ready.

### Account setup

Contained in `RootView.swift` as `AccountSetupView`

This handles:

- username creation
- preferred name
- optional avatar upload via `PhotosPicker`
- moderation checks on username/name fields

The app distinguishes onboarding completion from account setup completion.

## 9. Student Main Shell

Primary file: `main/ios/App/MainTabView.swift`

`MainTabView` is the logged-in student shell. It is not a stock `TabView`; it is a custom navigation + drawer + chrome system.

### Current tabs

- `home`
- `explore`
- `simulator`
- `dm`
- `profile`

### Key shell behavior

- custom top chrome
- custom bottom navigation
- left-edge sidebar drawer
- drawer drag interaction that only activates when swipe starts in the leftmost fifth of the screen or when drawer is already open
- shell corner radius and offset animation while drawer is active
- custom top-avatar visibility behavior

### Sidebar

The student sidebar exposes destinations such as:

- public profile
- plus
- history
- followed creators
- help center
- notifications
- compare
- plan

The shell is visually more ambitious than a stock iOS tab bar. It behaves closer to a custom app container with a slide-out drawer and floating chrome.

## 10. Home Surface

File: `main/ios/Features/Home/HomeView.swift`

This is one of the most actively evolved screens in the project.

### Current structure

- vertically scrolling `ScrollView`
- content inset that accounts for custom top chrome
- pull-to-refresh indicator
- `LazyVStack` feed
- navy full-screen background
- continuous-flow feed instead of isolated card bubbles

### Feed modes

`HomeFeedMode`:

- `For You`
- `Following`

This mode is exposed in the top chrome under the profile/logo/notification row and functions as a compact sub-heading selector.

### Feed behavior

- `For You` uses personalized feed ranking
- `Following` filters feed items to followed creators
- loading more triggers near the end of the list
- refreshable pull-down triggers feed refresh

### Visual style

The entire Home feed is now intended to read as one surface:

- same navy background across the whole page
- white content against navy
- subtle separators rather than chunky post bubbles
- quieter, more editorial stream feel

### Content model

The feed is driven by `DashboardContentMatch`, combining a post with optional creator metadata. Content can represent creator posts, market updates, and other trusted information surfaces.

## 11. Simulator / Dashboard Decision Surface

Main implementation lives in `HomeView.swift` through `SimulatorOverviewView`

This is the recommendation-first analytical dashboard. It includes sections for:

- current best recommendation
- score drivers
- why the recommendation wins
- evidence strength / confidence
- backup path
- next moves
- saved scenarios
- recommendation history

This is where Pathivon's original product thesis is most legible. It turns a student's current path question into:

- one leading recommendation
- a backup recommendation
- a confidence framing
- a clear action sequence

## 12. Compare Surface

File: `main/ios/Features/Compare/CompareView.swift`

Compare is split into two major ideas:

- a Compare hub
- a deeper comparison workbench

### Compare hub

Offers entry points to:

- Pathivon Simulator
- comparison workbench
- planning flow

### Comparison workbench

Displays:

- confidence summary
- decision gap summary
- rationale for the leading path
- gain vs give-up explanation
- per-dimension comparison rows

This is effectively the product's "show your work" screen.

## 13. Plan Surface

File: `main/ios/Features/Plan/PlanView.swift`

Plan translates the recommendation into an action sequence. It frames planning as proof, not blind commitment.

Sections include:

- next-step summary
- how to use the plan
- what the plan is proving
- Stage 1: validate first
- Stage 2: commit next

The tone is very deliberate: Pathivon is trying to help students de-risk a decision before they overcommit.

## 14. Profile and Settings Surface

File: `main/ios/Features/Profile/ProfileView.swift`

This is a settings-heavy profile surface rather than a social-profile-first page.

Groups:

- Your account
- How Pathivon works for you
- Trusted voices
- Privacy and data
- Policies and safety
- Support
- Session

Capabilities include:

- edit account details
- preview public profile
- view verification state
- recommendation history count
- saved scenarios count
- follower/following access
- creator application access
- creator studio access if approved
- policy documents

This screen functions as both settings and activity control center.

## 15. Creator Surface

File: `main/ios/Features/Creator/CreatorRootView.swift`

The app already contains a distinct creator mode for trusted voices.

### Creator tabs

- Dashboard
- Profile
- Settings

### Creator shell character

- full navy background
- separate navigation stacks within each creator tab
- creator profile setup gate

### Creator settings areas

- profile details
- creator studio / publishing
- verification and trusted voice status
- policies and publishing
- support
- session

This supports the app's trusted-content layer, where approved creators can publish educational or market-relevant posts into Pathivon review.

## 16. Admin Surface

Routing for admin sessions is present in `RootView.swift` through `AdminRootView(session: session)`. The detailed admin view implementation was not fully inspected in this pass, but the state model in `AppSession` and `SupabaseLookupService.swift` shows existing support for:

- admin status and roles
- content report moderation
- creator access review
- creator post review/publishing authority

This suggests a three-sided product model:

- students
- creators
- admins/moderators

## 17. Core Data Models

Primary file: `main/ios/App/StudentModels.swift`

This is a large central model file. It defines both domain models and a large amount of preview/seed/static data.

### Major domain types

- `AcademicPathType`
- `AcademicPathOption`
- `VerifiedSchool`
- `RelocationPreference`
- `CostSensitivity`
- `AcademicStartingPoint`
- `RecommendationRunSource`
- `StudentProfile`
- `SessionSnapshot`
- `SchoolDirectory`
- `OnboardingOptions`

### Decision and preview support

- `InsightSnapshot`
- `SnapshotMetric`
- `ComparisonMetric`
- `SemesterMilestone`
- `PreviewLibrary`

### Feed/content support

- `DashboardFeedKind`
- `ContentInteractionType`
- `FeedContentType`
- `FeedContentFormat`
- `FeedMediaType`
- `FeedMediaAttachment`
- `FeedPageResult`
- `UserContentInteraction`
- `DashboardCreatorProfile`
- `DashboardContentPost`
- `DashboardContentMatch`
- `DashboardContentStudio`

### `StudentProfile`

This is the most important user-domain model. It stores:

- identity fields
- username/preferred name
- avatar
- DOB
- school email
- home location
- school and verification state
- class standing
- academic starting point
- current major
- alternate major/path
- additional paths
- graduation year
- primary goal
- preferred location
- relocation willingness
- cost sensitivity

It also contains helper logic such as:

- whether onboarding/account setup is complete
- whether a current major is required
- derived location summaries

## 18. Decision Engine

File: `main/ios/App/PathScenarioEngine.swift`

This file is the deterministic recommendation engine.

### Core types

- `RecommendationScores`
- `PathRecommendation`
- `ComparisonRow`
- `PathComparison`
- `PlanAction`
- `PathPlan`
- `PathScenario`
- `SavedPathScenario`
- `RecommendationRun`

### What the engine does

Given:

- a student profile
- available majors
- available academic paths

It:

- builds candidate paths
- scores them
- sorts them
- chooses a primary and backup recommendation
- produces confidence output
- creates rationale strings
- builds a comparison model
- builds a short plan

This is not an LLM-based engine in the code inspected here. It is rule-based and deterministic, which aligns with the product's preference for explainability and controlled output.

## 19. Feed Personalization Layer

Primary file: `main/ios/App/FeedPersonalizationService.swift`

The personalization system is represented through:

- `FeedPersonalizationSnapshot`
- `FeedPersonalizationService`

The docs and `AppSession` indicate that feed ranking uses:

- onboarding interests
- follow state
- saves/likes/dislikes
- blocks
- interaction history

The student's Home feed therefore aims to be adaptive while still remaining bounded and explainable.

## 20. Authentication Layer

Primary file: `main/ios/App/SupabaseAuthService.swift`

This defines:

- auth storage helpers
- Supabase client factory
- `AuthenticatedUser`
- `AuthServicing`
- `SupabaseAuthService`
- demo fallback auth service
- auth-specific errors

Important behavior visible from the app:

- session bootstrap and restore
- student login
- student sign-up
- non-student login/claim support
- debug/auth checkpoints for diagnosing auth flow issues

The presence of timeout and checkpoint logic suggests authentication reliability has been an active concern.

## 21. Profile Persistence Layer

Primary file: `main/ios/App/SupabaseProfileService.swift`

This defines:

- remote profile representation
- `ProfileServicing`
- `SupabaseProfileService`
- demo fallback profile service

It persists:

- profile fields
- alternative paths
- saved scenarios
- recommendation runs

This is the bridge between local app session state and durable cloud state.

## 22. Lookup and Content Layer

Primary file: `main/ios/App/SupabaseLookupService.swift`

This is one of the broadest service files in the repo. It contains:

- school-major lookup result types
- lookup catalogs
- dashboard content payloads
- interaction state models
- public student profile models
- follow list models
- comment/repost models
- admin models
- creator application models
- creator draft/submission models
- `LookupServicing`
- `ContentServicing`
- `SupabaseLookupService`
- `SupabaseContentService`
- demo services

This file represents a large amount of Pathivon's "network boundary" for:

- institutions and majors
- public profiles
- follows
- comments
- reactions
- reports
- creator applications
- creator publishing
- admin review
- dashboard feed content

## 23. Official Programs and School Data Services

File: `main/ios/App/CollegeScorecardProgramsService.swift`

This defines:

- `OfficialProgramsServicing`
- `HomeLocationServicing`
- `CollegeScorecardProgramsService`
- `CollegeScorecardLocationService`
- demo service fallbacks

Its role is to augment school-specific academic path data and likely tie against federal school/program datasets.

Related support files:

- `InstitutionDirectory.swift`
- `SuggestionMatcher.swift`

These support school lookup, matching, and suggestion quality.

## 24. Web Shell Overview

Main location: `main/web`

The web app is a Next.js application. It includes:

- `app/` router pages
- `components/`
- `lib/mock-data.ts`
- package and TypeScript config

### Layout shape

`components/app-shell.tsx` shows a sidebar-driven shell with nav links:

- Home
- Compare
- Plan
- Profile

It includes a compact brand mark and a sidebar note:

"One clear comparison, one useful next move, one calmer semester."

### Home/dashboard page

`main/web/app/app/page.tsx` renders:

- a hero insight section
- metrics grid
- best next move section
- saved scenarios section

The copy and structure clearly reflect the earlier Pathivon dashboard model, but the web version is far simpler than the current iOS experience.

### Mock data

`main/web/lib/mock-data.ts` contains hardcoded sample:

- student profile
- home snapshot
- compare rows
- plan steps
- saved scenarios
- data sources

This reinforces that the web side is currently more of a concept shell than the live canonical product.

## 25. Documentation Footprint

The `docs/` directory is substantial and important.

### Product and design docs

- `product-foundation.md`: core thesis and MVP framing
- `design-system.md`: brand and interface rules
- `mvp-surface-contract.md`: defines what each main surface is supposed to do
- `project-summary.md`: current handoff / canonical repo orientation

### Feed docs

- `feed-main-pages-implementation.md`: feed architecture and behavior
- `feed-personalization-implementation.md`: personalization rules and touched files

### Policy and safety docs

- `community-guidelines.md`
- `creator-standards.md`
- `moderation-enforcement-policy.md`
- `terms-outline.md`
- `non-student-access-operations.md`

### Data/import workflow docs

- `official-catalog-completion-plan.md`
- `secondary-path-candidate-queue.md`
- `worktree-school-import-workflow.md`

### SQL docs

- `supabase-profile-schema.sql`
- `supabase-content-schema.sql`
- many seed SQL files for institutions, majors, creator content, secondary paths, and market updates

## 26. Supabase Schema Design

Two major SQL schema files define the backend shape.

### Profile schema

File: `docs/supabase-profile-schema.sql`

This creates and evolves tables for:

- `user_profiles`
- `user_alternative_paths`
- `user_saved_scenarios`
- `user_recommendation_runs`
- `institutions`
- `program_taxonomy`
- `institution_programs`
- `institution_secondary_paths`
- `official_institution_majors`

This is the student decision and academic reference layer.

### Content schema

File: `docs/supabase-content-schema.sql`

This creates and evolves tables for:

- `creator_profiles`
- `admin_users`
- `creator_access_requests`
- `creator_verification_applications`
- `creator_posts`
- `creator_post_tags`
- `creator_post_media`

The inspected portion already shows the trusted-voice and moderation content system. Combined with the models in `SupabaseLookupService.swift`, this supports Pathivon's creator and admin planes.

## 27. Data Directory

The `data/` folder contains curated reference and content inputs.

### `data/official_secondary_paths/`

A large collection of school-specific JSON files for secondary paths such as minors, certificates, and related academic options.

### `data/official_catalog_majors/`

Curated institution-specific official major lists.

### `data/market_updates/`

Approved market/context updates in JSON form, intended for the content/feed layer.

### `data/market_update_candidates/`

Candidate market updates waiting for review or promotion.

### `data/market_update_sources/`

Source query definitions, including `gnews_queries.json`.

This data layer tells you the product is not only app UI. It also includes an editorial/reference pipeline for feeding the app trustworthy academic and market context.

## 28. Tools Directory

The `tools/` folder contains the repo's operational scripts.

### Academic/reference generation

- `generate_supabase_lookup_seed.py`
- `generate_official_catalog_majors_seed.py`
- `generate_secondary_paths_seed.py`
- `generate_secondary_path_candidates.py`
- `extract_acalog_majors.py`

### Market/content operations

- `generate_market_updates_seed.py`
- `import_gnews_market_updates.py`
- `list_market_update_candidates.py`
- `promote_market_update_candidates.py`

### Institution import

- `import_institutions.py`
- `import_institutions_from_bigfuture.py`
- `import_institution_programs.py`

### Validation

- `validate_official_catalog_majors.py`
- `validate_secondary_paths.py`

Example: `generate_supabase_lookup_seed.py` reads schools and majors from the source Swift files and emits SQL for populating institutions and taxonomy tables. That is a strong signal that this repo treats app code and backend seed generation as tightly coupled.

## 29. Asset System

Location: `main/ios/Resources/Assets.xcassets`

Main assets:

- `AppIcon`
- `AuthHeroLogo`
- `BrandLogo`

`BrandLogo` is the reusable Pathivon wordmark used across loading, intro, and top-chrome branding. The app supports light and dark variants.

## 30. UI Character, Screen by Screen

### Login

- navy hero
- form-led lower section
- institutional verification tone
- premium but not flashy

### Onboarding

- minimal and guided
- rotating supportive hero messaging
- segmented step structure
- high information density, but controlled

### Intro / launch transition

- full-screen navy overlay
- centered oversized Pathivon wordmark
- diagonal split reveal into the real page behind it

### Home

- editorial continuous feed
- navy surface across the whole page
- white text and subdued dividers
- compact top sub-tabs for feed mode

### Simulator

- analysis-first dashboard
- recommendation, confidence, and next-move emphasis

### Compare

- structured proof of why one path currently wins

### Plan

- action rail
- validation before commitment framing

### Profile

- settings/control center rather than vanity profile

### Creator

- full navy branded trusted-voice surface
- publishing and profile operations

## 31. Architectural Strengths

- Strong product coherence between code and docs
- Deterministic recommendation engine is easier to inspect and trust
- Unified app session makes it easy to understand the main state graph
- iOS design system is opinionated and aligned with the written brand rules
- Real data pipeline exists for majors, secondary paths, and market updates
- Creator/admin trust layers already exist instead of being hand-wavy future concepts

## 32. Architectural Tradeoffs and Risks

- `AppSession.swift` is large and central; it is powerful but can become brittle
- `StudentModels.swift` is doing a lot of jobs at once: domain models, seed data, helpers, preview data
- `SupabaseLookupService.swift` is very broad and may be a future refactor target
- iOS and web are no longer at equal maturity; drift is already present
- some features appear deeply productized before being broken into smaller modules, which is efficient short term but raises long-term maintenance complexity

## 33. Current Working Tree State

At the time of this dossier, the repo has a dirty working tree with active edits. Notable modified or newly added files include:

- `main/ios/App/AppSession.swift`
- `main/ios/App/MainTabView.swift`
- `main/ios/App/RootView.swift`
- `main/ios/App/StudentModels.swift`
- `main/ios/App/SupabaseAuthService.swift`
- `main/ios/App/SupabaseLookupService.swift`
- `main/ios/App/SupabaseProfileService.swift`
- `main/ios/App/mainApp.swift`
- `main/ios/Features/Authentication/LoginView.swift`
- `main/ios/Features/Creator/CreatorRootView.swift`
- `main/ios/Features/Home/HomeView.swift`
- `main/ios/Features/Profile/ProfileView.swift`
- `main/ios/App/FeedPersonalizationService.swift`
- `main/ios/App/PathivonLoadingTransitionView.swift`
- `main/ios/App/SplitVDiagonalMask.swift`
- `docs/feed-main-pages-implementation.md`
- `docs/feed-personalization-implementation.md`

This matters because the repo is actively evolving. Any summary of "the current state" should be treated as a snapshot, not a frozen final release.

## 34. What This Project Is, In One Sentence

Pathivon is a navy-branded, trust-first student decision platform whose main iOS app combines verified profile inputs, school/path lookup data, deterministic recommendation logic, and a curated content/feed layer to help students decide whether to stay, switch, or expand their academic path with more clarity and less guesswork.

## 35. Recommended Use of This Dossier

Use this file as:

- a download-ready project handoff
- a product onboarding brief for a new engineer or designer
- a map of where to read next in the repo
- a compact explanation of what is live, what is supporting infrastructure, and what is still concept-shell territory

If a deeper technical appendix is needed later, the next best expansion would be a second file that inventories each iOS file line-by-line and each service method-by-method.
