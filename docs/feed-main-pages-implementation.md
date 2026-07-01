# Pathivon Main Pages Feed Pass

## What Changed

- Home stays dashboard-first, but now uses a vertical live feed instead of fixed horizontal/news blocks.
- Explore now uses the same feed pool and supports refresh plus load-more behavior while keeping topic and search filtering.
- Feed content now supports:
  - `post` and `article` formats
  - headline/title
  - summary
  - body
  - hashtags
  - media attachments
- Creator publishing drafts now support:
  - format selection (`post` or `article`)
  - media attachment inputs

## Feed Loading Model

- The app maintains one loaded content pool in `AppSession` through `dashboardPosts` and `dashboardCreators`.
- Initial load:
  - `fetchFeedPage(limit:publishedBefore:nil)`
- Load more:
  - `fetchFeedPage(limit:publishedBefore: oldestLoadedDashboardPostDate)`
- Refresh:
  - `fetchFeedRefresh(limit:publishedAfter: newestLoadedDashboardPostDate)`
- New pages are merged by ID to avoid duplicates.
- The existing personalization layer then reranks the loaded pool deterministically.

## Content Model Notes

- `DashboardContentPost` was widened instead of replaced.
- New fields include:
  - `body`
  - `hashtags`
  - `contentFormat`
  - `mediaAttachments`
  - `sourceURL`
  - `creatorPostType`
- This keeps current interactions, saving, blocking, commenting, and personalization logic working on the same base content type.

## Schema Extensions

- `creator_posts.content_format`
- `creator_posts.cover_image_url`
- `creator_post_media`

These changes support richer creator publishing without requiring a second content system.

## Future Extension Path

- Move candidate generation server-side while keeping the current explainable scoring pass.
- Add media upload/storage handling rather than URL-based draft entry.
- Add hashtag discovery/follows using the existing tag tables and `user_topic_follows`.
- Expand market/news media beyond the current single-image fallback model.
