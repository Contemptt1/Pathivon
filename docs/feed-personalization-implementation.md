# Feed Personalization Implementation

## What Changed

- The student front door remains the dashboard shell in `MainTabView`, but the feed content is now behavior-aware instead of static.
- Feed interactions now capture:
  - `like`
  - `dislike`
  - `save`
  - `block`
  - `open`
- The home dashboard and explore feed now rerank content using onboarding interests, follow state, and stored interaction history.
- Blocked creators and blocked posts are filtered out before ranking.
- The simulator/compare flow stays in the app, but the dashboard remains the primary landing experience.
- Content-target writes now use `FeedContentType` instead of raw content-type strings at the app boundary.
- Optimistic interaction logging now rolls back on write failure so local ranking state cannot drift from persisted backend state.

## Files Touched

- `main/ios/App/AppSession.swift`
- `main/ios/App/FeedPersonalizationService.swift`
- `main/ios/App/MainTabView.swift`
- `main/ios/App/StudentModels.swift`
- `main/ios/App/SupabaseLookupService.swift`
- `main/ios/Features/Home/HomeView.swift`
- `main/ios/Pathivon.xcodeproj/project.pbxproj`
- `docs/supabase-content-schema.sql`

## Schema Changes

Added backend support in `docs/supabase-content-schema.sql` for:

- `public.user_content_interactions`
- `public.user_blocked_content`
- `public.user_blocked_creators`

These tables are RLS-protected and scoped to the authenticated user.

## How The Ranking Works

`FeedPersonalizationService` applies a deterministic scoring pass over candidate feed items.

### Hard filters

- Exclude blocked creators.
- Exclude blocked posts.

### Positive signals

- `save`: strongest positive signal
- `like`: strong positive signal
- `open`: weak positive signal
- followed creator: explicit creator affinity boost
- onboarding interests: baseline tag boost

### Negative signals

- `dislike`: strong negative signal for the post, creator, tags, and content kind
- `block`: hard exclusion

### Additional blend factors

- creator affinity
- tag/topic affinity
- content-kind affinity
- recency decay

### Hardening details

- Repeated opens are capped per content item inside the ranking service, so passive viewing cannot outweigh stronger signals like likes and saves.
- Interaction history decays over time, but it decays more slowly than post recency.
- Creator-block logging records one representative creator-post block interaction instead of one block event per visible post.
- Explicit blocked sets still remove content immediately, independent of affinity scoring.

## Extensibility Path

The current structures are designed so later ranking inputs can plug in without rewriting the foundation:

- followed creators
- followed topics
- onboarding interests
- educator content
- job-market/news relevance
- derived long-term preference scores

The current implementation already supports creator IDs, tags, content types, and interaction history as separate inputs.

## Notes

- The current MVP uses the existing content service and seeded dashboard content when live backend content is sparse.
- Opens are intentionally weaker than likes and saves.
- Repeated opens are throttled in session before persistence, and also capped again inside the ranking service.
