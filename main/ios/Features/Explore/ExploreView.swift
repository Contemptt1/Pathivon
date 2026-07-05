import SwiftUI

// Explore surface, extracted verbatim from App/MainTabView.swift
// (2026-07-02, blueprint §3.7). The unreferenced ExploreFeedRow was
// removed in the founder-approved dead-code cleanup (2026-07-05).

enum ExploreMode: String, CaseIterable {
    case news = "News"
    case voices = "Voices"
}

struct ExploreView: View {
    @ObservedObject var session: AppSession
    let topContentInset: CGFloat
    let onTopAvatarVisibilityChange: (Bool) -> Void
    @State private var searchText = ""
    @State private var selectedTopic = "For You"
    @State private var selectedMode: ExploreMode = .news
    @State private var lastScrollDirection: RootChromeScrollDirection?

    var body: some View {
        let topicLabels = session.personalizedTopicLabels()
        let feedItems = session.personalizedExploreFeed(
            selectedTopic: selectedTopic,
            searchText: searchText
        )
        let featuredCreators = session.personalizedFeaturedCreators()
        let visibleFeedItems = selectedMode == .news
            ? feedItems.filter { $0.post.kind == .marketUpdate }
            : feedItems.filter { $0.post.kind != .marketUpdate }

        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: PDS.Space.xxl) {
                ExploreHeader(anchorLabel: anchorLabel)

                ExploreModePicker(selectedMode: $selectedMode)

                PDSSearchBar(
                    text: $searchText,
                    placeholder: selectedMode == .news
                        ? "Search news, topics, industries, or schools"
                        : "Search voices, posts, educators, or organizations"
                )

                ExploreSection(title: "Topics", eyebrow: "Browse") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: PDS.Space.xl) {
                            ForEach(topicLabels, id: \.self) { topic in
                                ExploreTopicChip(
                                    title: topic,
                                    isSelected: selectedTopic == topic
                                ) {
                                    selectedTopic = topic
                                }
                            }
                        }
                    }
                }

                if selectedMode == .news {
                    ExploreSection(title: "Market updates", eyebrow: "For you") {
                        feedList(items: visibleFeedItems)
                    }
                } else {
                    ExploreSection(title: "Trusted voices", eyebrow: "Verified creators") {
                        feedList(items: visibleFeedItems)
                    }

                    ExploreSection(title: "Recommended creators", eyebrow: "Who to follow") {
                        VStack(spacing: 0) {
                            ForEach(Array(featuredCreators.enumerated()), id: \.element.id) { index, creator in
                                ExploreCreatorRow(session: session, creator: creator)

                                if index < featuredCreators.count - 1 {
                                    ExploreDivider()
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, topContentInset)
            .padding(.bottom, 108)
        }
        .rootChromeVisibilityDrag(
            lastDirection: $lastScrollDirection,
            onVisibilityChange: onTopAvatarVisibilityChange
        )
        .toolbar(.hidden, for: .navigationBar)
        .screenBackground()
        .onAppear {
            onTopAvatarVisibilityChange(true)
        }
        .task {
            await session.ensureDashboardFeedLoaded()
        }
        .refreshable {
            await session.refreshDashboardFeed()
        }
    }

    @ViewBuilder
    private func feedList(items: [DashboardContentMatch]) -> some View {
        LazyVStack(spacing: PDS.Space.lg) {
            if items.isEmpty && session.isLoadingDashboardFeed {
                PDSSkeletonRows(count: 3)
                    .padding(.vertical, PDS.Space.md)
            } else if items.isEmpty {
                ExploreEmptyState(
                    title: selectedMode == .news ? "No news matches yet" : "No trusted voices match yet",
                    detail: selectedMode == .news
                        ? "Try a broader topic or clear the search to surface more source-backed updates."
                        : "Try a broader topic or clear the search to surface more verified creators and posts."
                )
            } else {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    FeedContentCard(session: session, item: item, canvasStyle: .adaptive)
                        .onAppear {
                            if index >= max(0, items.count - 3) {
                                Task { await session.loadMoreDashboardFeedIfNeeded(after: item.post.id) }
                            }
                        }
                }

                if session.isLoadingMoreDashboardFeed {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, PDS.Space.md)
                }
            }
        }
    }

    private var anchorLabel: String {
        if let scenario = session.currentScenario {
            return scenario.primaryRecommendation.label
        }

        if !session.profile.currentMajorValue.isEmpty {
            return session.profile.currentMajorValue
        }

        let goal = session.profile.primaryGoal.trimmingCharacters(in: .whitespacesAndNewlines)
        return goal.isEmpty ? "the paths you care about" : goal.lowercased()
    }
}

private struct ExploreModePicker: View {
    @Binding var selectedMode: ExploreMode

    var body: some View {
        PDSSegmentedControl(
            options: ExploreMode.allCases,
            selection: $selectedMode,
            title: { $0.rawValue }
        )
    }
}

private struct ExploreHeader: View {
    let anchorLabel: String

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.sm) {
            Text("Explore")
                .font(PDS.TypeScale.display)
                .foregroundStyle(AppPalette.ink)

            Text(summaryLine)
                .font(PDS.TypeScale.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var summaryLine: String {
        "Browse updates, voices, and path signals around \(anchorLabel)."
    }
}

private struct ExploreSection<Content: View>: View {
    let title: String
    let eyebrow: String
    private let content: Content

    init(title: String, eyebrow: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.eyebrow = eyebrow
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            PDSSectionHeader(title: title, eyebrow: eyebrow)
            content
        }
    }
}

private struct ExploreEmptyState: View {
    let title: String
    let detail: String

    var body: some View {
        PDSEmptyState(
            title: title,
            message: detail,
            systemImage: "magnifyingglass"
        )
    }
}

private struct ExploreTopicChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: PDS.Space.sm) {
                Text(title)
                    .font(PDS.TypeScale.bodyStrong)
                    .foregroundStyle(isSelected ? AppPalette.navy : AppPalette.ink)

                Rectangle()
                    .fill(isSelected ? AppPalette.navy : AppPalette.line)
                    .frame(width: 22, height: 2)
            }
            .padding(.vertical, PDS.Space.xs)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

private struct ExploreCreatorRow: View {
    @ObservedObject var session: AppSession
    let creator: DashboardCreatorProfile
    @State private var showingCreatorProfile = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button {
                    showingCreatorProfile = true
                } label: {
                    Text(creator.displayName)
                        .font(AppTypography.bodyStrong)
                        .foregroundStyle(AppPalette.ink)
                }
                .buttonStyle(.plain)

                if creator.isVerified {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(AppPalette.navy)
                }
            }

            Text("\(creator.roleTitle) • \(creator.organization)")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(creator.summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                ExploreFollowButton(
                    isFollowing: session.isFollowingCreator(creator.id),
                    count: session.followerCount(for: creator.id)
                ) {
                    Task { await session.toggleCreatorFollow(creatorID: creator.id) }
                }

                Spacer()

                Text("\(session.followerCount(for: creator.id)) followers")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                BlockIconButton {
                    Task { await session.blockCreator(creatorID: creator.id) }
                }
            }
        }
        .padding(.vertical, 14)
        .navigationDestination(isPresented: $showingCreatorProfile) {
            PublicCreatorProfileView(session: session, creator: creator)
        }
    }
}

private struct ExploreFollowButton: View {
    let isFollowing: Bool
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(isFollowing ? "Following" : "Follow")
                    .font(.caption.weight(.semibold))
                Text("\(count)")
                    .font(.caption)
            }
            .foregroundStyle(isFollowing ? AppPalette.navy : AppPalette.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(isFollowing ? AppPalette.navy.opacity(0.12) : AppPalette.surfaceRaised)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

private struct ExploreSaveButton: View {
    let isSaved: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(isSaved ? AppPalette.navy : .secondary)
                .frame(width: 30, height: 30)
                .background(AppPalette.surfaceRaised)
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
    }
}

private struct ExploreDivider: View {
    var body: some View {
        PDSDivider()
    }
}
