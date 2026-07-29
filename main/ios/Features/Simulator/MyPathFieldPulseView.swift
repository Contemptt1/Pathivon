import SwiftUI

// MARK: - Field pulse module (simulator remodel S4-C, plan §6·2)
//
// MODULE 2 of the living dashboard: up to 3 recent market updates filtered to
// the path's field(s), reusing the SAME curated market-updates pipeline + tag
// vocabulary the main feed already keys on (`AppSession.dashboardPosts`,
// `FeedInterestCluster.contentTags` — see `FeedPersonalizationService.swift`).
// No separate data source, no engagement ranking: deterministic tag overlap,
// newest-first, capped at 3. Calm density — a quiet advisor, not a feed — so
// this renders a compact row idiom (title + source/date), NOT a full
// `FeedContentCard`. Tapping a row opens the SAME `FeedPostDetailView` a market
// update opens from the feed. An honestly quiet field shows a quiet inline
// note, never padded with loosely-related items (plan §6·2: "quiet week in
// your field").
struct MyPathFieldPulseModule: View {
    @ObservedObject var session: AppSession
    /// The anchor path's resolved interest cluster (`MyPathMatch.cluster`,
    /// set by `PathScenarioEngine` from `MajorTaxonomy`). `nil` for an
    /// undecided/unmapped major — the honest response is the quiet empty
    /// state, never a loose "show everything" fallback.
    let cluster: FeedInterestCluster?

    @State private var selectedPost: DashboardContentPost?
    @State private var showingDetail = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var updates: [DashboardContentPost] {
        Self.relevantUpdates(cluster: cluster, posts: session.dashboardPosts)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            Text("Field pulse")
                .font(PDS.TypeScale.sectionTitle)
                .foregroundStyle(AppPalette.ink)

            if updates.isEmpty {
                emptyState
            } else {
                VStack(spacing: PDS.Space.sm) {
                    ForEach(updates) { post in
                        row(for: post)
                    }
                }
            }
        }
        .navigationDestination(isPresented: $showingDetail) {
            if let selectedPost {
                FeedPostDetailView(session: session, item: detailItem(for: selectedPost))
            }
        }
    }

    // MARK: Rows — compact idiom, not the full feed card (calm density)

    private func row(for post: DashboardContentPost) -> some View {
        Button {
            selectedPost = post
            showingDetail = true
        } label: {
            HStack(alignment: .top, spacing: PDS.Space.md) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(post.headline)
                        .font(PDS.TypeScale.bodyStrong)
                        .foregroundStyle(AppPalette.ink)
                        // S6-A: 2 lines is right for the calm compact idiom at
                        // ordinary sizes, but at accessibility sizes it clipped
                        // most headlines mid-word. Let it run longer there.
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 5 : 2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(post.sourceLabel) • \(post.timestampLabel)")
                        .font(PDS.TypeScale.label)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: PDS.Space.sm)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, PDS.Space.lg)
            .padding(.vertical, PDS.Space.md)
            .background(AppPalette.surfaceRaised)
            .overlay(
                RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous)
                    .stroke(AppPalette.line, lineWidth: PDS.Border.hairline)
            )
            .clipShape(RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Same destination a market update opens from the feed (`FeedContentCard`
    /// → `FeedPostDetailView`). `DashboardContentMatch` isn't produced by the
    /// dashboard's own ranking (this module never ranks by relevance score),
    /// so the wrapper mirrors the codebase's existing synthetic-match idiom
    /// (`StudentSavedPostsView` in `MainTabView.swift`) rather than inventing
    /// a new detail surface.
    private func detailItem(for post: DashboardContentPost) -> DashboardContentMatch {
        let creator = post.creatorID.flatMap { id in
            session.dashboardCreators.first { $0.id == id }
        }
        return DashboardContentMatch(
            post: post,
            creator: creator,
            relevanceReason: "Matches your path's field",
            relevanceScore: 0
        )
    }

    // MARK: Empty state — honest, quiet (plan §6·2)
    //
    // A lighter inline note fits the calm dashboard better than the full
    // `PDSEmptyState` (that component's icon + title + message is sized for a
    // whole screen going empty, not one module inside a living companion).
    private var emptyState: some View {
        HStack(alignment: .top, spacing: PDS.Space.sm) {
            Image(systemName: "leaf")
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            Text("A quiet week in your field. Check back soon.")
                .font(PDS.TypeScale.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PDS.Space.lg)
        .padding(.vertical, PDS.Space.lg)
        .background(AppPalette.surfaceRaised)
        .overlay(
            RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous)
                .stroke(AppPalette.line, lineWidth: PDS.Border.hairline)
        )
        .clipShape(RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous))
    }

    // MARK: Filtering — deterministic, tag/cluster-based (plan §6·2)
    //
    // Honest match rule: the path's resolved interest cluster (the SAME
    // `FeedInterestCluster` the My Path engine already resolves the anchor
    // major/path onto via `MajorTaxonomy`, carried on `MyPathMatch.cluster`)
    // filtered against `FeedInterestCluster.contentTags` — the SAME tag
    // vocabulary `FeedPersonalizationService`/the main feed already uses to
    // key curated market updates to a student's interests. Reusing this table
    // (instead of inventing a parallel field↔tag mapping) is what keeps the
    // match honest: it's the one vocabulary the curated pipeline already
    // agrees on. No cluster resolved (undecided/unmapped major) ⇒ no
    // confident field signal ⇒ empty, never a loose "show everything"
    // fallback (mirrors the fail-closed posture used for citations and
    // strengths-fit elsewhere in the engine). Newest-first by `publishedAt`
    // (ties break on `id` for full determinism, same pattern as
    // `MyPathCheckIn.trendSeries`), capped at `limit`. No engagement ranking,
    // no randomness — a pulse, not a feed.
    static func relevantUpdates(
        cluster: FeedInterestCluster?,
        posts: [DashboardContentPost],
        limit: Int = 3
    ) -> [DashboardContentPost] {
        guard let cluster else { return [] }
        let fieldTags = Set(cluster.contentTags)
        guard !fieldTags.isEmpty else { return [] }

        let matches = posts.filter { post in
            post.kind == .marketUpdate && !Set(post.tags).isDisjoint(with: fieldTags)
        }

        let sorted = matches.sorted { lhs, rhs in
            let lhsDate = lhs.publishedAt ?? .distantPast
            let rhsDate = rhs.publishedAt ?? .distantPast
            if lhsDate == rhsDate { return lhs.id < rhs.id }
            return lhsDate > rhsDate
        }

        return Array(sorted.prefix(limit))
    }
}
