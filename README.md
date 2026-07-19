# Pathivon

Greenfield scaffold for the student path analytics MVP described in `/Users/lukelemay/Downloads/student_path_analytics_project_brief_scrubbed.docx`.

## What is included

- `main/web`: a Next.js App Router shell for login, onboarding, dashboard, compare, plan, and profile flows.
- `main/ios`: a generated Xcode project plus SwiftUI app shell for Pathivon that mirrors the same information architecture and design language.
- `docs/product-foundation.md`: product and architecture decisions translated from the brief.
- `docs/design-system.md`: shared UI rules for both platforms.
- `docs/worktree-school-import-workflow.md`: Git/worktree process for parallel school imports.

## Current assumptions

- The iOS app brand is now `Pathivon`.
- Version 1 is a decision-support product, not a predictor.
- Authentication, onboarding, and core comparison flows are first; deep school-specific degree logic comes later.
- The web shell is ready to install and run after dependency install.
- The iOS app project is `main/ios/main.xcodeproj` (scheme `main`, bundle `com.projectgrad.main`). The legacy XcodeGen-generated `Pathivon.xcodeproj` was removed 2026-07-01 — internals stay named `main`; "Pathivon" is the public brand only.

## Local configuration (secrets)

Secrets are **not** committed. Create them locally after cloning:

- **iOS:** copy `main/ios/Resources/SupabaseConfig.example.plist` to
  `main/ios/Resources/SupabaseConfig.plist` and fill in your Supabase project
  `SUPABASE_URL` and `SUPABASE_ANON_KEY` (the public, RLS-protected `anon` key —
  never the `service_role` key).
- **Tooling / web / migrations:** create a `.env.local` with your own
  `SUPABASE_*` and `GNEWS_API_KEY` values. Both `SupabaseConfig.plist` and
  `.env.local` are gitignored.

## Web run steps

```bash
cd /Users/lukelemay/Documents/ProjectGrad/main/web
npm install
npm run dev
```

## Next implementation targets

1. Wire real authentication and persistence.
2. Replace mock data with a first public-data ingestion layer.
3. Boot a simulator or device and verify the iOS flows interactively in Xcode.

## School import workflow

Official secondary path data now lives in one file per institution under
`/Users/lukelemay/Documents/ProjectGrad/data/official_secondary_paths/`.

Regenerate the aggregate JSON and SQL seed from those files with:

```bash
python3 /Users/lukelemay/Documents/ProjectGrad/tools/generate_secondary_paths_seed.py
```
