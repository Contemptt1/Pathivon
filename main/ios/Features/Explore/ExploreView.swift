import SwiftUI

// Explore surface, extracted verbatim from App/MainTabView.swift
// (2026-07-02, blueprint §3.7). The unreferenced ExploreFeedRow was
// removed in the founder-approved dead-code cleanup (2026-07-05).

enum ExploreMode: String, CaseIterable {
    case news = "News"
    case voices = "Voices"
    case paths = "Paths"
}

struct ExploreView: View {
    @ObservedObject var session: AppSession
    let topContentInset: CGFloat
    let onTopAvatarVisibilityChange: (Bool) -> Void
    @State private var searchText = ""
    @State private var selectedTopic = "For You"
    @State private var selectedMode: ExploreMode = ExploreView.initialMode
    @State private var showsBackToTop = false
    @State private var showsTopicManager = false
    @State private var pullDistance: CGFloat = 0
    @State private var hasArmedPullRefresh = false
    @State private var selectedPathField: OccupationInsight?

    private static let topAnchorID = "pathivonExploreTop"

    /// DEBUG-only screenshot hook (same convention as -PathivonDebugInitialTab):
    /// `-PathivonDebugExploreMode paths|news|voices` preselects the mode pill.
    private static var initialMode: ExploreMode {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "-PathivonDebugExploreMode"), idx + 1 < args.count,
           let mode = ExploreMode(rawValue: args[idx + 1].capitalized) {
            return mode
        }
        #endif
        return .news
    }

    var body: some View {
        let topicLabels = session.exploreTopicLabels()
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
            // Explicit VStack — same marker-layout guarantee as Home.
            VStack(spacing: 0) {
            Color.clear
                .frame(height: 0)
                .id(ExploreView.topAnchorID)

            LazyVStack(alignment: .leading, spacing: PDS.Space.xxl, pinnedViews: [.sectionHeaders]) {
                ExploreHeader(anchorLabel: anchorLabel)
                    .padding(.horizontal, 20)

                ExploreModePicker(selectedMode: $selectedMode)
                    .padding(.horizontal, 20)

                PDSSearchBar(
                    text: $searchText,
                    placeholder: searchPlaceholder
                )
                .padding(.horizontal, 20)

                Section {
                    Group {
                        switch selectedMode {
                        case .news:
                            ExploreSection(title: "Market updates", eyebrow: sectionEyebrow) {
                                feedList(items: visibleFeedItems)
                            }
                        case .voices:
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
                        case .paths:
                            ExplorePathsSection(
                                insights: session.explorePathInsights,
                                anchorSubject: pathsAnchorSubject,
                                searchText: searchText,
                                selectedField: $selectedPathField
                            )
                        }
                    }
                    .padding(.horizontal, 20)
                } header: {
                    if selectedMode == .paths {
                        pathsBar
                    } else {
                        topicsBar(topicLabels: topicLabels)
                    }
                }
            }
            .padding(.bottom, 108)
            }
            .background {
                FeedScrollOffsetObserver { offset in
                    handleScrollChange(offset: offset)
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            // Opaque band, not Color.clear: scrolled content must never show
            // between the top bar and the pinned topics row — the row reads
            // as attached to the bar (founder fix 2026-07-06).
            AppPalette.pageBackground
                .frame(height: topContentInset)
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
        .overlay(alignment: .top) {
            // Same pull-to-refresh as Home — identical adaptive tint.
            FeedPullRefreshIndicator(
                progress: min(max(pullDistance / 88, 0), 1.15),
                isRefreshing: session.isRefreshingDashboardFeed
            )
            .padding(.top, topContentInset + 10)
            .offset(y: min(pullDistance * 0.38, 30))
            .allowsHitTesting(false)
        }
        }
        // No chrome auto-hide on Explore: the pinned topics bar hangs off the
        // top bar, so the bar hiding would leave it floating mid-air.
        .toolbar(.hidden, for: .navigationBar)
        // Attached here, not inside the lazy stack: navigationDestination
        // must live outside lazy containers.
        .navigationDestination(item: $selectedPathField) { insight in
            ExplorePathDetailView(insight: insight)
        }
        .screenBackground()
        .sheet(isPresented: $showsTopicManager) {
            ExploreTopicManagerView(session: session)
        }
        .onChange(of: showsTopicManager) { _, isShowing in
            // If the selected topic was removed in the manager, fall back to
            // the locked default.
            if !isShowing, !session.exploreTopicLabels().contains(selectedTopic) {
                selectedTopic = AppSession.lockedExploreTopic
            }
        }
        .onAppear {
            onTopAvatarVisibilityChange(true)
        }
        .task {
            await session.ensureDashboardFeedLoaded()
        }
    }

    private func handleScrollChange(offset: CGFloat) {
        // Mirrors Home's pull-to-refresh exactly: 0 at rest, negative while
        // pulled, positive when scrolled into the page.
        let distance = max(0, -offset)
        pullDistance = distance

        if distance > 64, !hasArmedPullRefresh, !session.isRefreshingDashboardFeed {
            hasArmedPullRefresh = true
            FeedRefreshHaptic.trigger()
            Task { await session.refreshDashboardFeed() }
        } else if distance < 6, hasArmedPullRefresh, !session.isRefreshingDashboardFeed {
            hasArmedPullRefresh = false
        }

        if offset > 360, !showsBackToTop {
            withAnimation(.spring(duration: 0.35)) { showsBackToTop = true }
        } else if offset < 280, showsBackToTop {
            withAnimation(.spring(duration: 0.35)) { showsBackToTop = false }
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
                    FeedContentCard(session: session, item: item)
                        .onAppear {
                            if index >= max(0, items.count - 3) {
                                Task { await session.loadMoreDashboardFeedIfNeeded(after: item.post.id) }
                            }
                        }
                }

                if session.isLoadingMoreDashboardFeed {
                    PathivonSpinner(size: .regular)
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

    private var searchPlaceholder: String {
        switch selectedMode {
        case .news: return "Search news, topics, industries, or schools"
        case .voices: return "Search voices, posts, educators, or organizations"
        case .paths: return "Search fields of study or occupations"
        }
    }

    /// Subject used to match the student's anchor field in Paths mode: the
    /// declared major. No fuzzy fallback — an unmatchable anchor just means no
    /// anchor card.
    private var pathsAnchorSubject: String? {
        let major = session.profile.currentMajorValue
        return major.isEmpty ? nil : major
    }

    /// Pinned bar for Paths mode. Topic chips deliberately don't appear:
    /// they filter the personalized feed, and pretending they filter the
    /// insight catalog would be a fake control.
    private var pathsBar: some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            PDSSectionHeader(title: "Paths", eyebrow: "Sourced data")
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

    /// Pinned topics bar: opaque canvas so posts scroll cleanly underneath,
    /// hairline base to read as a bar once stuck. The fixed + on the right
    /// opens the topic manager.
    private func topicsBar(topicLabels: [String]) -> some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            PDSSectionHeader(title: "Topics", eyebrow: "Browse")

            HStack(spacing: PDS.Space.md) {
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

                Button {
                    showsTopicManager = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(AppPalette.navy)
                        .frame(width: 32, height: 32)
                        .background(AppPalette.surfaceRaised)
                        .overlay(
                            RoundedRectangle(cornerRadius: PDS.Radius.sm, style: .continuous)
                                .stroke(AppPalette.line, lineWidth: PDS.Border.hairline)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: PDS.Radius.sm, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add topic")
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
        if !session.profile.currentMajorValue.isEmpty {
            return session.profile.currentMajorValue
        }

        let goal = session.profile.primaryGoal.trimmingCharacters(in: .whitespacesAndNewlines)
        return goal.isEmpty ? "the paths you care about" : goal.lowercased()
    }
}

/// Topic manager sheet (founder spec 2026-07-06): search the catalog and add
/// topics to the front of the row; remove any current topic except the
/// locked "For You".
private struct ExploreTopicManagerView: View {
    @ObservedObject var session: AppSession
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    var body: some View {
        let currentTopics = session.exploreTopicLabels()
        let catalog = session.exploreTopicCatalog(matching: searchText)

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: PDS.Space.xl) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Manage topics")
                        .font(PDS.TypeScale.sectionTitle)
                        .foregroundStyle(AppPalette.ink)

                    Spacer()

                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 32, height: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close")
                }

                PDSSearchBar(text: $searchText, placeholder: "Search topics to add")

                VStack(alignment: .leading, spacing: PDS.Space.md) {
                    PDSSectionHeader(title: "Your topics", eyebrow: "Current")
                    VStack(spacing: 0) {
                        ForEach(Array(currentTopics.enumerated()), id: \.element) { index, topic in
                            HStack {
                                Text(topic)
                                    .font(PDS.TypeScale.body)
                                    .foregroundStyle(AppPalette.ink)

                                Spacer()

                                if topic == AppSession.lockedExploreTopic {
                                    Text("Default")
                                        .font(PDS.TypeScale.label)
                                        .foregroundStyle(.secondary)
                                } else {
                                    Button {
                                        withAnimation(.easeInOut(duration: 0.18)) {
                                            session.removeExploreTopic(topic)
                                        }
                                    } label: {
                                        Image(systemName: "minus.circle")
                                            .font(.system(size: 17, weight: .regular))
                                            .foregroundStyle(PDS.Semantic.negative)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Remove \(topic)")
                                }
                            }
                            .padding(.vertical, PDS.Space.md)

                            if index < currentTopics.count - 1 {
                                PDSDivider()
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: PDS.Space.md) {
                    PDSSectionHeader(title: "Add topics", eyebrow: "Browse")
                    if catalog.isEmpty {
                        Text(searchText.isEmpty
                             ? "Every available topic is already on your row."
                             : "No topics match that search.")
                            .font(PDS.TypeScale.callout)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, PDS.Space.md)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(catalog.enumerated()), id: \.element) { index, topic in
                                HStack {
                                    Text(topic)
                                        .font(PDS.TypeScale.body)
                                        .foregroundStyle(AppPalette.ink)

                                    Spacer()

                                    Button {
                                        withAnimation(.easeInOut(duration: 0.18)) {
                                            session.addExploreTopic(topic)
                                        }
                                    } label: {
                                        Image(systemName: "plus.circle")
                                            .font(.system(size: 17, weight: .regular))
                                            .foregroundStyle(AppPalette.navy)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Add \(topic)")
                                }
                                .padding(.vertical, PDS.Space.md)

                                if index < catalog.count - 1 {
                                    PDSDivider()
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, PDS.Space.xxl)
            .padding(.bottom, PDS.Space.huge)
        }
        .screenBackground()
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
                    // Dynamic Type: the chip row already scrolls horizontally,
                    // but the trailing "+" button squeezed the last chip until
                    // its label truncated ("Busines"). Refusing to compress
                    // keeps topic names whole and lets the row scroll instead.
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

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
