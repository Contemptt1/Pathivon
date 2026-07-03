import SwiftUI

// Legacy dashboard rails/panels, extracted verbatim from HomeView.swift
// (2026-07-02 structure pass). NOTE: nothing references these views today —
// they predate the current feed. Kept pending a founder call on removal.

private struct DashboardUpdateRail: View {
    @ObservedObject var session: AppSession
    let items: [DashboardContentMatch]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 18) {
                ForEach(items) { item in
                    DashboardUpdateCard(session: session, item: item)
                }
            }
        }
    }
}

private struct DashboardUpdateCard: View {
    @ObservedObject var session: AppSession
    let item: DashboardContentMatch
    @State private var showingPostDetail = false
    @State private var showingCreatorProfile = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(item.post.kind.title.uppercased())
                .font(AppTypography.label)
                .tracking(1.0)
                .foregroundStyle(AppPalette.navy)

            Button {
                showingPostDetail = true
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    Text(item.post.title)
                        .font(AppTypography.bodyStrong)
                        .foregroundStyle(AppPalette.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(item.post.summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("\(item.post.sourceLabel) • \(item.post.timestampLabel)")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Text(item.relevanceReason)
                        .font(.caption)
                        .foregroundStyle(AppPalette.navySoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)

            HStack(spacing: 10) {
                if let creator = item.creator {
                    FollowPillButton(
                        isFollowing: session.isFollowingCreator(creator.id),
                        count: session.followerCount(for: creator.id)
                    ) {
                        Task { await session.toggleCreatorFollow(creatorID: creator.id) }
                    }

                    Button("View profile") {
                        showingCreatorProfile = true
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppPalette.navy)
                }

                Spacer()

                if item.post.kind == .marketUpdate {
                    BlockIconButton {
                        Task { await session.blockContent(item.post) }
                    }
                }

                SaveIconButton(isSaved: session.isSavedContent(item.post)) {
                    Task { await session.toggleSavedContent(item.post) }
                }
            }
        }
        .frame(width: 272, alignment: .leading)
        .padding(.vertical, 8)
        .navigationDestination(isPresented: $showingPostDetail) {
            FeedPostDetailView(session: session, item: item)
        }
        .navigationDestination(isPresented: $showingCreatorProfile) {
            if let creator = item.creator {
                PublicCreatorProfileView(session: session, creator: creator)
            }
        }
    }
}

private struct DashboardFollowingPanel: View {
    @ObservedObject var session: AppSession
    let items: [DashboardContentMatch]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                DashboardVoiceRow(session: session, item: item)

                if index < items.count - 1 {
                    DashboardDivider()
                }
            }
        }
    }
}

private struct DashboardVoiceRow: View {
    @ObservedObject var session: AppSession
    let item: DashboardContentMatch
    @State private var showingPostDetail = false
    @State private var showingComments = false
    @State private var showingReportSheet = false
    @State private var showingCreatorProfile = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button {
                    if item.creator != nil {
                        showingCreatorProfile = true
                    }
                } label: {
                    Text(item.creator?.displayName ?? item.post.sourceLabel)
                        .font(AppTypography.bodyStrong)
                        .foregroundStyle(AppPalette.ink)
                }
                .buttonStyle(.plain)

                if item.creator?.isVerified == true {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(AppPalette.navy)
                }

                Spacer()

                Text(item.post.timestampLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let creator = item.creator {
                Text("\(creator.roleTitle) • \(creator.organization)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button {
                showingPostDetail = true
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.post.title)
                        .font(AppTypography.bodyStrong)
                        .foregroundStyle(AppPalette.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(item.post.summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(item.relevanceReason)
                        .font(.caption)
                        .foregroundStyle(AppPalette.navySoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)

            HStack(spacing: 10) {
                if let creator = item.creator {
                    FollowPillButton(
                        isFollowing: session.isFollowingCreator(creator.id),
                        count: session.followerCount(for: creator.id)
                    ) {
                        Task { await session.toggleCreatorFollow(creatorID: creator.id) }
                    }
                }

                Spacer()

                if item.post.kind != .marketUpdate {
                    ReactionPillButton(
                        systemImage: "arrow.2.squarepath",
                        count: session.repostCount(for: item.post.id),
                        isSelected: session.hasReposted(item.post.id)
                    ) {
                        Task { await session.toggleRepost(for: item.post) }
                    }

                    ReactionPillButton(
                        systemImage: "hand.thumbsup",
                        count: session.likeCount(for: item.post.id),
                        isSelected: session.currentReaction(for: item.post.id) == .like
                    ) {
                        Task { await session.toggleReaction(.like, for: item.post) }
                    }

                    ReactionPillButton(
                        systemImage: "hand.thumbsdown",
                        count: session.dislikeCount(for: item.post.id),
                        isSelected: session.currentReaction(for: item.post.id) == .dislike
                    ) {
                        Task { await session.toggleReaction(.dislike, for: item.post) }
                    }

                    CommentsPillButton(count: session.commentCount(for: item.post.id)) {
                        showingComments = true
                    }
                }

                if item.post.kind != .marketUpdate {
                    ReportIconButton {
                        showingReportSheet = true
                    }

                    BlockIconButton {
                        if let creatorID = item.creator?.id {
                            Task { await session.blockCreator(creatorID: creatorID) }
                        } else {
                            Task { await session.blockContent(item.post) }
                        }
                    }
                }

                SaveIconButton(isSaved: session.isSavedContent(item.post)) {
                    Task { await session.toggleSavedContent(item.post) }
                }
            }
        }
        .padding(.vertical, 14)
        .navigationDestination(isPresented: $showingPostDetail) {
            FeedPostDetailView(session: session, item: item)
        }
        .navigationDestination(isPresented: $showingComments) {
            PostCommentsSheet(session: session, post: item.post)
        }
        .navigationDestination(isPresented: $showingReportSheet) {
            ReportContentSheet(session: session, post: item.post, comment: nil)
        }
        .navigationDestination(isPresented: $showingCreatorProfile) {
            if let creator = item.creator {
                PublicCreatorProfileView(session: session, creator: creator)
            }
        }
    }
}

private struct DashboardActionRow: View {
    let systemImage: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(AppPalette.navy)
                .frame(width: 24, height: 24)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(AppTypography.bodyStrong)
                    .foregroundStyle(AppPalette.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.top, 4)
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}

private struct DashboardFeedPlaceholder: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Your broader Pathivon feed will live here.")
                .font(AppTypography.bodyStrong)
                .foregroundStyle(AppPalette.ink)

            Text("As following and educator posting are added, this section will surface job-market news, student-relevant updates, and school or career information tied to the people and organizations you follow.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 0) {
                DashboardFeedRow(
                    title: "Educator and market updates",
                    detail: "Followed sources will show up here once the broader Pathivon feed is wired."
                )
                DashboardDivider()
                DashboardFeedRow(
                    title: "Student-relevant signals",
                    detail: "This area will later surface labor-market, internship, and school-context updates that matter to your direction."
                )
            }
        }
    }
}

private struct DashboardFeedRow: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(AppTypography.bodyStrong)
                .foregroundStyle(AppPalette.ink)

            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 14)
    }
}

private struct DashboardSnapshotPanel: View {
    let scenario: PathScenario?
    let savedScenarioCount: Int
    let recommendationRunCount: Int

    var body: some View {
        VStack(spacing: 0) {
            DashboardSnapshotRow(
                label: "Current direction",
                value: scenario?.primaryRecommendation.label ?? "No active recommendation yet"
            )
            DashboardDivider()
            DashboardSnapshotRow(
                label: "Confidence",
                value: scenario.map { "\($0.confidenceLabel) \($0.confidenceValue)" } ?? "Waiting for simulator run"
            )
            DashboardDivider()
            DashboardSnapshotRow(
                label: "Saved scenarios",
                value: "\(savedScenarioCount)"
            )
            DashboardDivider()
            DashboardSnapshotRow(
                label: "Recorded runs",
                value: "\(recommendationRunCount)"
            )
        }
    }
}

private struct DashboardSnapshotRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .font(AppTypography.label)
                .foregroundStyle(.secondary)

            Spacer()

            Text(value)
                .font(AppTypography.bodyStrong)
                .foregroundStyle(AppPalette.ink)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 14)
    }
}
