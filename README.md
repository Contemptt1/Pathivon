# Pathivon

Greenfield scaffold for the student path analytics MVP described in `/Users/lukelemay/Downloads/student_path_analytics_project_brief_scrubbed.docx`.

## What is included

- `main/web`: a Next.js App Router shell for login, onboarding, dashboard, compare, plan, and profile flows.
- `main/ios`: a generated Xcode project plus SwiftUI app shell for Pathivon that mirrors the same information architecture and design language.
- `docs/product-foundation.md`: product and architecture decisions translated from the brief.
- `docs/design-system.md`: shared UI rules for both platforms.

## Current assumptions

- The iOS app brand is now `Pathivon`.
- Version 1 is a decision-support product, not a predictor.
- Authentication, onboarding, and core comparison flows are first; deep school-specific degree logic comes later.
- The web shell is ready to install and run after dependency install.
- The iOS shell is now generated as `main/ios/Pathivon.xcodeproj` and has been built successfully for the iOS Simulator SDK.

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
