import SwiftUI
import UIKit

enum HomeFeedMode: String, CaseIterable {
    case forYou = "For You"
    case following = "Following"
}

struct HomeView: View {
    @ObservedObject var session: AppSession
    @Binding var selectedFeedMode: HomeFeedMode
    let topContentInset: CGFloat
    let onOpenProfile: () -> Void
    let onTopAvatarVisibilityChange: (Bool) -> Void
    @State private var lastScrollDirection: RootChromeScrollDirection?
    @State private var pullDistance: CGFloat = 0

    var body: some View {
        let feedItems = displayedFeedItems

        ZStack(alignment: .top) {
            ScrollView(showsIndicators: false) {
                GeometryReader { proxy in
                    Color.clear
                        .preference(
                            key: HomePullDistancePreferenceKey.self,
                            value: max(proxy.frame(in: .named("homeFeedScroll")).minY, 0)
                        )
                }
                .frame(height: 0)

                LazyVStack(alignment: .leading, spacing: 0) {
                    if feedItems.isEmpty && session.isLoadingDashboardFeed {
                        ProgressView()
                            .tint(.white.opacity(0.92))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 36)
                    } else if feedItems.isEmpty {
                        HomeFeedEmptyState(
                            title: selectedFeedMode == .following ? "No followed posts yet" : "No feed content yet",
                            detail: selectedFeedMode == .following
                                ? "Follow creators to build a tighter stream here."
                                : "Pull to refresh or keep exploring. New posts, articles, and market updates will appear here."
                        )
                    } else {
                        ForEach(Array(feedItems.enumerated()), id: \.element.id) { index, item in
                            FeedContentCard(session: session, item: item)
                                .onAppear {
                                    if index >= max(0, feedItems.count - 3) {
                                        Task { await session.loadMoreDashboardFeedIfNeeded(after: item.post.id) }
                                    }
                                }
                        }

                        if session.isLoadingMoreDashboardFeed {
                            ProgressView()
                                .tint(.white.opacity(0.92))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, topContentInset + 8)
                .padding(.bottom, 108)
            }
            .coordinateSpace(name: "homeFeedScroll")

            HomePullRefreshIndicator(
                progress: pullProgress,
                isRefreshing: session.isRefreshingDashboardFeed
            )
            .padding(.top, max(10, topContentInset - 26))
            .offset(y: min(pullDistance * 0.38, 26))
            .allowsHitTesting(false)
        }
        .rootChromeVisibilityDrag(
            lastDirection: $lastScrollDirection,
            onVisibilityChange: onTopAvatarVisibilityChange
        )
        .toolbar(.hidden, for: .navigationBar)
        .background(AppPalette.homeHeroNavy)
        .onAppear {
            onTopAvatarVisibilityChange(true)
        }
        .task {
            await session.ensureDashboardFeedLoaded()
        }
        .onPreferenceChange(HomePullDistancePreferenceKey.self) { value in
            pullDistance = value
        }
        .refreshable {
            triggerRefreshHaptic()
            await session.refreshDashboardFeed()
        }
    }

    private var displayedFeedItems: [DashboardContentMatch] {
        let items = session.personalizedHomeFeed()
        switch selectedFeedMode {
        case .forYou:
            return items
        case .following:
            return items.filter { item in
                guard let creator = item.creator else { return false }
                return session.isFollowingCreator(creator.id)
            }
        }
    }

    private var pullProgress: CGFloat {
        min(max(pullDistance / 88, 0), 1.15)
    }

    private func triggerRefreshHaptic() {
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.prepare()
        generator.impactOccurred(intensity: 0.95)
    }

    private var simulatorSubtitle: String {
        if let scenario = session.currentScenario {
            return "Current best move: \(scenario.primaryRecommendation.label)"
        }

        return "Run a fresh path recommendation, compare options, and see what Pathivon is leaning toward."
    }
}

private struct HomePullRefreshIndicator: View {
    let progress: CGFloat
    let isRefreshing: Bool

    private var displayedProgress: CGFloat {
        isRefreshing ? 1 : min(progress, 1)
    }

    var body: some View {
        let shouldShow = isRefreshing || progress > 0.02

        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.18), lineWidth: 3)

            Circle()
                .trim(from: 0, to: max(0.06, displayedProgress * 0.92))
                .stroke(
                    Color.white,
                    style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                )
                .rotationEffect(.degrees(rotationAngle))
        }
        .frame(width: 26, height: 26)
        .scaleEffect(0.76 + min(progress, 1) * 0.3)
        .opacity(shouldShow ? min(1, max(progress * 1.4, isRefreshing ? 1 : 0.18)) : 0)
        .animation(.easeOut(duration: 0.16), value: progress)
        .animation(.easeOut(duration: 0.16), value: isRefreshing)
    }

    private var rotationAngle: Double {
        if isRefreshing {
            return 360
        }
        return Double(progress) * 300
    }
}

private struct HomePullDistancePreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct HomeFeedEmptyState: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(AppTypography.bodyStrong)
                .foregroundStyle(.white)

            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 18)
    }
}

private enum SimulatorSaveState { case idle, saving, saved, failed }

struct SimulatorOverviewView: View {
    @ObservedObject var session: AppSession
    var topContentInset: CGFloat = 56
    let onOpenProfile: () -> Void
    let showsDashboardBackButton: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var showsPlusOffer = true
    @State private var scenarioSaveState: SimulatorSaveState = .idle

    var body: some View {
        ZStack(alignment: .topLeading) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    if case .saved(let savedID) = session.scenarioDisplayMode,
                       let savedScenario = session.savedScenarios.first(where: { $0.id == savedID }) {
                        HomeSection(title: "Saved scenario mode", eyebrow: "Status") {
                            SavedScenarioStatusPanel(
                                scenario: savedScenario,
                                onReturnToLive: {
                                    session.returnToLiveScenario()
                                }
                            )
                        }
                    }

                    if let scenario = session.currentScenario {
                        HomeHeroDashboard(
                            scenario: scenario,
                            topInset: showsDashboardBackButton ? 56 : topContentInset
                        )
                        .padding(.horizontal, -20)

                        SimulatorSaveActionRow(
                            saveState: scenarioSaveState,
                            onSave: saveScenario
                        )

                        HomeSection(title: "Score drivers", eyebrow: "Signals") {
                            ScoreSignalPanel(scores: scenario.primaryRecommendation.scores)
                        }

                        HomeSection(title: "Why it wins", eyebrow: "Readout") {
                            DecisionReasonPanel(
                                rationale: Array(scenario.rationale.prefix(2))
                                    + scenario.primaryRecommendation.rationale.filter { $0.hasPrefix("Sourced") },
                                watchout: scenario.tradeoffs.first
                            )
                            if !scenario.primaryRecommendation.sources.isEmpty {
                                SourceCitationFooter(sources: scenario.primaryRecommendation.sources)
                            }
                        }

                        HomeSection(title: "Evidence strength", eyebrow: "Confidence") {
                            ConfidenceEvidencePanel(
                                confidenceLabel: scenario.confidenceLabel,
                                confidenceSummary: scenario.confidenceSummary,
                                confidenceValue: scenario.confidenceValue,
                                reasons: scenario.confidenceReasons
                            )
                        }

                        if let backup = scenario.backupRecommendation, backup.label != scenario.primaryRecommendation.label {
                            HomeSection(title: "Backup path", eyebrow: "Fallback") {
                                BackupPathPanel(backup: backup)
                            }
                        }

                        HomeSection(title: "Next moves", eyebrow: "Actions") {
                            NextMoveRail(nextSteps: Array(scenario.primaryRecommendation.nextSteps.prefix(3)))
                        }

                        if showsPlusOffer {
                            PathivonPlusOffer {
                                withAnimation(.easeInOut(duration: 0.22)) {
                                    showsPlusOffer = false
                                }
                            }
                            .transition(.opacity)
                        }
                    } else {
                        EmptyHomePanel(onOpenProfile: onOpenProfile)
                    }

                    HomeSection(title: "Saved scenarios", eyebrow: "Library") {
                        SavedScenarioRail(
                            scenarios: Array(session.savedScenarios.prefix(8)),
                            activeScenarioID: activeSavedScenarioID,
                            onOpenScenario: { savedScenario in
                                session.openSavedScenario(savedScenario)
                            }
                        )
                    }

                    HomeSection(title: "Recommendation history", eyebrow: "Versions") {
                        RecommendationHistoryRail(
                            runs: Array(session.recommendationRuns.prefix(3)),
                            selectedRunID: session.selectedRecommendationRunID,
                            onSelectRun: { run in
                                session.selectRecommendationRunForComparison(run)
                            }
                        )
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 0)
                .padding(.bottom, 108)
            }

            if showsDashboardBackButton {
                AppBackButton(color: .white) {
                    dismiss()
                }
                .padding(.leading, 12)
                .padding(.top, 10)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden()
        .enablesInteractivePopGesture()
        .screenBackground()
    }

    private var activeSavedScenarioID: UUID? {
        guard case .saved(let id) = session.scenarioDisplayMode else {
            return nil
        }
        return id
    }

    private func saveScenario() {
        guard scenarioSaveState != .saving else { return }
        scenarioSaveState = .saving
        Task {
            await session.saveCurrentScenario()
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.18)) {
                    let succeeded = session.syncStatusMessage?.contains("Scenario saved") == true
                    scenarioSaveState = succeeded ? .saved : .failed
                }
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(3))
                    withAnimation(.easeInOut(duration: 0.18)) {
                        scenarioSaveState = .idle
                    }
                }
            }
        }
    }
}

private struct SimulatorSaveActionRow: View {
    let saveState: SimulatorSaveState
    let onSave: () -> Void

    var body: some View {
        rowContent
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 10)
            .padding(.horizontal, 2)
    }

    @ViewBuilder private var rowContent: some View {
        switch saveState {
        case .idle:
            Button(action: onSave) {
                Label("Save this scenario", systemImage: "bookmark")
                    .font(AppTypography.label)
                    .foregroundStyle(AppPalette.navy)
            }
            .buttonStyle(.plain)
        case .saving:
            HStack(spacing: 8) {
                ProgressView()
                    .tint(AppPalette.navy)
                    .scaleEffect(0.8)
                Text("Saving...")
                    .font(AppTypography.label)
                    .foregroundStyle(.secondary)
            }
        case .saved:
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(AppPalette.success)
                Text("Scenario saved")
                    .font(AppTypography.label)
                    .foregroundStyle(.secondary)
            }
        case .failed:
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.circle")
                    .foregroundStyle(.secondary)
                Text("Could not save — sign in to use this feature.")
                    .font(AppTypography.label)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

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

private struct FollowPillButton: View {
    let isFollowing: Bool
    let count: Int
    var interactionLocked: Bool = false
    let action: () -> Void

    var body: some View {
        PreciseTapButton(interactionLocked: interactionLocked, action: action) {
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
    }
}

private struct SaveIconButton: View {
    let isSaved: Bool
    var interactionLocked: Bool = false
    let action: () -> Void

    var body: some View {
        PreciseTapButton(interactionLocked: interactionLocked, action: action) {
            Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(isSaved ? AppPalette.navy : .secondary)
                .frame(width: 30, height: 30)
                .background(AppPalette.surfaceRaised)
                .clipShape(Circle())
        }
    }
}

struct CommentsPillButton: View {
    let count: Int
    var interactionLocked: Bool = false
    let action: () -> Void

    var body: some View {
        PreciseTapButton(interactionLocked: interactionLocked, action: action) {
            HStack(spacing: 6) {
                Image(systemName: "bubble.right")
                    .font(.system(size: 12, weight: .semibold))
                Text("\(count)")
                    .font(.caption)
            }
            .foregroundStyle(AppPalette.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(AppPalette.surfaceRaised)
            .clipShape(Capsule())
        }
    }
}

struct ReactionPillButton: View {
    let systemImage: String
    let count: Int
    let isSelected: Bool
    var interactionLocked: Bool = false
    let action: () -> Void

    var body: some View {
        PreciseTapButton(interactionLocked: interactionLocked, action: action) {
            HStack(spacing: 6) {
                Image(systemName: isSelected ? "\(systemImage).fill" : systemImage)
                    .font(.system(size: 12, weight: .semibold))
                Text("\(count)")
                    .font(.caption)
            }
            .foregroundStyle(isSelected ? AppPalette.navy : AppPalette.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(isSelected ? AppPalette.navy.opacity(0.12) : AppPalette.surfaceRaised)
            .clipShape(Capsule())
        }
    }
}

struct BlockIconButton: View {
    var interactionLocked: Bool = false
    let action: () -> Void

    var body: some View {
        PreciseTapButton(interactionLocked: interactionLocked, action: action) {
            Image(systemName: "hand.raised.slash")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 30)
                .background(AppPalette.surfaceRaised)
                .clipShape(Circle())
        }
    }
}

private struct PreciseTapButton<Label: View>: View {
    let interactionLocked: Bool
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    var body: some View {
        label()
            .contentShape(Rectangle())
            .accessibilityAddTraits(.isButton)
            .onTapGesture {
                guard !interactionLocked else { return }
                action()
            }
    }
}

struct FeedContentCard: View {
    @ObservedObject var session: AppSession
    let item: DashboardContentMatch
    var interactionLocked: Bool = false
    @State private var showingPostDetail = false
    @State private var showingComments = false
    @State private var showingReportSheet = false
    @State private var showingCreatorProfile = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Text(item.post.contentFormat.title.uppercased())
                    .font(AppTypography.label)
                    .tracking(1.0)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Capsule())

                if let creator = item.creator, creator.isVerified {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                }

                Spacer()

                Text(item.post.timestampLabel)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.56))
            }

            if let creator = item.creator {
                PreciseTapButton(interactionLocked: interactionLocked) {
                    showingCreatorProfile = true
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(creator.displayName)
                            .font(AppTypography.bodyStrong)
                            .foregroundStyle(.white)
                        Text("\(creator.roleTitle) • \(creator.organization)")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.64))
                    }
                }
            } else {
                Text(item.post.sourceLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.64))
            }

            PreciseTapButton(interactionLocked: interactionLocked) {
                showingPostDetail = true
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    Text(item.post.headline)
                        .font(item.post.isArticle ? AppTypography.sectionTitle : AppTypography.bodyStrong)
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(item.post.summary)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.72))
                        .fixedSize(horizontal: false, vertical: true)

                    if item.post.hasMedia {
                        FeedMediaAttachmentStrip(attachments: item.post.mediaAttachments)
                    }

                    if !item.post.hashtags.isEmpty {
                        HashtagRowView(tags: item.post.hashtags)
                    }

                    Text(item.relevanceReason)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.58))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 10) {
                if let creator = item.creator {
                    FollowPillButton(
                        isFollowing: session.isFollowingCreator(creator.id),
                        count: session.followerCount(for: creator.id),
                        interactionLocked: interactionLocked
                    ) {
                        Task { await session.toggleCreatorFollow(creatorID: creator.id) }
                    }
                }

                Spacer()

                if item.post.kind != .marketUpdate {
                    ReactionPillButton(
                        systemImage: "hand.thumbsup",
                        count: session.likeCount(for: item.post.id),
                        isSelected: session.currentReaction(for: item.post.id) == .like,
                        interactionLocked: interactionLocked
                    ) {
                        Task { await session.toggleReaction(.like, for: item.post) }
                    }

                    ReactionPillButton(
                        systemImage: "hand.thumbsdown",
                        count: session.dislikeCount(for: item.post.id),
                        isSelected: session.currentReaction(for: item.post.id) == .dislike,
                        interactionLocked: interactionLocked
                    ) {
                        Task { await session.toggleReaction(.dislike, for: item.post) }
                    }

                    CommentsPillButton(
                        count: session.commentCount(for: item.post.id),
                        interactionLocked: interactionLocked
                    ) {
                        showingComments = true
                    }

                    ReportIconButton(interactionLocked: interactionLocked) {
                        showingReportSheet = true
                    }
                }

                BlockIconButton(interactionLocked: interactionLocked) {
                    if let creatorID = item.creator?.id, item.post.kind != .marketUpdate {
                        Task { await session.blockCreator(creatorID: creatorID) }
                    } else {
                        Task { await session.blockContent(item.post) }
                    }
                }

                SaveIconButton(
                    isSaved: session.isSavedContent(item.post),
                    interactionLocked: interactionLocked
                ) {
                    Task { await session.toggleSavedContent(item.post) }
                }
            }
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 18)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)
        }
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

struct HashtagRowView: View {
    let tags: [String]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(tags, id: \.self) { tag in
                    Text("#\(normalizedHashtag(tag))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppPalette.navy)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(AppPalette.navy.opacity(0.10))
                        .clipShape(Capsule())
                }
            }
        }
    }

    private func normalizedHashtag(_ value: String) -> String {
        value
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "#", with: "")
    }
}

struct FeedMediaAttachmentStrip: View {
    let attachments: [FeedMediaAttachment]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(attachments) { attachment in
                    FeedMediaAttachmentCard(attachment: attachment)
                }
            }
        }
    }
}

private struct FeedMediaAttachmentCard: View {
    let attachment: FeedMediaAttachment

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if attachment.mediaType == .image || attachment.mediaType == .gif,
               let url = URL(string: attachment.url) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .empty:
                        placeholder
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    case .failure:
                        placeholder
                    @unknown default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }

            Text(attachment.mediaType.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.black.opacity(0.55))
                .clipShape(Capsule())
                .padding(10)
        }
        .frame(width: 220, height: 150)
        .background(AppPalette.surfaceRaised)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var placeholder: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(AppPalette.navy.opacity(0.15))

            Image(systemName: attachment.mediaType == .video ? "play.rectangle.fill" : "photo")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(AppPalette.navy)
        }
    }
}

struct FeedPostDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    let item: DashboardContentMatch

    var body: some View {
        ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 10) {
                    Text(item.post.contentFormat.title.uppercased())
                        .font(AppTypography.label)
                        .tracking(1.0)
                        .foregroundStyle(AppPalette.navy)

                    Text(item.post.headline)
                        .font(AppTypography.screenTitle)
                        .foregroundStyle(AppPalette.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("\(item.post.sourceLabel) • \(item.post.timestampLabel)")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Text(item.post.summary)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if item.post.hasMedia {
                    FeedMediaAttachmentStrip(attachments: item.post.mediaAttachments)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Why this is here")
                        .font(AppTypography.label)
                        .foregroundStyle(.secondary)

                    Text(item.relevanceReason)
                        .font(.subheadline)
                        .foregroundStyle(AppPalette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !item.post.tags.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Hashtags")
                            .font(AppTypography.label)
                            .foregroundStyle(.secondary)

                        HashtagRowView(tags: item.post.hashtags)
                    }
                }

                if item.post.body != item.post.summary {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Full text")
                            .font(AppTypography.label)
                            .foregroundStyle(.secondary)

                        Text(item.post.body)
                            .font(.body)
                            .foregroundStyle(AppPalette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if let sourceURL = item.post.sourceURL,
                   let url = URL(string: sourceURL) {
                    Link(destination: url) {
                        Text("Open source")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AppPalette.navy)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 32)
        }
        .navigationBarBackButtonHidden()
        .enablesInteractivePopGesture()
        .directoryBackButton(color: AppPalette.ink) { dismiss() }
        .screenBackground()
        .task {
            await session.logContentOpen(item.post)
        }
    }
}

struct FlexibleTagList: View {
    let tags: [String]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(tags, id: \.self) { tag in
                    Text(DashboardContentStudio.topicDisplayLabel(for: tag))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppPalette.navy)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(AppPalette.navy.opacity(0.12))
                        .clipShape(Capsule())
                }
            }
        }
    }
}

struct PostCommentsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    let post: DashboardContentPost
    @State private var draft = ""
    @State private var reportingComment: PostComment?
    @State private var showingPostReportSheet = false
    @State private var selectedStudentProfileID: StudentProfileDestination?

    private var comments: [PostComment] {
        session.comments(for: post.id)
    }

    private var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(post.title)
                            .font(AppTypography.bodyStrong)
                            .foregroundStyle(AppPalette.ink)
                            .fixedSize(horizontal: false, vertical: true)

                        Text("\(session.commentCount(for: post.id)) comments")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Add a comment")
                            .font(AppTypography.label)
                            .foregroundStyle(.secondary)

                        TextEditor(text: $draft)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 100)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(AppPalette.surfaceRaised)
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(AppPalette.line, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .foregroundStyle(AppPalette.ink)
                    }

                    if comments.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("No comments yet")
                                .font(AppTypography.bodyStrong)
                                .foregroundStyle(AppPalette.ink)

                            Text("Students and creators can comment on trusted-voice posts here.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 14)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(comments.enumerated()), id: \.element.id) { index, comment in
                                CommentRow(onReport: {
                                    reportingComment = comment
                                }, onOpenStudentProfile: {
                                    guard !comment.authorIsCreator,
                                          let authorID = UUID(uuidString: comment.authorUserID) else {
                                        return
                                    }
                                    selectedStudentProfileID = StudentProfileDestination(id: authorID)
                                }, comment: comment)

                                if index < comments.count - 1 {
                                    DashboardDivider()
                                }
                            }
                        }
                    }

                    if let syncStatusMessage = session.syncStatusMessage {
                        Text(syncStatusMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 32)
            }
            .navigationBarBackButtonHidden()
            .enablesInteractivePopGesture()
            .directoryBackButton(color: AppPalette.ink) { dismiss() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
                        Button {
                            showingPostReportSheet = true
                        } label: {
                            Image(systemName: "flag")
                        }

                        Button("Send") {
                            Task {
                                let didSend = await session.submitComment(draft, for: post)
                                if didSend {
                                    draft = ""
                                }
                            }
                        }
                        .disabled(!canSend)
                    }
                }
            }
            .screenBackground()
            .task {
                await session.fetchComments(for: post)
            }
            .navigationDestination(isPresented: $showingPostReportSheet) {
                ReportContentSheet(session: session, post: post, comment: nil)
            }
            .navigationDestination(item: $reportingComment) { comment in
                ReportContentSheet(session: session, post: nil, comment: comment)
            }
            .navigationDestination(item: $selectedStudentProfileID) { destination in
                PublicStudentProfileView(session: session, authUserID: destination.id)
            }
        }
    }
}

private struct CommentRow: View {
    let onReport: () -> Void
    let onOpenStudentProfile: () -> Void
    let comment: PostComment

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button(action: onOpenStudentProfile) {
                    Text(comment.authorDisplayName)
                        .font(AppTypography.bodyStrong)
                        .foregroundStyle(AppPalette.ink)
                }
                .buttonStyle(.plain)
                .disabled(comment.authorIsCreator)

                if let handle = comment.authorHandle, !handle.isEmpty {
                    Text("@\(handle)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(relativeCommentDate)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button(action: onReport) {
                    Image(systemName: "flag")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Text(comment.body)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 14)
    }

    private var relativeCommentDate: String {
        guard let createdAt = comment.createdAt else {
            return "Now"
        }

        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        let value = formatter.localizedString(for: createdAt, relativeTo: .now)
        return value.prefix(1).uppercased() + value.dropFirst()
    }
}

struct ReportContentSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    let post: DashboardContentPost?
    let comment: PostComment?
    @State private var selectedReason: ContentReportReason = .spam
    @State private var notes = ""

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(reportTitle)
                            .font(AppTypography.bodyStrong)
                            .foregroundStyle(AppPalette.ink)

                        Text(reportSubtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Reason")
                            .font(AppTypography.label)
                            .foregroundStyle(.secondary)

                        VStack(spacing: 10) {
                            ForEach(ContentReportReason.allCases, id: \.self) { reason in
                                Button {
                                    selectedReason = reason
                                } label: {
                                    HStack {
                                        Text(reason.title)
                                            .foregroundStyle(selectedReason == reason ? .white : AppPalette.ink)
                                        Spacer()
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 12)
                                    .background(selectedReason == reason ? AppPalette.navy : AppPalette.surfaceRaised)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Notes")
                            .font(AppTypography.label)
                            .foregroundStyle(.secondary)

                        TextEditor(text: $notes)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 100)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(AppPalette.surfaceRaised)
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(AppPalette.line, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .foregroundStyle(AppPalette.ink)
                    }

                    if let syncStatusMessage = session.syncStatusMessage {
                        Text(syncStatusMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 32)
            }
            .navigationBarBackButtonHidden()
            .enablesInteractivePopGesture()
            .directoryBackButton(color: AppPalette.ink) { dismiss() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Send") {
                        Task {
                            let didSend = await session.submitReport(
                                reason: selectedReason,
                                notes: notes,
                                for: post,
                                comment: comment
                            )
                            if didSend {
                                dismiss()
                            }
                        }
                    }
                }
            }
            .screenBackground()
        }
    }

    private var reportTitle: String {
        if comment != nil {
            return "Report comment"
        }
        return "Report post"
    }

    private var reportSubtitle: String {
        if let comment {
            return "Report content from \(comment.authorDisplayName) if it violates Pathivon standards."
        }
        return "Report this trusted-voice post if it should be reviewed by Pathivon."
    }
}

struct PublicCreatorProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    let creator: DashboardCreatorProfile
    @State private var selectedStream: CreatorPublicStream = .posts
    @State private var activeFollowList: FollowListPresentation?

    private var creatorPosts: [DashboardContentMatch] {
        session.personalizedTrustedVoices()
            .filter { $0.post.creatorID == creator.id }
    }

    private var creatorReposts: [DashboardContentMatch] {
        session.personalizedTrustedVoices()
            .filter { session.hasReposted($0.post.id) && $0.post.creatorID == creator.id }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                creatorHeader
                    .padding(.horizontal, -20)

                publicCreatorSection(title: "Profile stream", eyebrow: "Content") {
                    CreatorPublicStreamPicker(selectedStream: $selectedStream)

                    switch selectedStream {
                    case .posts:
                        if creatorPosts.isEmpty {
                            PublicCreatorEmptyState(
                                title: "No posts yet",
                                detail: "Trusted-voice posts from this creator will appear here."
                            )
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(creatorPosts.enumerated()), id: \.element.id) { index, item in
                                    PublicCreatorPostRow(session: session, item: item)

                                    if index < creatorPosts.count - 1 {
                                        PublicCreatorDivider()
                                    }
                                }
                            }
                        }
                    case .replies:
                        PublicCreatorEmptyState(
                            title: "No replies yet",
                            detail: "Reply activity is not live yet. This tab will show creator responses once that layer exists."
                        )
                    case .reposts:
                        if creatorReposts.isEmpty {
                            PublicCreatorEmptyState(
                                title: "No reposts yet",
                                detail: "Reposted trusted-voice posts from this creator will appear here."
                            )
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(creatorReposts.enumerated()), id: \.element.id) { index, item in
                                    PublicCreatorPostRow(session: session, item: item)

                                    if index < creatorReposts.count - 1 {
                                        PublicCreatorDivider()
                                    }
                                }
                            }
                        }
                    }
                }

                publicCreatorSection(title: "Profile details", eyebrow: "Identity") {
                    VStack(spacing: 0) {
                        publicCreatorInfoRow(
                            systemImage: "building.2",
                            title: "Organization",
                            subtitle: creator.organization,
                            value: nil
                        )

                        PublicCreatorDivider()

                        publicCreatorInfoRow(
                            systemImage: "person.text.rectangle",
                            title: "Role",
                            subtitle: creator.roleTitle,
                            value: nil
                        )

                        PublicCreatorDivider()

                        publicCreatorInfoRow(
                            systemImage: "tag",
                            title: "Topics",
                            subtitle: creator.topicTags.joined(separator: ", "),
                            value: nil
                        )
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 0)
            .padding(.bottom, 36)
        }
        .navigationBarBackButtonHidden()
        .enablesInteractivePopGesture()
        .directoryBackButton(color: AppPalette.ink) { dismiss() }
        .navigationDestination(item: $activeFollowList) { presentation in
            FollowListView(session: session, presentation: presentation)
        }
        .toolbarBackground(.hidden, for: .navigationBar)
        .background(AppPalette.authHeroNavy.ignoresSafeArea())
    }

    private var creatorHeader: some View {
        ZStack(alignment: .bottomLeading) {
            AppPalette.authHeroNavy

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    Circle()
                        .fill(AppPalette.navy.opacity(0.22))
                        .frame(width: 78, height: 78)
                        .overlay(
                            Text(creatorInitials)
                                .font(.system(size: 28, weight: .bold))
                                .foregroundStyle(.white)
                        )

                    Spacer()

                    FollowPillButton(
                        isFollowing: session.isFollowingCreator(creator.id),
                        count: session.followerCount(for: creator.id)
                    ) {
                        Task { await session.toggleCreatorFollow(creatorID: creator.id) }
                    }

                    BlockIconButton {
                        Task { await session.blockCreator(creatorID: creator.id) }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(creator.displayName)
                            .font(.system(size: 30, weight: .bold))
                            .foregroundStyle(.white)

                        if creator.isVerified {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.84))
                        }
                    }

                    Text("@\(creator.handle)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.76))

                    Text(creator.summary)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.84))
                        .lineLimit(4)
                }

                HStack(spacing: 24) {
                    publicCreatorMetric(title: "Posts", value: "\(creatorPosts.count)")
                    publicCreatorMetric(title: "Followers", value: "\(session.followerCount(for: creator.id))") {
                        guard let creatorProfileID = UUID(uuidString: creator.id) else { return }
                        activeFollowList = .creatorFollowers(creatorProfileID: creatorProfileID, title: "\(creator.displayName) followers")
                    }
                    publicCreatorMetric(title: "Following", value: "\(creatorFollowingCount)") {
                        guard let authUserID = creator.authUserID,
                              let creatorAuthUserID = UUID(uuidString: authUserID) else { return }
                        activeFollowList = .studentFollowing(authUserID: creatorAuthUserID, title: "\(creator.displayName) follows")
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 34)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 286)
    }

    private var creatorInitials: String {
        let parts = creator.displayName
            .split(whereSeparator: \.isWhitespace)
            .prefix(2)
            .map { $0.prefix(1).uppercased() }

        return parts.isEmpty ? "TV" : parts.joined()
    }

    private var creatorFollowingCount: Int {
        guard let authUserID = creator.authUserID else { return 0 }
        return session.followingCount(for: authUserID)
    }
}

@ViewBuilder
private func publicCreatorSection<Content: View>(title: String, eyebrow: String, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 14) {
        SectionEyebrow(text: eyebrow)
        Text(title)
            .font(AppTypography.sectionTitle)
            .foregroundStyle(.white)
        content()
    }
    .padding(16)
    .background(AppPalette.authHeroNavy.opacity(0.72))
    .overlay(
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .stroke(AppPalette.line.opacity(0.6), lineWidth: 1)
    )
    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
}

@ViewBuilder
private func publicCreatorInfoRow(systemImage: String, title: String, subtitle: String, value: String?) -> some View {
    HStack(alignment: .top, spacing: 12) {
        Image(systemName: systemImage)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white.opacity(0.72))
            .frame(width: 22)

        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(AppTypography.bodyStrong)
                .foregroundStyle(.white)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.78))
                .fixedSize(horizontal: false, vertical: true)
        }

        Spacer()

        if let value, !value.isEmpty {
            Text(value)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.62))
        }
    }
    .padding(.vertical, 14)
}

private struct PublicCreatorDivider: View {
    var body: some View {
        Rectangle()
            .fill(AppPalette.line.opacity(0.7))
            .frame(height: 1)
    }
}

@MainActor
@ViewBuilder
private func publicCreatorMetric(title: String, value: String, action: (() -> Void)? = nil) -> some View {
    if let action {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Text(value)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.white)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.62))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    } else {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.headline.weight(.semibold))
                .foregroundStyle(.white)
            Text(title)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.62))
        }
    }
}

private struct StudentProfileDestination: Identifiable, Hashable {
    let id: UUID
}

enum FollowListPresentation: Identifiable, Hashable {
    case studentFollowers(authUserID: UUID, title: String)
    case studentFollowing(authUserID: UUID, title: String)
    case creatorFollowers(creatorProfileID: UUID, title: String)

    var id: String {
        switch self {
        case .studentFollowers(let authUserID, _):
            return "student-followers-\(authUserID.uuidString)"
        case .studentFollowing(let authUserID, _):
            return "student-following-\(authUserID.uuidString)"
        case .creatorFollowers(let creatorProfileID, _):
            return "creator-followers-\(creatorProfileID.uuidString)"
        }
    }

    var title: String {
        switch self {
        case .studentFollowers(_, let title), .studentFollowing(_, let title), .creatorFollowers(_, let title):
            return title
        }
    }
}

private enum StudentPublicStream: String, CaseIterable {
    case comments = "Comments"
    case reposts = "Reposts"
}

struct PublicStudentProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    let authUserID: UUID

    @State private var profile: PublicStudentProfile?
    @State private var comments: [StudentCommentActivity] = []
    @State private var reposts: [StudentRepostActivity] = []
    @State private var selectedStream: StudentPublicStream = .comments
    @State private var activeFollowList: FollowListPresentation?
    @State private var selectedCreator: DashboardCreatorProfile?

    private var isOwnProfile: Bool {
        session.currentAuthUserID == authUserID
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                studentHeader

                studentSection(title: "Profile activity", eyebrow: "Public stream") {
                    StudentPublicStreamPicker(selectedStream: $selectedStream)

                    switch selectedStream {
                    case .comments:
                        if comments.isEmpty {
                            StudentPublicEmptyState(
                                title: "No comments yet",
                                detail: "Student comments on trusted-voice posts will appear here."
                            )
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(comments.enumerated()), id: \.element.id) { index, comment in
                                    StudentCommentActivityRowView(comment: comment)

                                    if index < comments.count - 1 {
                                        DashboardDivider()
                                    }
                                }
                            }
                        }
                    case .reposts:
                        if reposts.isEmpty {
                            StudentPublicEmptyState(
                                title: "No reposts yet",
                                detail: "Trusted-voice posts this student reposts will appear here."
                            )
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(reposts.enumerated()), id: \.element.id) { index, repost in
                                    StudentRepostActivityRowView(
                                        repost: repost,
                                        creator: creatorProfile(for: repost)
                                    ) { creator in
                                        selectedCreator = creator
                                    }

                                    if index < reposts.count - 1 {
                                        DashboardDivider()
                                    }
                                }
                            }
                        }
                    }
                }

                studentSection(title: "Student snapshot", eyebrow: "Identity") {
                    VStack(spacing: 0) {
                        studentInfoRow(
                            systemImage: "building.columns",
                            title: "School",
                            subtitle: (profile?.school ?? "").nonEmptyValue ?? "No school listed"
                        )

                        DashboardDivider()

                        studentInfoRow(
                            systemImage: "graduationcap",
                            title: "Standing",
                            subtitle: (profile?.standing ?? "").nonEmptyValue ?? "No standing listed"
                        )

                        DashboardDivider()

                        studentInfoRow(
                            systemImage: "book.closed",
                            title: "Current major",
                            subtitle: (profile?.currentMajor ?? "").nonEmptyValue ?? "No current major listed"
                        )

                        DashboardDivider()

                        studentInfoRow(
                            systemImage: "target",
                            title: "Primary goal",
                            subtitle: (profile?.primaryGoal ?? "").nonEmptyValue ?? "No primary goal listed"
                        )
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 36)
        }
        .navigationBarBackButtonHidden()
        .enablesInteractivePopGesture()
        .directoryBackButton(color: AppPalette.ink) { dismiss() }
        .screenBackground()
        .task {
            await loadPublicProfile()
        }
        .navigationDestination(item: $activeFollowList) { presentation in
            FollowListView(session: session, presentation: presentation)
        }
        .navigationDestination(item: $selectedCreator) { creator in
            PublicCreatorProfileView(session: session, creator: creator)
        }
    }

    private var studentHeader: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("STUDENT PROFILE")
                            .font(AppTypography.label)
                            .tracking(1.2)
                            .foregroundStyle(AppPalette.navySoft)

                        HStack(alignment: .center, spacing: 14) {
                            Circle()
                                .fill(AppPalette.navy.opacity(0.12))
                                .frame(width: 84, height: 84)
                                .overlay(
                                    Text(studentInitials)
                                        .font(.system(size: 28, weight: .bold))
                                        .foregroundStyle(AppPalette.navy)
                                )

                            VStack(alignment: .leading, spacing: 6) {
                                Text((profile?.displayName ?? "").nonEmptyValue ?? "Student")
                                    .font(.system(size: 30, weight: .bold))
                                    .foregroundStyle(AppPalette.ink)

                                if let handle = profile?.handle?.nonEmptyValue {
                                    Text("@\(handle)")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(AppPalette.navySoft)
                                }
                            }
                        }
                    }

                    Spacer()

                    if !isOwnProfile {
                        FollowPillButton(
                            isFollowing: session.isFollowingStudent(authUserID.uuidString),
                            count: session.studentFollowerCount(for: authUserID.uuidString)
                        ) {
                            Task { await session.toggleStudentFollow(authUserID: authUserID.uuidString) }
                        }
                    }
                }

                Text(studentSummary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    if let school = (profile?.school ?? "").nonEmptyValue {
                        studentHeaderChip(text: school)
                    }

                    if let major = (profile?.currentMajor ?? "").nonEmptyValue {
                        studentHeaderChip(text: major)
                    }

                    if let standing = (profile?.standing ?? "").nonEmptyValue {
                        studentHeaderChip(text: standing)
                    }
                }
            }
            .padding(18)
            .background(
                LinearGradient(
                    colors: [
                        AppPalette.mist.opacity(0.92),
                        AppPalette.paper.opacity(0.96)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

            Rectangle()
                .fill(AppPalette.line)
                .frame(height: 1)

            HStack(spacing: 24) {
                studentMetric(title: "Followers", value: "\(profile?.followerCount ?? session.studentFollowerCount(for: authUserID.uuidString))") {
                    activeFollowList = .studentFollowers(authUserID: authUserID, title: "\((profile?.displayName ?? "").nonEmptyValue ?? "Student") followers")
                }
                studentMetric(title: "Following", value: "\(profile?.followingCount ?? session.followingCount(for: authUserID.uuidString))") {
                    activeFollowList = .studentFollowing(authUserID: authUserID, title: "\((profile?.displayName ?? "").nonEmptyValue ?? "Student") follows")
                }
                studentMetric(title: "Comments", value: "\(profile?.commentCount ?? comments.count)")
                studentMetric(title: "Reposts", value: "\(profile?.repostCount ?? reposts.count)")
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
        }
        .background(AppPalette.surfaceRaised)
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(AppPalette.line, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var studentInitials: String {
        let parts = (profile?.displayName ?? "Student")
            .split(whereSeparator: \.isWhitespace)
            .prefix(2)
            .map { $0.prefix(1).uppercased() }

        return parts.isEmpty ? "S" : parts.joined()
    }

    private var studentSummary: String {
        guard let profile else {
            return "Public profile details are loading."
        }

        let major = profile.currentMajor.trimmingCharacters(in: .whitespacesAndNewlines)
        let school = profile.school.trimmingCharacters(in: .whitespacesAndNewlines)
        let goal = profile.primaryGoal.trimmingCharacters(in: .whitespacesAndNewlines)

        if !major.isEmpty && !school.isEmpty {
            let goalLine = goal.isEmpty ? "" : " Focused on \(goal.lowercased())."
            return "\(major) student at \(school).\(goalLine)"
        }

        if !goal.isEmpty {
            return "Focused on \(goal.lowercased())."
        }

        return "This student can comment on trusted-voice posts and surface reposted ideas publicly."
    }

    private func creatorProfile(for repost: StudentRepostActivity) -> DashboardCreatorProfile? {
        session.dashboardCreators.first {
            $0.id == repost.creatorPostID ||
            $0.handle == repost.creatorHandle ||
            $0.displayName == repost.creatorName
        }
    }

    private func loadPublicProfile() async {
        async let profileTask = session.fetchPublicStudentProfile(authUserID: authUserID)
        async let commentsTask = session.fetchStudentCommentActivity(for: authUserID)
        async let repostsTask = session.fetchStudentRepostActivity(for: authUserID)

        let (loadedProfile, loadedComments, loadedReposts) = await (profileTask, commentsTask, repostsTask)
        profile = loadedProfile
        comments = loadedComments
        reposts = loadedReposts
    }
}

@ViewBuilder
private func studentHeaderChip(text: String) -> some View {
    Text(text)
        .font(.caption.weight(.semibold))
        .foregroundStyle(AppPalette.navy)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(AppPalette.surfaceRaised.opacity(0.95))
        .overlay(
            Capsule()
                .stroke(AppPalette.line, lineWidth: 1)
        )
        .clipShape(Capsule())
}

struct FollowListView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    let presentation: FollowListPresentation

    @State private var entries: [FollowListEntry] = []
    @State private var selectedStudentProfileID: StudentProfileDestination?
    @State private var selectedCreator: DashboardCreatorProfile?

    var body: some View {
        List {
            if entries.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Nothing to show yet")
                        .font(AppTypography.bodyStrong)
                        .foregroundStyle(AppPalette.ink)

                    Text("This list will populate once follows exist for this profile.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .listRowBackground(Color.clear)
            } else {
                ForEach(entries) { entry in
                    FollowListEntryRowView(entry: entry) {
                        open(entry: entry)
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
            }
        }
        .listStyle(.plain)
        .navigationBarBackButtonHidden()
        .enablesInteractivePopGesture()
        .directoryBackButton(color: AppPalette.ink) { dismiss() }
        .screenBackground()
        .task {
            await loadEntries()
        }
        .navigationDestination(item: $selectedStudentProfileID) { destination in
            PublicStudentProfileView(session: session, authUserID: destination.id)
        }
        .navigationDestination(item: $selectedCreator) { creator in
            PublicCreatorProfileView(session: session, creator: creator)
        }
    }

    private func loadEntries() async {
        switch presentation {
        case .studentFollowers(let authUserID, _):
            entries = await session.fetchStudentFollowers(for: authUserID)
        case .studentFollowing(let authUserID, _):
            entries = await session.fetchFollowingList(for: authUserID)
        case .creatorFollowers(let creatorProfileID, _):
            entries = await session.fetchCreatorFollowers(for: creatorProfileID)
        }
    }

    private func open(entry: FollowListEntry) {
        switch entry.kind {
        case .student:
            guard let authUserID = entry.authUserID,
                  let uuid = UUID(uuidString: authUserID) else { return }
            selectedStudentProfileID = StudentProfileDestination(id: uuid)
        case .creator:
            selectedCreator = session.dashboardCreators.first {
                $0.id == entry.creatorProfileID || $0.authUserID == entry.authUserID || $0.handle == entry.handle
            }
        }
    }
}

private struct FollowListEntryRowView: View {
    let entry: FollowListEntry
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Circle()
                    .fill(AppPalette.navy.opacity(0.12))
                    .frame(width: 44, height: 44)
                    .overlay(
                        Text(initials)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(AppPalette.navy)
                    )

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(entry.displayName)
                            .font(AppTypography.bodyStrong)
                            .foregroundStyle(AppPalette.ink)

                        if entry.isVerified {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AppPalette.navy)
                        }
                    }

                    if let handle = entry.handle?.nonEmptyValue {
                        Text("@\(handle)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Text(entry.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var initials: String {
        let parts = entry.displayName
            .split(whereSeparator: \.isWhitespace)
            .prefix(2)
            .map { $0.prefix(1).uppercased() }

        return parts.isEmpty ? "P" : parts.joined()
    }
}

private struct StudentCommentActivityRowView: View {
    let comment: StudentCommentActivity

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(comment.postTitle)
                    .font(AppTypography.bodyStrong)
                    .foregroundStyle(AppPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer()

                Text(relativeDateLabel(from: comment.createdAt))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text(comment.commentBody)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 14)
    }
}

private struct StudentRepostActivityRowView: View {
    let repost: StudentRepostActivity
    let creator: DashboardCreatorProfile?
    let onOpenCreator: (DashboardCreatorProfile) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(repost.postTitle)
                    .font(AppTypography.bodyStrong)
                    .foregroundStyle(AppPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer()

                Text(relativeDateLabel(from: repost.createdAt))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text(repost.postSummary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Text(repost.creatorHandle?.nonEmptyValue.map { "@\($0)" } ?? repost.creatorName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppPalette.navy)

                if let creator {
                    Button("View creator") {
                        onOpenCreator(creator)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppPalette.navy)
                }
            }
        }
        .padding(.vertical, 14)
    }
}

private struct StudentPublicStreamPicker: View {
    @Binding var selectedStream: StudentPublicStream

    var body: some View {
        HStack(spacing: 10) {
            ForEach(StudentPublicStream.allCases, id: \.self) { stream in
                Button {
                    selectedStream = stream
                } label: {
                    Text(stream.rawValue)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selectedStream == stream ? .white : AppPalette.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(selectedStream == stream ? AppPalette.navy : AppPalette.surfaceRaised)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

@ViewBuilder
private func studentSection<Content: View>(title: String, eyebrow: String, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 14) {
        SectionEyebrow(text: eyebrow)
        Text(title)
            .font(AppTypography.sectionTitle)
            .foregroundStyle(AppPalette.ink)
        content()
    }
    .padding(16)
    .background(AppPalette.surfaceRaised)
    .overlay(
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .stroke(AppPalette.line, lineWidth: 1)
    )
    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
}

@ViewBuilder
private func studentInfoRow(systemImage: String, title: String, subtitle: String) -> some View {
    HStack(alignment: .top, spacing: 12) {
        Image(systemName: systemImage)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(AppPalette.navy)
            .frame(width: 22)

        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(AppTypography.bodyStrong)
                .foregroundStyle(AppPalette.ink)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }

        Spacer()
    }
    .padding(.vertical, 14)
}

@MainActor
@ViewBuilder
private func studentMetric(title: String, value: String, action: (() -> Void)? = nil) -> some View {
    if let action {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Text(value)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(AppPalette.ink)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    } else {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.headline.weight(.semibold))
                .foregroundStyle(AppPalette.ink)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct StudentPublicEmptyState: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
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

private func relativeDateLabel(from date: Date?) -> String {
    guard let date else {
        return "Now"
    }

    let formatter = RelativeDateTimeFormatter()
    formatter.unitsStyle = .short
    let value = formatter.localizedString(for: date, relativeTo: .now)
    return value.prefix(1).uppercased() + value.dropFirst()
}

private extension String {
    var nonEmptyValue: String? {
        let value = trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else {
            return nil
        }

        return value
    }
}

private struct PublicCreatorEmptyState: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(AppTypography.bodyStrong)
                .foregroundStyle(.white)

            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 14)
    }
}

private enum CreatorPublicStream: String, CaseIterable {
    case posts = "Posts"
    case replies = "Replies"
    case reposts = "Reposts"
}

private struct CreatorPublicStreamPicker: View {
    @Binding var selectedStream: CreatorPublicStream

    var body: some View {
        HStack(spacing: 10) {
            ForEach(CreatorPublicStream.allCases, id: \.self) { stream in
                Button {
                    selectedStream = stream
                } label: {
                    Text(stream.rawValue)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selectedStream == stream ? .white : AppPalette.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(selectedStream == stream ? AppPalette.navy : AppPalette.surfaceRaised)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct PublicCreatorPostRow: View {
    @ObservedObject var session: AppSession
    let item: DashboardContentMatch
    @State private var showingComments = false
    @State private var showingReportSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(item.post.title)
                    .font(AppTypography.bodyStrong)
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer()

                Text(item.post.timestampLabel)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.58))
            }

            Text(item.post.summary)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.78))
                .fixedSize(horizontal: false, vertical: true)

            Text(item.relevanceReason)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.62))
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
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

                ReportIconButton {
                    showingReportSheet = true
                }

                Spacer()

                SaveIconButton(isSaved: session.isSavedContent(item.post)) {
                    Task { await session.toggleSavedContent(item.post) }
                }
            }
        }
        .padding(.vertical, 14)
        .navigationDestination(isPresented: $showingComments) {
            PostCommentsSheet(session: session, post: item.post)
        }
        .navigationDestination(isPresented: $showingReportSheet) {
            ReportContentSheet(session: session, post: item.post, comment: nil)
        }
    }
}

struct ReportIconButton: View {
    var interactionLocked: Bool = false
    let action: () -> Void

    var body: some View {
        PreciseTapButton(interactionLocked: interactionLocked, action: action) {
            Image(systemName: "flag")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 30)
                .background(AppPalette.surfaceRaised)
                .clipShape(Circle())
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

private struct DashboardDivider: View {
    var body: some View {
        Rectangle()
            .fill(AppPalette.line)
            .frame(height: 1)
            .padding(.leading, 36)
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

private struct PathivonPlusOffer: View {
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Pathivon Plus")
                    .font(AppTypography.bodyStrong)
                    .foregroundStyle(AppPalette.ink)

                Text("Unlock deeper evidence, more saved scenarios, and richer path comparisons.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 10)

            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss Pathivon Plus offer")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(AppPalette.navy)
                .frame(width: 3)
        }
        .overlay(alignment: .top) {
            Rectangle()
                .fill(AppPalette.line)
                .frame(height: 1)
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(AppPalette.line)
                .frame(height: 1)
        }
    }
}

private struct EmptyHomePanel: View {
    let onOpenProfile: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionEyebrow(text: "Recommendation engine")
            Text("Finish onboarding to generate your first ranked path recommendation.")
                .font(AppTypography.sectionTitle)
            Text("Home activates once Pathivon has enough context to score a path.")
                .foregroundStyle(.secondary)

            Button("Review profile") {
                onOpenProfile()
            }
            .buttonStyle(.borderedProminent)
            .tint(AppPalette.navy)
        }
    }
}

private struct HomeSection<Content: View>: View {
    let title: String
    let eyebrow: String
    private let content: Content

    init(title: String, eyebrow: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.eyebrow = eyebrow
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionEyebrow(text: eyebrow)
            Text(title)
                .font(AppTypography.sectionTitle)
                .foregroundStyle(AppPalette.ink)
            content
        }
        .padding(.top, 6)
    }
}

private struct HomeHeroDashboard: View {
    let scenario: PathScenario
    var topInset: CGFloat = 56

    var body: some View {
        VStack(alignment: .center, spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                HeroEyebrow(text: "Current best move")

                Spacer()

                Text("Pathivon score")
                    .font(AppTypography.label)
                    .foregroundStyle(.white.opacity(0.62))
            }

            CompositeScoreRing(
                score: scenario.primaryRecommendation.scores.total,
                confidence: scenario.confidenceLabel
            )
            .padding(.top, 4)

            headline
                .frame(maxWidth: .infinity)

            HStack(spacing: 10) {
                HeroStripLabel(text: scenario.primaryRecommendation.type.title)
                HeroStripDivider()
                HeroStripLabel(text: "Overall \(scenario.primaryRecommendation.scores.total)")
                HeroStripDivider()
                HeroStripLabel(text: scenario.confidenceLabel)
                HeroStripDivider()
                HeroStripLabel(text: "Data-weighted")
            }
            .lineLimit(1)
            .minimumScaleFactor(0.82)
        }
        .padding(.horizontal, 22)
        .padding(.top, topInset)
        .padding(.bottom, 22)
        .background {
            HeroBackground()
                .ignoresSafeArea(edges: .top)
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.white.opacity(0.12))
                .frame(height: 1)
        }
    }

    private var headline: some View {
        VStack(alignment: .center, spacing: 12) {
            Text(scenario.primaryRecommendation.label)
                .font(heroTitleFont)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.72)
                .allowsTightening(true)
                .fixedSize(horizontal: false, vertical: true)

            Text(scenario.primaryRecommendation.summary)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.84))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)

            Text("This is the strongest current direction once fit, timing, upside, flexibility, and switching friction are blended together.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.76))
                .multilineTextAlignment(.center)
                .lineLimit(3)
        }
    }

    private var heroTitleFont: Font {
        let count = scenario.primaryRecommendation.label.count

        switch count {
        case 0...22:
            return .system(size: 36, weight: .bold)
        case 23...38:
            return .system(size: 31, weight: .bold)
        case 39...58:
            return .system(size: 26, weight: .bold)
        default:
            return .system(size: 22, weight: .bold)
        }
    }
}

private struct HeroBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            colorScheme == .dark ? AppPalette.homeHeroNavy : AppPalette.pageBackground
        }
    }
}

private struct HeroEyebrow: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(AppTypography.label)
            .tracking(1.4)
            .foregroundStyle(.white.opacity(0.68))
    }
}

private struct CompositeScoreRing: View {
    let score: Int
    let confidence: String
    @State private var animatedScore: CGFloat = 0

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.14), lineWidth: 12)

            Circle()
                .trim(from: 0, to: animatedScore)
                .stroke(
                    Color.white,
                    style: StrokeStyle(lineWidth: 12, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            Text("\(score)")
                .font(.system(size: 38, weight: .bold))
                .foregroundStyle(.white)
                .monospacedDigit()
        }
        .frame(width: 134, height: 134)
        .onAppear {
            animateScore()
        }
        .onChange(of: score) { _, _ in
            animateScore()
        }
    }

    private func animateScore() {
        let target = CGFloat(max(0, min(score, 100))) / 100.0
        animatedScore = 0

        withAnimation(.timingCurve(0.08, 0.86, 0.14, 1.0, duration: 1.05)) {
            animatedScore = target
        }
    }
}

private struct HeroStripLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(AppTypography.label)
            .foregroundStyle(.white.opacity(0.86))
    }
}

private struct HeroStripDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.white.opacity(0.22))
            .frame(width: 1, height: 14)
    }
}

private struct ScoreSignalPanel: View {
    let scores: RecommendationScores

    var body: some View {
        VStack(spacing: PDS.Space.lg) {
            SignalRow(label: "Fit", value: scores.fit)
            SignalRow(label: "Efficiency", value: scores.efficiency)
            SignalRow(label: "Outcome", value: scores.outcome)
            SignalRow(label: "Flexibility", value: scores.flexibility)
            SignalRow(label: "Low switching friction", value: 100 - scores.switchingFriction)
        }
    }
}

private struct SignalRow: View {
    let label: String
    let value: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(label)
                    .font(PDS.TypeScale.callout.weight(.semibold))
                    .foregroundStyle(AppPalette.ink)
                Spacer()
                Text("\(value)")
                    .font(PDS.TypeScale.bodyStrong)
                    .foregroundStyle(AppPalette.ink)
                    .monospacedDigit()
            }
            PDSMeter(value: value)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label)
        .accessibilityValue("\(value) out of 100")
    }
}

private struct DecisionReasonPanel: View {
    let rationale: [String]
    let watchout: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(rationale, id: \.self) { item in
                CompactBullet(text: item, accent: AppPalette.navy, textColor: AppPalette.ink)
            }

            if let watchout, !watchout.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Main watchout")
                        .font(AppTypography.label)
                        .foregroundStyle(.secondary)
                    Text(watchout)
                        .foregroundStyle(.secondary)
                }
                .padding(.leading, 12)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(AppPalette.navy)
                        .frame(width: 2)
                }
            }
        }
    }
}

/// "Show your work" footer — lists the sources behind any cited figures.
/// Renders only when citations exist; the engine never invents one.
struct SourceCitationFooter: View {
    let sources: [SourceCitation]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Sources")
                .font(AppTypography.label)
                .foregroundStyle(.secondary)
            ForEach(Array(Set(sources)).sorted(by: { $0.label < $1.label }), id: \.self) { source in
                if let url = URL(string: source.url) {
                    Link(destination: url) {
                        HStack(spacing: 4) {
                            Text(source.label)
                                .font(.footnote)
                                .foregroundStyle(AppPalette.navy)
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                } else {
                    Text(source.label)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if let caveat = sources.compactMap(\.caveat).first {
                Text(caveat)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
            }
        }
        .padding(.top, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Data sources: \(sources.map(\.label).joined(separator: ", "))")
    }
}

private struct BackupPathPanel: View {
    let backup: PathRecommendation

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(backup.label)
                    .font(AppTypography.sectionTitle)

                Spacer()

                Text("\(backup.scores.total)")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(AppPalette.navy)
            }

            Text(backup.summary)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                MiniStat(title: "Type", value: backup.type.title)
                MiniStat(title: "Use case", value: "Fallback")
            }
        }
    }
}

private struct ConfidenceEvidencePanel: View {
    let confidenceLabel: String
    let confidenceSummary: String
    let confidenceValue: Int
    let reasons: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(confidenceLabel)
                    .font(AppTypography.sectionTitle)
                    .foregroundStyle(AppPalette.ink)

                Spacer()

                Text("\(confidenceValue)")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(AppPalette.navy)
            }

            Text(confidenceSummary)
                .foregroundStyle(.secondary)

            ForEach(reasons, id: \.self) { reason in
                CompactBullet(text: reason, accent: AppPalette.navy, textColor: AppPalette.ink)
            }
        }
    }
}

private struct NextMoveRail: View {
    let nextSteps: [String]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(Array(nextSteps.enumerated()), id: \.offset) { index, step in
                    NextStepCard(index: index + 1, text: step)
                }
            }
        }
    }
}

private struct NextStepCard: View {
    let index: Int
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(format: "%02d", index))
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(AppPalette.navy)

            Text(text)
                .font(.subheadline)
                .foregroundStyle(AppPalette.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(18)
        .frame(width: 220)
        .frame(minHeight: 130, alignment: .topLeading)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(AppPalette.line)
                .frame(width: 1)
        }
    }
}

private struct SavedScenarioStatusPanel: View {
    let scenario: SavedPathScenario
    let onReturnToLive: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("You are viewing a saved snapshot of \(scenario.primaryPathLabel).")
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                MiniStat(title: "Saved", value: savedDate)
                MiniStat(title: "Primary", value: scenario.primaryPathLabel)
            }

            Button("Return to live recommendation") {
                onReturnToLive()
            }
            .buttonStyle(.bordered)
            .tint(AppPalette.navy)
        }
    }

    private var savedDate: String {
        Self.formatter.string(from: scenario.createdAt)
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
}

private struct SavedScenarioRail: View {
    let scenarios: [SavedPathScenario]
    let activeScenarioID: UUID?
    let onOpenScenario: (SavedPathScenario) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if scenarios.isEmpty {
                Text("No saved scenarios yet.")
                    .font(AppTypography.sectionTitle)
                Text("Saved decisions will appear here for reuse and comparison.")
                    .foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(scenarios) { scenario in
                            SavedScenarioSummaryCard(
                                scenario: scenario,
                                isActive: scenario.id == activeScenarioID,
                                onOpen: {
                                    onOpenScenario(scenario)
                                }
                            )
                        }
                    }
                }
            }
        }
    }
}

private struct SavedScenarioSummaryCard: View {
    let scenario: SavedPathScenario
    let isActive: Bool
    let onOpen: () -> Void

    private var savedDate: String {
        Self.formatter.string(from: scenario.createdAt)
    }

    var body: some View {
        Button {
            onOpen()
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Circle()
                        .fill(AppPalette.navy.opacity(0.12))
                        .frame(width: 34, height: 34)
                        .overlay(
                            Image(systemName: isActive ? "bookmark.fill" : "bookmark")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(AppPalette.navy)
                        )

                    Spacer()

                    Text(savedDate)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Text(scenario.title)
                    .font(AppTypography.bodyStrong)
                    .lineLimit(2)
                    .foregroundStyle(AppPalette.ink)

                Text("Primary: \(scenario.primaryPathLabel)")
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                if let backup = scenario.backupPathLabel, !backup.isEmpty {
                    Text("Backup: \(backup)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Text(isActive ? "Currently open" : "Open snapshot")
                    .font(AppTypography.label)
                    .foregroundStyle(AppPalette.navy)
            }
            .padding(16)
            .frame(width: 220, alignment: .leading)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(isActive ? AppPalette.navy : AppPalette.line)
                    .frame(width: 2)
            }
        }
        .buttonStyle(.plain)
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .none
        return formatter
    }()
}

private struct RecommendationHistoryRail: View {
    let runs: [RecommendationRun]
    let selectedRunID: UUID?
    let onSelectRun: (RecommendationRun) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if runs.isEmpty {
                Text("No recommendation history yet.")
                    .font(AppTypography.sectionTitle)
                Text("Recent engine runs will appear here after onboarding or profile changes.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(runs.enumerated()), id: \.element.id) { index, run in
                    RecommendationHistoryRow(
                        run: run,
                        previousRun: nextOlderRun(after: index),
                        isLatest: index == 0,
                        isSelected: run.id == selectedRunID,
                        onSelect: {
                            onSelectRun(run)
                        }
                    )
                }
            }
        }
    }

    private func nextOlderRun(after index: Int) -> RecommendationRun? {
        let olderIndex = index + 1
        guard runs.indices.contains(olderIndex) else {
            return nil
        }
        return runs[olderIndex]
    }
}

private struct RecommendationHistoryRow: View {
    let run: RecommendationRun
    let previousRun: RecommendationRun?
    let isLatest: Bool
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button {
            onSelect()
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(run.primaryPathLabel)
                        .font(AppTypography.bodyStrong)
                        .foregroundStyle(AppPalette.ink)

                    Spacer()

                    Text(runDate)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 10) {
                    MiniStat(title: "Confidence", value: "\(run.confidenceLabel) \(run.confidenceValue)")
                    MiniStat(title: "Source", value: sourceLabel)
                }

                if let changeSummary {
                    Text(changeSummary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Text(isLatest ? "Current latest recommendation run." : "Earlier recorded recommendation snapshot.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Text(isSelected ? "Selected for compare" : "Compare against current")
                    .font(AppTypography.label)
                    .foregroundStyle(AppPalette.navy)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
        .padding(.vertical, 4)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(isSelected || isLatest ? AppPalette.navy : AppPalette.line)
                .frame(width: isSelected ? 3 : 2)
        }
        .padding(.leading, 14)
    }

    private var sourceLabel: String {
        switch run.source {
        case .onboarding:
            return "Onboarding"
        case .profileUpdate:
            return "Profile update"
        case .accountSetup:
            return "Account setup"
        case .resync:
            return "Resync"
        }
    }

    private var changeSummary: String? {
        guard let previousRun else {
            return nil
        }

        if previousRun.primaryPathLabel != run.primaryPathLabel {
            return "Primary path changed from \(previousRun.primaryPathLabel) to \(run.primaryPathLabel)."
        }

        if previousRun.confidenceLabel != run.confidenceLabel || previousRun.confidenceValue != run.confidenceValue {
            return "Primary path held, but confidence moved from \(previousRun.confidenceLabel) \(previousRun.confidenceValue) to \(run.confidenceLabel) \(run.confidenceValue)."
        }

        if previousRun.backupPathLabel != run.backupPathLabel {
            let previousBackup = previousRun.backupPathLabel ?? "none"
            let currentBackup = run.backupPathLabel ?? "none"
            return "Primary path held, but backup changed from \(previousBackup) to \(currentBackup)."
        }

        return "Recommendation remained stable across this run."
    }

    private var runDate: String {
        Self.formatter.string(from: run.createdAt)
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()
}

private struct MiniStat: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(AppTypography.label)
                .foregroundStyle(.secondary)
            Text(value)
                .font(AppTypography.bodyStrong)
                .foregroundStyle(AppPalette.ink)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(AppPalette.line)
                .frame(width: 1)
        }
    }
}

private struct CompactBullet: View {
    let text: String
    let accent: Color
    let textColor: Color

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Capsule()
                .fill(accent)
                .frame(width: 5, height: 18)
                .padding(.top, 2)

            Text(text)
                .foregroundStyle(textColor)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
