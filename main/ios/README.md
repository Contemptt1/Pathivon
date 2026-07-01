# Pathivon iOS app (internal name: `main`)

SwiftUI iOS app. The Xcode project is **`main.xcodeproj`** (target/scheme `main`, bundle `com.projectgrad.main`). Internals are never renamed to "Pathivon" — that is the public brand only.

Open and run:

```
open /Users/lukelemay/Documents/ProjectGrad/main/ios/main.xcodeproj
```

Build verification (what "done" means for any code change):

```
xcodebuild -project main.xcodeproj -scheme main \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath ../../.derived CODE_SIGNING_ALLOWED=NO build
```

DEBUG-only screenshot/verification helpers (never shipped; see repo `CLAUDE.md`):
- `-PathivonDebugAutoLogin` — mock authenticated student session
- `-PathivonDebugInitialTab explore|simulator|dm|profile` — open a specific tab

Structure: `App/` (session, engine, services, shell) · `Design/` (`AppTheme` legacy tokens + `PathivonDesignSystem` premium system) · `Features/` (Authentication, Onboarding, Home, Explore, Compare, Plan, Profile, Creator).

History note: the legacy XcodeGen project (`Pathivon.xcodeproj` + `project.yml`) was removed 2026-07-01; recover from git history if ever needed.
