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
    // SwiftUI's .refreshable only works on List, not ScrollView — the feed's
    // pull-to-refresh is driven manually off the pull distance instead.
    @State private var hasArmedPullRefresh = false
    @State private var showsBackToTop = false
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
            ScrollViewReader { scrollProxy in
            ScrollView(showsIndicators: false) {
                // One explicit VStack: ScrollView does NOT guarantee vertical
                // stacking of multiple direct children, which silently broke
                // the top/bottom markers (scrollTo no-oped, preferences never
                // moved). The VStack is eager, so the markers stay alive at
                // any scroll depth.
                VStack(spacing: 0) {
                Color.clear
                    .frame(height: 0)
                    .id(HomeView.topAnchorID)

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

                Color.clear
                    .frame(height: 1)
                    .id(HomeView.bottomAnchorID)
                }
                .background {
                    FeedScrollOffsetObserver { offset in
                        handleScrollChange(offset: offset)
                    }
                }
            }
            #if DEBUG
            // Screenshot hook (same convention as the other -PathivonDebug*
            // args): programmatically scrolls the feed down so scroll-driven
            // UI (back-to-top button) can be verified without touch. Never
            // ships: DEBUG-only.
            .task {
                if ProcessInfo.processInfo.arguments.contains("-PathivonDebugScrollFeedToBottom") {
                    NSLog("PathivonDebug: scroll hook armed")
                    try? await Task.sleep(for: .seconds(2))
                    NSLog("PathivonDebug: firing scrollTo bottom")
                    withAnimation(.easeInOut(duration: 0.6)) {
                        scrollProxy.scrollTo(HomeView.bottomAnchorID, anchor: .bottom)
                    }
                    NSLog("PathivonDebug: scrollTo returned")
                }
            }
            #endif
            .overlay(alignment: .bottomTrailing) {
                if showsBackToTop {
                    PDSBackToTopButton(
                        foreground: .white,
                        background: .white.opacity(0.14),
                        border: .white.opacity(0.22)
                    ) {
                        withAnimation(.easeInOut(duration: 0.4)) {
                            scrollProxy.scrollTo(HomeView.topAnchorID, anchor: .top)
                        }
                    }
                    .padding(.trailing, 14)
                    .padding(.bottom, 124)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            }

            FeedPullRefreshIndicator(
                progress: pullProgress,
                isRefreshing: session.isRefreshingDashboardFeed
            )
            .padding(.top, topContentInset + 10)
            .offset(y: min(pullDistance * 0.38, 30))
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
    }

    static let topAnchorID = "pathivonHomeFeedTop"
    static let bottomAnchorID = "pathivonHomeFeedBottom"

    private func handleScrollChange(offset: CGFloat) {
        // offset: 0 at rest top, negative while pulled down, positive when
        // scrolled into the feed.
        let distance = max(0, -offset)
        pullDistance = distance

        // Manual pull-to-refresh: fire once when the pull crosses the
        // threshold; re-arm only after the feed settles back near rest.
        if distance > 64, !hasArmedPullRefresh, !session.isRefreshingDashboardFeed {
            hasArmedPullRefresh = true
            triggerRefreshHaptic()
            Task { await session.refreshDashboardFeed() }
        } else if distance < 6, hasArmedPullRefresh, !session.isRefreshingDashboardFeed {
            hasArmedPullRefresh = false
        }

        // Back-to-top button: slides in once the top of the page is out of
        // view, slides back off when the user returns near the top
        // (hysteresis so it doesn't flicker at the boundary).
        if offset > 360, !showsBackToTop {
            withAnimation(.spring(duration: 0.35)) { showsBackToTop = true }
        } else if offset < 280, showsBackToTop {
            withAnimation(.spring(duration: 0.35)) { showsBackToTop = false }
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
        FeedRefreshHaptic.trigger()
    }

    private var simulatorSubtitle: String {
        if let scenario = session.currentScenario {
            return "Current best move: \(scenario.primaryRecommendation.label)"
        }

        return "Run a fresh path recommendation, compare options, and see what Pathivon is leaning toward."
    }
}

/// Shared pull-to-refresh ring for the feed pages. `tint` defaults to white
/// for Home's fixed-navy canvas; Explore passes the adaptive brand navy.
struct FeedPullRefreshIndicator: View {
    let progress: CGFloat
    let isRefreshing: Bool
    var tint: Color = .white
    @State private var spinAngle: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var displayedProgress: CGFloat {
        isRefreshing ? 0.78 : min(progress, 1)
    }

    var body: some View {
        let shouldShow = isRefreshing || progress > 0.02

        ZStack {
            Circle()
                .stroke(tint.opacity(0.18), lineWidth: 3)

            Circle()
                .trim(from: 0, to: max(0.06, displayedProgress * 0.92))
                .stroke(
                    tint,
                    style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                )
                .rotationEffect(.degrees(isRefreshing ? spinAngle : Double(progress) * 300))
        }
        .frame(width: 26, height: 26)
        .scaleEffect(isRefreshing ? 1 : 0.76 + min(progress, 1) * 0.3)
        .opacity(shouldShow ? min(1, max(progress * 1.4, isRefreshing ? 1 : 0.18)) : 0)
        .animation(.easeOut(duration: 0.16), value: progress)
        .animation(.easeOut(duration: 0.16), value: isRefreshing)
        .onChange(of: isRefreshing) { _, refreshing in
            if refreshing, !reduceMotion {
                spinAngle = 0
                withAnimation(.linear(duration: 0.85).repeatForever(autoreverses: false)) {
                    spinAngle = 360
                }
            } else {
                withAnimation(.easeOut(duration: 0.2)) {
                    spinAngle = 0
                }
            }
        }
    }
}

/// Shared trigger haptic for the feed pull-to-refresh.
enum FeedRefreshHaptic {
    @MainActor
    static func trigger() {
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.prepare()
        generator.impactOccurred(intensity: 0.95)
    }
}

/// Streams the enclosing UIScrollView's vertical offset relative to its rest
/// position: 0 at top, positive when scrolled down, negative while pulled.
/// SwiftUI's GeometryReader/preference pipeline does not re-evaluate during
/// scrolling in this shell on iOS 17 (verified with breadcrumbs), so the
/// offset is observed at the UIKit layer — same precedent as
/// MainTabView's SidebarPanInstaller. Place inside the scroll content
/// (e.g. as a background) so the superview walk finds the scroll view.
struct FeedScrollOffsetObserver: UIViewRepresentable {
    let onChange: (CGFloat) -> Void

    func makeUIView(context: Context) -> ObserverView {
        ObserverView(onChange: onChange)
    }

    func updateUIView(_ view: ObserverView, context: Context) {
        view.onChange = onChange
    }

    final class ObserverView: UIView {
        var onChange: (CGFloat) -> Void
        private var observation: NSKeyValueObservation?

        init(onChange: @escaping (CGFloat) -> Void) {
            self.onChange = onChange
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            backgroundColor = .clear
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("unused") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            attachIfNeeded()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            attachIfNeeded()
        }

        private func attachIfNeeded() {
            guard observation == nil else { return }
            var candidate: UIView? = superview
            while let view = candidate, !(view is UIScrollView) {
                candidate = view.superview
            }
            guard let scrollView = candidate as? UIScrollView else { return }
            observation = scrollView.observe(\.contentOffset, options: [.initial, .new]) { [weak self] scrollView, _ in
                let relative = scrollView.contentOffset.y + scrollView.adjustedContentInset.top
                if Thread.isMainThread {
                    self?.onChange(relative)
                } else {
                    DispatchQueue.main.async { self?.onChange(relative) }
                }
            }
        }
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

/// One ghost post with the PDS gloss sweep while the first page loads
/// (founder spec 2026-07-06, Instagram reference: the page opens first,
/// a single shimmering post template holds the space, real posts replace
/// it). White-tinted because the Home canvas is always navy.
private struct HomeFeedSkeleton: View {
    private let ghost = Color.white.opacity(0.10)
    private let ghostBright = Color.white.opacity(0.13)

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            HStack(spacing: PDS.Space.sm + 2) {
                Circle()
                    .fill(ghostBright)
                    .frame(width: 38, height: 38)
                VStack(alignment: .leading, spacing: 6) {
                    PDSSkeleton(width: 120, height: 11, tint: ghostBright)
                    PDSSkeleton(width: 76, height: 9, tint: ghost)
                }
                Spacer()
            }

            PDSSkeleton(width: 260, height: 15, tint: ghostBright)
            PDSSkeleton(height: 11, tint: ghost)
            PDSSkeleton(width: 210, height: 11, tint: ghost)

            RoundedRectangle(cornerRadius: PDS.Radius.lg, style: .continuous)
                .fill(ghost)
                .frame(height: 190)
                .frame(maxWidth: .infinity)

            HStack(spacing: PDS.Space.sm) {
                ForEach(0..<3, id: \.self) { _ in
                    Capsule()
                        .fill(ghost)
                        .frame(width: 68, height: 20)
                }
            }
        }
        .padding(.vertical, PDS.Space.xl)
        .pdsShimmer()
        .accessibilityElement()
        .accessibilityLabel("Loading feed")
    }
}
