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
    @State private var showsBackToTop = false
    @State private var containerTopY: CGFloat = 0

    private static let topAnchorID = "pathivonExploreTop"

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

        // Collapsing layout (founder spec 2026-07-06): the title, subtitle,
        // mode toggle, and search scroll away under the top bar; the Topics
        // row pins beneath the bar and the section label below it tracks the
        // selected topic. The pinned header needs the chrome height as a
        // safe-area inset (not content padding) so it sticks below the bar.
        ScrollViewReader { scrollProxy in
        ScrollView(showsIndicators: false) {
            GeometryReader { proxy in
                Color.clear
                    .preference(
                        key: ExploreScrollMarkerPreferenceKey.self,
                        value: proxy.frame(in: .global).minY
                    )
            }
            .frame(height: 0)
            .id(ExploreView.topAnchorID)

            LazyVStack(alignment: .leading, spacing: PDS.Space.xxl, pinnedViews: [.sectionHeaders]) {
                ExploreHeader(anchorLabel: anchorLabel)
                    .padding(.horizontal, 20)

                ExploreModePicker(selectedMode: $selectedMode)
                    .padding(.horizontal, 20)

                PDSSearchBar(
                    text: $searchText,
                    placeholder: selectedMode == .news
                        ? "Search news, topics, industries, or schools"
                        : "Search voices, posts, educators, or organizations"
                )
                .padding(.horizontal, 20)

                Section {
                    Group {
                        if selectedMode == .news {
                            ExploreSection(title: "Market updates", eyebrow: sectionEyebrow) {
                                feedList(items: visibleFeedItems)
                            }
                        } else {
                            ExploreSection(title: "Trusted voices", eyebrow: sectionEyebrow) {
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
                } header: {
                    topicsBar(topicLabels: topicLabels)
                }
            }
            .padding(.bottom, 108)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            // Opaque band, not Color.clear: scrolled content must never show
            // between the top bar and the pinned topics row — the row reads
            // as attached to the bar (founder fix 2026-07-06).
            AppPalette.pageBackground
                .frame(height: topContentInset)
        }
        .background {
            GeometryReader { proxy in
                Color.clear
                    .preference(
                        key: ExploreContainerTopPreferenceKey.self,
                        value: proxy.frame(in: .global).minY
                    )
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if showsBackToTop {
                PDSBackToTopButton {
                    withAnimation(.easeInOut(duration: 0.4)) {
                        scrollProxy.scrollTo(ExploreView.topAnchorID, anchor: .top)
                    }
                }
                .padding(.trailing, 14)
                .padding(.bottom, 124)
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .onPreferenceChange(ExploreContainerTopPreferenceKey.self) { value in
            containerTopY = value
        }
        .onPreferenceChange(ExploreScrollMarkerPreferenceKey.self) { markerTopY in
            // Content rest position sits topContentInset below the container
            // top (the opaque safe-area band), so subtract it out.
            let scrolledPastTop = (containerTopY + topContentInset) - markerTopY
            if scrolledPastTop > 360, !showsBackToTop {
                withAnimation(.spring(duration: 0.35)) { showsBackToTop = true }
            } else if scrolledPastTop < 280, showsBackToTop {
                withAnimation(.spring(duration: 0.35)) { showsBackToTop = false }
            }
        }
        }
        // No chrome auto-hide on Explore: the pinned topics bar hangs off the
        // top bar, so the bar hiding would leave it floating mid-air.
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

    /// Section label under the topics row follows the selected category
    /// (was hard-stuck on "For you").
    private var sectionEyebrow: String {
        selectedTopic == "For You" ? "For you" : selectedTopic
    }

    /// Pinned topics bar: opaque canvas so posts scroll cleanly underneath,
    /// hairline base to read as a bar once stuck.
    private func topicsBar(topicLabels: [String]) -> some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            PDSSectionHeader(title: "Topics", eyebrow: "Browse")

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
        .padding(.horizontal, 20)
        .padding(.vertical, PDS.Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppPalette.pageBackground)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(AppPalette.line)
                .frame(height: PDS.Border.hairline)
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

private struct ExploreScrollMarkerPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct ExploreContainerTopPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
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

                // Selected: the navy underline stretches across the full
                // title width; unselected keeps the short quiet tick.
                Rectangle()
                    .fill(AppPalette.line)
                    .frame(width: 22, height: 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(AppPalette.navy)
                            .frame(height: 2)
                            .frame(maxWidth: isSelected ? .infinity : 0, alignment: .leading)
                    }
            }
            .padding(.vertical, PDS.Space.xs)
            .contentShape(Rectangle())
            .animation(.easeInOut(duration: 0.2), value: isSelected)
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
