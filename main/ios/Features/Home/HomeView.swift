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
    #if DEBUG
    // Screenshot hooks (same convention as -PathivonDebugInitialTab): open
    // the first feed post's detail or its creator's public profile directly.
    // Presentation reuses the same destinations FeedContentCard navigates
    // to. Never ships: DEBUG-only.
    @State private var debugShowingFirstPost = false
    @State private var debugShowingFirstCreator = false
    #endif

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
                        HomeFeedSkeleton()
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
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-PathivonDebugOpenFirstPost") {
                debugShowingFirstPost = true
            }
            if ProcessInfo.processInfo.arguments.contains("-PathivonDebugOpenFirstCreator") {
                debugShowingFirstCreator = true
            }
            #endif
        }
        #if DEBUG
        .navigationDestination(isPresented: $debugShowingFirstPost) {
            if let item = session.personalizedHomeFeed().first {
                FeedPostDetailView(session: session, item: item)
            }
        }
        .navigationDestination(isPresented: $debugShowingFirstCreator) {
            if let creator = session.personalizedHomeFeed().compactMap(\.creator).first ?? session.dashboardCreators.first {
                PublicCreatorProfileView(session: session, creator: creator)
            }
        }
        #endif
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

// Centered one-liner empty state on the fixed-navy canvas (PDSEmptyState's
// adaptive ink would lose contrast here in light mode, so colors stay local).
private struct HomeFeedEmptyState: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(spacing: PDS.Space.md) {
            Image(systemName: "square.stack")
                .font(.system(size: 28, weight: .regular))
                .foregroundStyle(.white.opacity(0.4))

            Text(title)
                .font(PDS.TypeScale.sectionTitle)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)

            Text(detail)
                .font(PDS.TypeScale.callout)
                .foregroundStyle(.white.opacity(0.72))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, PDS.Space.huge)
        .padding(.horizontal, PDS.Space.xl)
    }
}

/// Skeleton shape of a feed card while the first page loads — white-tinted
/// because the Home canvas is always navy regardless of system scheme.
private struct HomeFeedSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.xl) {
            ForEach(0..<3, id: \.self) { _ in
                VStack(alignment: .leading, spacing: PDS.Space.sm + 2) {
                    HStack {
                        PDSSkeleton(width: 64, height: 10, tint: .white.opacity(0.10))
                        Spacer()
                        PDSSkeleton(width: 48, height: 10, tint: .white.opacity(0.10))
                    }
                    PDSSkeleton(width: 150, height: 14, tint: .white.opacity(0.10))
                    PDSSkeleton(height: 16, tint: .white.opacity(0.12))
                    PDSSkeleton(height: 12, tint: .white.opacity(0.10))
                    PDSSkeleton(width: 230, height: 12, tint: .white.opacity(0.10))
                }
                .padding(.vertical, PDS.Space.lg)
            }
        }
        .padding(.top, PDS.Space.md)
        .accessibilityElement()
        .accessibilityLabel("Loading feed")
    }
}
