import SwiftUI
import UIKit

private enum AppTab: Hashable {
    case home
    case explore
    case simulator
    case dm
    case profile

    var iconName: String {
        switch self {
        case .home:
            return "house"
        case .explore:
            return "globe.americas"
        case .simulator:
            return "point.bottomleft.forward.to.point.topright.scurvepath"
        case .dm:
            return "bubble.left.and.bubble.right"
        case .profile:
            return "line.3.horizontal"
        }
    }
}

private enum StudentSidebarDestination: String, Identifiable, Hashable {
    case publicProfile
    case plus
    case history
    case followedCreators
    case helpCenter
    case notifications
    case compare
    case plan

    var id: String { rawValue }
}

struct MainTabView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var session: AppSession
    @State private var selectedTab: AppTab = {
        #if DEBUG
        // Lets simulator verification runs open a specific tab:
        // simctl launch ... -PathivonDebugInitialTab simulator
        switch UserDefaults.standard.string(forKey: "PathivonDebugInitialTab") {
        case "explore": return .explore
        case "simulator": return .simulator
        case "dm": return .dm
        case "profile": return .profile
        default: break
        }
        #endif
        return .home
    }()
    @State private var selectedHomeFeedMode: HomeFeedMode = .forYou
    @State private var isShowingSidebar = false
    @State private var activeDestination: StudentSidebarDestination? = {
        #if DEBUG
        // Same convention as -PathivonDebugInitialTab: lets simulator
        // verification runs open a drawer destination directly.
        // Never ships: DEBUG-only.
        switch UserDefaults.standard.string(forKey: "PathivonDebugInitialDestination") {
        case "compare": return .compare
        case "plan": return .plan
        default: break
        }
        #endif
        return nil
    }()
    @State private var activePolicy: PolicyDocumentKind?
    @State private var sidebarDragTranslation: CGFloat = 0
    @State private var isTopAvatarVisible = true
    @State private var isSidebarShellActive = false
    @State private var dmSearchQuery = ""

    private let sidebarSettleAnimation = Animation.interactiveSpring(
        response: 0.28,
        dampingFraction: 0.88,
        blendDuration: 0.12
    )

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let maxVisibleShellWidth: CGFloat = 116
                let drawerWidth = min(
                    312,
                    geometry.size.width * 0.82,
                    max(0, geometry.size.width - maxVisibleShellWidth)
                )
                let homeTopContentInset = geometry.safeAreaInsets.top + AppChromeLayout.safetyTopBarHeight + AppChromeLayout.topBarHeight + 42
                let exploreTopContentInset = geometry.safeAreaInsets.top + AppChromeLayout.safetyTopBarHeight + AppChromeLayout.topBarHeight + 12
                let dmTopContentInset = geometry.safeAreaInsets.top + AppChromeLayout.safetyTopBarHeight + AppChromeLayout.topBarHeight + 18
                let simulatorTopContentInset = geometry.safeAreaInsets.top + AppChromeLayout.safetyTopBarHeight + AppChromeLayout.topBarHeight
                let profileTopContentInset = geometry.safeAreaInsets.top + AppChromeLayout.safetyTopBarHeight + AppChromeLayout.topBarHeight + 12
                let shellTravel = shellTravelDistance(
                    containerWidth: geometry.size.width,
                    drawerWidth: drawerWidth,
                    maxVisibleShellWidth: maxVisibleShellWidth
                )
                let sidebarProgress = sidebarProgress(for: drawerWidth)
                let contentXOffset = contentOffset(shellTravel: shellTravel, drawerWidth: drawerWidth)
                let shellCornerRadius = isSidebarShellActive ? deviceScreenCornerRadius : 0
                ZStack(alignment: .bottomLeading) {
                    (sidebarProgress > 0.001 ? AppPalette.surfaceSolid : AppPalette.pageBackground)
                        .ignoresSafeArea()

                    ZStack(alignment: .bottom) {
                        Group {
                            switch selectedTab {
                            case .home:
                                HomeView(
                                    session: session,
                                    selectedFeedMode: $selectedHomeFeedMode,
                                    topContentInset: homeTopContentInset,
                                    onOpenProfile: { selectedTab = .profile },
                                    onTopAvatarVisibilityChange: updateTopAvatarVisibility(_:)
                                )
                            case .explore:
                                ExploreView(
                                    session: session,
                                    topContentInset: exploreTopContentInset,
                                    onTopAvatarVisibilityChange: updateTopAvatarVisibility(_:)
                                )
                            case .simulator:
                                SimulatorOverviewView(
                                    session: session,
                                    topContentInset: simulatorTopContentInset,
                                    onOpenProfile: { selectedTab = .profile },
                                    showsDashboardBackButton: false
                                )
                            case .dm:
                                StudentDMView(
                                    session: session,
                                    topContentInset: dmTopContentInset,
                                    searchQuery: $dmSearchQuery
                                )
                            case .profile:
                                ProfileView(session: session, topContentInset: profileTopContentInset)
                            }
                        }

                        if showsRootChrome {
                            StudentShellTopBar(
                                session: session,
                                backgroundColor: rootChromeColor,
                                foregroundColor: rootChromeForegroundColor,
                                avatarOpacity: avatarOpacity(for: drawerWidth),
                                sidebarProgress: sidebarProgress,
                                contentOpacity: topChromeContentOpacity,
                                homeFeedMode: selectedTab == .home ? $selectedHomeFeedMode : nil,
                                searchText: selectedTab == .dm ? $dmSearchQuery : nil
                            ) {
                                toggleSidebar()
                            } onOpenNotifications: {
                                activeDestination = .notifications
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                            .animation(.easeInOut(duration: 0.18), value: isTopAvatarVisible)
                        }

                        BottomNavigationBar(selectedTab: $selectedTab)
                            .opacity(bottomChromeOpacity)
                            .animation(.easeInOut(duration: 0.18), value: isTopAvatarVisible)

                        RoundedRectangle(
                            cornerRadius: shellCornerRadius,
                            style: .continuous
                        )
                        .fill(Color.black.opacity(sidebarProgress > 0.001 ? 0.14 * sidebarProgress : 0))
                        .allowsHitTesting(sidebarProgress > 0.001)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .background(rootShellBackgroundColor)
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: shellCornerRadius,
                            style: .continuous
                        )
                    )
                    .overlay {
                        RoundedRectangle(
                            cornerRadius: shellCornerRadius,
                            style: .continuous
                        )
                        .stroke(shellStrokeColor.opacity(sidebarProgress > 0.001 ? 0.18 : 0), lineWidth: 1)
                    }
                    .offset(x: contentXOffset)
                    .animation(sidebarDragTranslation == 0 ? sidebarSettleAnimation : nil, value: isShowingSidebar)

                    StudentSidebarDrawer(
                        session: session,
                        width: drawerWidth,
                        onSelectProfile: {
                            activeDestination = .publicProfile
                            closeSidebar()
                        },
                        onSelectPlus: {
                            activeDestination = .plus
                            closeSidebar()
                        },
                        onSelectHistory: {
                            activeDestination = .history
                            closeSidebar()
                        },
                        onSelectFollowedCreators: {
                            activeDestination = .followedCreators
                            closeSidebar()
                        },
                        onSelectCompare: {
                            activeDestination = .compare
                            closeSidebar()
                        },
                        onSelectPlan: {
                            activeDestination = .plan
                            closeSidebar()
                        },
                        onSelectSettings: {
                            selectedTab = .profile
                            closeSidebar()
                        },
                        onSelectPrivacy: {
                            activePolicy = .privacyOverview
                            closeSidebar()
                        },
                        onSelectHelp: {
                            activeDestination = .helpCenter
                            closeSidebar()
                        }
                    )
                    .offset(x: drawerOffset(for: drawerWidth))
                    .animation(sidebarDragTranslation == 0 ? sidebarSettleAnimation : nil, value: isShowingSidebar)
                }
                .contentShape(Rectangle())
                .modifier(
                    SidebarPanInstaller(
                        shouldEngage: { canInteractWithSidebar },
                        isSidebarOpen: { isShowingSidebar },
                        onChanged: { translationX in
                            handleSidebarPanChanged(translationX: translationX, drawerWidth: drawerWidth)
                        },
                        onEnded: { translationX, velocityX in
                            handleSidebarPanEnded(
                                translationX: translationX,
                                velocityX: velocityX,
                                drawerWidth: drawerWidth
                            )
                        }
                    )
                )
                .navigationDestination(item: $activeDestination) { destination in
                    switch destination {
                    case .publicProfile:
                        if let authUserID = session.currentAuthUserID {
                            PublicStudentProfileView(session: session, authUserID: authUserID)
                        }
                    case .plus:
                        StudentPlusView()
                    case .history:
                        StudentSavedPostsView(session: session)
                    case .followedCreators:
                        StudentFollowedCreatorsView(session: session)
                    case .helpCenter:
                        StudentHelpCenterView()
                    case .notifications:
                        StudentNotificationsView()
                    case .compare:
                        CompareView(session: session, showsDashboardBackButton: true)
                    case .plan:
                        PlanView(session: session, showsDashboardBackButton: true)
                    }
                }
                .navigationDestination(item: $activePolicy) { policy in
                    PolicyDocumentView(document: policy)
                }
            }
            .ignoresSafeArea()
        }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: selectedTab) { _, newTab in
            isTopAvatarVisible = newTab == .home || newTab == .explore || newTab == .simulator || newTab == .dm || newTab == .profile
            if newTab == .profile {
                isShowingSidebar = false
                sidebarDragTranslation = 0
                isSidebarShellActive = false
            }
        }
    }

    private func closeSidebar() {
        withAnimation(sidebarSettleAnimation) {
            isShowingSidebar = false
            sidebarDragTranslation = 0
        }
        scheduleSidebarShellDeactivation()
    }

    private func toggleSidebar() {
        guard canInteractWithSidebar else { return }
        let willOpenSidebar = !isShowingSidebar
        isSidebarShellActive = true
        withAnimation(sidebarSettleAnimation) {
            isShowingSidebar.toggle()
        }

        if willOpenSidebar != isShowingSidebar {
            triggerSidebarHaptic()
        }

        if !isShowingSidebar {
            scheduleSidebarShellDeactivation()
        }
    }

    private func scheduleSidebarShellDeactivation() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
            guard !isShowingSidebar, abs(sidebarDragTranslation) < 0.5 else { return }
            isSidebarShellActive = false
        }
    }

    private func handleSidebarPanChanged(translationX: CGFloat, drawerWidth: CGFloat) {
        guard canInteractWithSidebar, drawerWidth > 0 else { return }
        isSidebarShellActive = true
        if isShowingSidebar {
            sidebarDragTranslation = max(-drawerWidth, min(0, translationX))
        } else {
            sidebarDragTranslation = max(0, min(drawerWidth, translationX))
        }
    }

    private func handleSidebarPanEnded(translationX: CGFloat, velocityX: CGFloat, drawerWidth: CGFloat) {
        guard canInteractWithSidebar, drawerWidth > 0 else {
            sidebarDragTranslation = 0
            return
        }

        let threshold = drawerWidth * 0.22
        let flickVelocity: CGFloat = 600
        let wasShowingSidebar = isShowingSidebar

        withAnimation(sidebarSettleAnimation) {
            if isShowingSidebar {
                // Stay open unless dragged or flicked left past the threshold.
                let shouldClose = translationX < -threshold || velocityX < -flickVelocity
                isShowingSidebar = !shouldClose
            } else {
                // Open when dragged or flicked right past the threshold.
                isShowingSidebar = translationX > threshold || velocityX > flickVelocity
            }
            sidebarDragTranslation = 0
        }

        if wasShowingSidebar != isShowingSidebar {
            triggerSidebarHaptic()
        }

        if !isShowingSidebar {
            scheduleSidebarShellDeactivation()
        }
    }

    private var deviceScreenCornerRadius: CGFloat {
        DeviceScreenPerimeter.current.cornerRadius
    }

    private func contentOffset(shellTravel: CGFloat, drawerWidth: CGFloat) -> CGFloat {
        let progress = sidebarProgress(for: drawerWidth)
        return shellTravel * progress
    }

    private func drawerOffset(for drawerWidth: CGFloat) -> CGFloat {
        if isShowingSidebar {
            return min(0, sidebarDragTranslation)
        }

        return -drawerWidth + max(0, sidebarDragTranslation)
    }

    private func avatarOpacity(for drawerWidth: CGFloat) -> Double {
        let progress = sidebarProgress(for: drawerWidth)
        return 1.0 - (progress * 0.92)
    }

    private func sidebarProgress(for drawerWidth: CGFloat) -> CGFloat {
        guard drawerWidth.isFinite, drawerWidth > 0 else { return 0 }
        let progress: CGFloat
        if isShowingSidebar {
            progress = 1 + (min(0, sidebarDragTranslation) / drawerWidth)
        } else {
            progress = max(0, sidebarDragTranslation) / drawerWidth
        }
        return min(max(progress, 0), 1)
    }

    private func shellTravelDistance(
        containerWidth: CGFloat,
        drawerWidth: CGFloat,
        maxVisibleShellWidth: CGFloat
    ) -> CGFloat {
        guard containerWidth.isFinite, drawerWidth.isFinite else { return 0 }
        return max(0, min(drawerWidth, containerWidth - maxVisibleShellWidth))
    }

    private var topChromeContentOpacity: Double {
        switch selectedTab {
        case .home, .explore, .simulator, .dm, .profile:
            return isTopAvatarVisible ? 1 : 0
        }
    }

    private var showsRootChrome: Bool {
        selectedTab == .home || selectedTab == .explore || selectedTab == .simulator || selectedTab == .dm || selectedTab == .profile
    }

    private var canInteractWithSidebar: Bool {
        selectedTab != .profile
    }

    private var rootChromeColor: Color {
        switch selectedTab {
        case .home:
            return AppPalette.homeHeroNavy
        case .explore, .simulator, .dm, .profile:
            return AppPalette.pageBackground
        }
    }

    private var rootShellBackgroundColor: Color {
        switch selectedTab {
        case .home:
            return AppPalette.homeHeroNavy
        case .explore, .simulator, .dm, .profile:
            return AppPalette.pageBackground
        }
    }

    private var rootChromeForegroundColor: Color {
        switch selectedTab {
        case .home:
            return .white
        case .explore, .simulator, .dm, .profile:
            return AppPalette.ink
        }
    }

    private var bottomChromeOpacity: Double {
        switch selectedTab {
        case .home, .explore, .simulator:
            return isTopAvatarVisible ? 1 : 0
        case .dm, .profile:
            return 1
        }
    }

    private var shellStrokeColor: Color {
        colorScheme == .dark ? .white : AppPalette.navy
    }

    private func updateTopAvatarVisibility(_ isVisible: Bool) {
        guard selectedTab == .home || selectedTab == .explore || selectedTab == .simulator || selectedTab == .dm || selectedTab == .profile else { return }
        guard isTopAvatarVisible != isVisible else { return }
        isTopAvatarVisible = isVisible
    }

    private func triggerSidebarHaptic() {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.prepare()
        generator.impactOccurred(intensity: 0.8)
    }
}

private struct DeviceScreenPerimeter {
    let cornerRadius: CGFloat

    static var current: DeviceScreenPerimeter {
        let model = hardwareIdentifier()
        return DeviceScreenPerimeter(cornerRadius: mappedCornerRadius(for: model))
    }

    private static func mappedCornerRadius(for model: String) -> CGFloat {
        if let exactRadius = exactModelCornerRadius[model] {
            return exactRadius
        }

        if model.hasPrefix("iPhone18,") {
            return 60
        }

        if model.hasPrefix("iPhone17,") {
            return 60
        }

        if model.hasPrefix("iPhone16,") {
            return 58
        }

        if model.hasPrefix("iPhone15,") {
            return 56
        }

        if model.hasPrefix("iPhone14,") || model.hasPrefix("iPhone13,") {
            return 54
        }

        if model.hasPrefix("iPhone12,") || model.hasPrefix("iPhone11,") {
            return 48
        }

        if model.hasPrefix("iPhone10,") {
            return 44
        }

        if UIDevice.current.userInterfaceIdiom == .pad {
            return 24
        }

        return 52
    }

    private static let exactModelCornerRadius: [String: CGFloat] = [
        "iPhone16,2": 58, // iPhone 15 Pro Max
        "iPhone18,1": 56, // iPhone 17 Pro
        "iPhone18,2": 62, // iPhone 17 Pro Max
    ]

    private static func hardwareIdentifier() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        return withUnsafePointer(to: &systemInfo.machine) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: 1) { chars in
                String(cString: chars)
            }
        }
    }
}

private struct StudentShellTopBar: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var session: AppSession
    let backgroundColor: Color
    let foregroundColor: Color
    let avatarOpacity: Double
    let sidebarProgress: Double
    let contentOpacity: Double
    let homeFeedMode: Binding<HomeFeedMode>?
    let searchText: Binding<String>?
    let onOpenSidebar: () -> Void
    let onOpenNotifications: () -> Void

    var body: some View {
        GeometryReader { geometry in
            let clampedContentOpacity = min(max(contentOpacity, 0), 1)
            let visibleBarHeight = AppChromeLayout.collapsedTopBarHeight + ((AppChromeLayout.topBarHeight - AppChromeLayout.collapsedTopBarHeight) * clampedContentOpacity)
            let selectorHeight: CGFloat = homeFeedMode == nil ? 0 : 30
            let selectorSpacing: CGFloat = homeFeedMode == nil ? 0 : 10
            let totalHeight = geometry.safeAreaInsets.top + AppChromeLayout.safetyTopBarHeight + visibleBarHeight + selectorHeight + selectorSpacing
            let clampedAvatarOpacity = sidebarProgress >= 0.98 ? 0 : min(max(avatarOpacity, 0), 1)
            ZStack(alignment: .top) {
                backgroundColor
                    .frame(height: totalHeight)
                    .overlay(alignment: .bottom) {
                        Rectangle()
                            .fill(homeFeedMode == nil ? AppPalette.line : Color.white.opacity(0.08))
                            .frame(height: PDS.Border.hairline)
                    }

                VStack(spacing: selectorSpacing) {
                    HStack(spacing: 0) {
                        StudentShellAvatarButton(session: session, action: onOpenSidebar)
                            .opacity(clampedAvatarOpacity)
                            .allowsHitTesting(clampedAvatarOpacity > 0.02)

                        Spacer(minLength: PDS.Space.md)

                        if let searchText {
                            PDSSearchBar(text: searchText, placeholder: "Search messages", maxWidth: 214)
                        } else {
                            Image("BrandLogo")
                                .resizable()
                                .renderingMode(.original)
                                .scaledToFit()
                                .frame(width: 188, height: 36)
                                // Home's bar is fixed navy in both system schemes, so the
                                // wordmark must resolve to its white (dark-appearance)
                                // variant there. Other tabs' bars are adaptive and the
                                // asset's appearance variants are already correct.
                                .environment(\.colorScheme, homeFeedMode != nil ? .dark : colorScheme)
                                .accessibilityHidden(true)
                        }

                        Spacer(minLength: PDS.Space.md)

                        Button(action: onOpenNotifications) {
                            Image(systemName: "bell")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(foregroundColor)
                                .frame(width: 38, height: 38)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Notifications")
                    }

                    if let homeFeedMode {
                        HomeFeedModePicker(selection: homeFeedMode)
                    }
                }
                .padding(.horizontal, PDS.Space.lg)
                .padding(.top, geometry.safeAreaInsets.top + AppChromeLayout.safetyTopBarHeight + 6)
                .opacity(clampedContentOpacity)
                .offset(y: -10 * (1 - clampedContentOpacity))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .frame(height: totalHeight, alignment: .top)
            .ignoresSafeArea(edges: .top)
        }
        .allowsHitTesting(true)
    }
}

private struct HomeFeedModePicker: View {
    @Binding var selection: HomeFeedMode

    var body: some View {
        PDSFeedModeTabs(
            options: HomeFeedMode.allCases,
            selection: $selection,
            title: { $0.rawValue }
        )
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

private struct BottomNavigationBar: View {
    @Binding var selectedTab: AppTab

    private let items: [PDSBottomNavItem<AppTab>] = [
        PDSBottomNavItem(id: .home, systemImage: AppTab.home.iconName, accessibilityLabel: "Home"),
        PDSBottomNavItem(id: .explore, systemImage: AppTab.explore.iconName, accessibilityLabel: "Explore"),
        PDSBottomNavItem(id: .simulator, systemImage: AppTab.simulator.iconName, accessibilityLabel: "Pathivon Simulator"),
        PDSBottomNavItem(id: .dm, systemImage: AppTab.dm.iconName, accessibilityLabel: "Direct messages"),
        PDSBottomNavItem(id: .profile, systemImage: AppTab.profile.iconName, accessibilityLabel: "Profile"),
    ]

    var body: some View {
        PDSBottomNavBar(items: items, selection: $selectedTab)
            .offset(y: -18)
    }
}

private struct StudentDMView: View {
    @ObservedObject var session: AppSession
    let topContentInset: CGFloat
    @Binding var searchQuery: String
    @State private var followedCreators: [FollowListEntry] = []

    private var filteredCreators: [FollowListEntry] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return followedCreators }
        return followedCreators.filter { creator in
            creator.displayName.localizedCaseInsensitiveContains(query) ||
            (creator.handle?.localizedCaseInsensitiveContains(query) ?? false) ||
            creator.subtitle.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                if searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Direct messages")
                            .font(AppTypography.screenTitle)
                            .foregroundStyle(AppPalette.ink)

                        Text("Private conversations with creators and other students will live here.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(spacing: 14) {
                        DMPreviewCard(
                            title: "Trusted voices",
                            subtitle: "Search for a creator you follow to start a private conversation."
                        )

                        DMPreviewCard(
                            title: "Inbox",
                            subtitle: "New messages, reply threads, and request approvals will show up here."
                        )
                    }
                } else if filteredCreators.isEmpty {
                    DMPreviewCard(
                        title: "No matches",
                        subtitle: "No followed creators matched \"\(searchQuery)\"."
                    )
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Start a conversation")
                            .font(AppTypography.bodyStrong)
                            .foregroundStyle(AppPalette.ink)

                        ForEach(filteredCreators) { creator in
                            Button {
                            } label: {
                                let handleText = creator.handle.map { "@\($0)" } ?? creator.displayName
                                HStack(spacing: 12) {
                                    Circle()
                                        .fill(AppPalette.navy.opacity(0.12))
                                        .frame(width: 44, height: 44)
                                        .overlay(
                                            Text(initials(for: creator.displayName))
                                                .font(.system(size: 16, weight: .bold))
                                                .foregroundStyle(AppPalette.navy)
                                        )

                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 6) {
                                            Text(creator.displayName)
                                                .font(AppTypography.bodyStrong)
                                                .foregroundStyle(AppPalette.ink)

                                            if creator.isVerified {
                                                Image(systemName: "checkmark.seal.fill")
                                                    .font(.system(size: 12, weight: .semibold))
                                                    .foregroundStyle(AppPalette.navy)
                                            }
                                        }

                                        Text(handleText)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)

                                        Text(creator.subtitle)
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer()
                                }
                                .padding(18)
                                .background(AppPalette.surfaceRaised)
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, topContentInset)
            .padding(.bottom, 120)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(AppPalette.pageBackground)
        .task {
            guard let authUserID = session.currentAuthUserID else { return }
            let following = await session.fetchFollowingList(for: authUserID)
            followedCreators = following.filter { $0.kind == .creator }
        }
    }

    private func initials(for name: String) -> String {
        let pieces = name
            .split(whereSeparator: \.isWhitespace)
            .prefix(2)
            .map { $0.prefix(1).uppercased() }
        return pieces.isEmpty ? "D" : pieces.joined()
    }
}

private struct DMPreviewCard: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(AppTypography.bodyStrong)
                .foregroundStyle(AppPalette.ink)

            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(AppPalette.surfaceRaised)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

private struct StudentShellAvatarButton: View {
    @ObservedObject var session: AppSession
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            PDSAvatar(
                imageData: session.profile.avatarImageData,
                initials: initials,
                size: .medium,
                showsBorder: true,
                showsShadow: true
            )
        }
        .buttonStyle(.plain)
    }

    private var initials: String {
        let source = session.profile.preferredName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? session.profile.displayName
            : session.profile.preferredName
        return PDSAvatar.initials(from: source)
    }
}

private struct StudentSidebarDrawer: View {
    @ObservedObject var session: AppSession
    let width: CGFloat
    let onSelectProfile: () -> Void
    let onSelectPlus: () -> Void
    let onSelectHistory: () -> Void
    let onSelectFollowedCreators: () -> Void
    let onSelectCompare: () -> Void
    let onSelectPlan: () -> Void
    let onSelectSettings: () -> Void
    let onSelectPrivacy: () -> Void
    let onSelectHelp: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: PDS.Space.md) {
                    PDSAvatar(
                        imageData: session.profile.avatarImageData,
                        initials: initials,
                        size: .xlarge
                    )

                    VStack(alignment: .leading, spacing: PDS.Space.xs) {
                        Text(displayName)
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(AppPalette.ink)

                        if !username.isEmpty {
                            Text("@\(username)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppPalette.navySoft)
                        }
                    }
                }

                HStack(spacing: 18) {
                    sidebarMetricInline(value: "\(session.followingCount)", label: "Following")
                    sidebarMetricInline(value: "\(currentFollowerCount)", label: "Followers")
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 56)
            .padding(.bottom, PDS.Space.xl)

            VStack(alignment: .leading, spacing: PDS.Space.xs) {
                StudentSidebarRow(
                    systemImage: "person.crop.circle",
                    title: "Profile"
                ) { onSelectProfile() }

                StudentSidebarRow(
                    systemImage: "sparkles.rectangle.stack",
                    title: "Pathivon Plus"
                ) { onSelectPlus() }

                StudentSidebarRow(
                    systemImage: "bookmark.square",
                    title: "History"
                ) { onSelectHistory() }

                StudentSidebarRow(
                    systemImage: "person.2",
                    title: "Creators you follow"
                ) { onSelectFollowedCreators() }

                StudentSidebarRow(
                    systemImage: "arrow.left.arrow.right",
                    title: "Compare paths"
                ) { onSelectCompare() }

                StudentSidebarRow(
                    systemImage: "list.bullet.rectangle",
                    title: "Review next-step plan"
                ) { onSelectPlan() }
            }
            .padding(.horizontal, PDS.Space.md)
            .padding(.top, 6)

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 0) {
                PDSDivider()
                    .padding(.horizontal, 18)

                VStack(spacing: PDS.Space.xxs) {
                    StudentSidebarCompactRow(title: "Settings and activity", systemImage: "gearshape") {
                        onSelectSettings()
                    }
                    StudentSidebarCompactRow(title: "Privacy", systemImage: "hand.raised") {
                        onSelectPrivacy()
                    }
                    StudentSidebarCompactRow(title: "Help Center", systemImage: "questionmark.circle") {
                        onSelectHelp()
                    }
                }
                .padding(.horizontal, PDS.Space.md)
                .padding(.top, 10)
                .padding(.bottom, PDS.Space.xxl)
            }
        }
        .frame(width: width)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(AppPalette.surfaceSolid)
        .ignoresSafeArea()
    }

    private var displayName: String {
        let preferred = session.profile.preferredName.trimmingCharacters(in: .whitespacesAndNewlines)
        return preferred.isEmpty ? session.profile.displayName : preferred
    }

    private var username: String {
        session.profile.username.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var initials: String {
        PDSAvatar.initials(from: displayName)
    }

    private var currentFollowerCount: Int {
        guard let authUserID = session.currentAuthUserID else { return 0 }
        return session.studentFollowerCount(for: authUserID.uuidString)
    }
}

private struct StudentSidebarRow: View {
    let systemImage: String
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: PDS.Space.md) {
                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(AppPalette.navy)
                    .frame(width: 24, height: 24)

                Text(title)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(AppPalette.ink)

                Spacer()
            }
            .padding(.horizontal, PDS.Space.md)
            .padding(.vertical, 15)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct StudentSidebarExpandableRow<Content: View>: View {
    let systemImage: String
    let title: String
    @Binding var isExpanded: Bool
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: systemImage)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(AppPalette.navy)
                        .frame(width: 24, height: 24)

                    Text(title)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(AppPalette.ink)

                    Spacer()

                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 15)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                VStack(alignment: .leading, spacing: 2) {
                    content
                }
                .padding(.leading, 36)
                .padding(.bottom, 10)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
}

private struct StudentSidebarSubrow: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 18)

                Text(title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)

                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct StudentSidebarCompactRow: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 20)

                Text(title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)

                Spacer()
            }
            .padding(.horizontal, PDS.Space.md)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

@ViewBuilder
private func sidebarMetricInline(value: String, label: String) -> some View {
    HStack(spacing: PDS.Space.xs) {
        Text(value)
            .font(.headline.weight(.semibold))
            .foregroundStyle(AppPalette.ink)
        Text(label)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
    }
}

private struct StudentSavedPostsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    @State private var selectedCreator: DashboardCreatorProfile?

    private var savedItems: [DashboardContentMatch] {
        let creatorsByID = Dictionary(uniqueKeysWithValues: session.dashboardCreators.map { ($0.id, $0) })
        return session.dashboardPosts
            .filter { session.isSavedContent($0) }
            .map { post in
                DashboardContentMatch(
                    post: post,
                    creator: post.creatorID.flatMap { creatorsByID[$0] },
                    relevanceReason: post.sourceLabel,
                    relevanceScore: 0
                )
            }
    }

    var body: some View {
        List {
            if savedItems.isEmpty {
                StudentSidebarEmptyState(
                    title: "No saved posts yet",
                    detail: "Saved market updates and trusted-voice posts will appear here."
                )
                .listRowBackground(Color.clear)
            } else {
                ForEach(savedItems) { item in
                    Button {
                        if let creator = item.creator {
                            selectedCreator = creator
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(item.post.title)
                                .font(AppTypography.bodyStrong)
                                .foregroundStyle(AppPalette.ink)
                                .fixedSize(horizontal: false, vertical: true)

                            Text(item.post.summary)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)

                            Text(item.creator?.displayName ?? item.post.sourceLabel)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppPalette.navySoft)
                        }
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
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
        .navigationDestination(item: $selectedCreator) { creator in
            PublicCreatorProfileView(session: session, creator: creator)
        }
    }
}

private struct StudentFollowedCreatorsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    @State private var entries: [FollowListEntry] = []
    @State private var selectedCreator: DashboardCreatorProfile?

    var body: some View {
        List {
            if entries.isEmpty {
                StudentSidebarEmptyState(
                    title: "No creators followed yet",
                    detail: "Trusted voices you follow will appear here."
                )
                .listRowBackground(Color.clear)
            } else {
                ForEach(entries) { entry in
                    Button {
                        selectedCreator = session.dashboardCreators.first {
                            $0.id == entry.creatorProfileID || $0.authUserID == entry.authUserID || $0.handle == entry.handle
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Circle()
                                .fill(AppPalette.navy.opacity(0.12))
                                .frame(width: 44, height: 44)
                                .overlay(
                                    Text(initials(for: entry.displayName))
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

                                if let handle = entry.handle, !handle.isEmpty {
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
                        }
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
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
            guard let authUserID = session.currentAuthUserID else { return }
            entries = await session.fetchFollowingList(for: authUserID).filter { $0.kind == .creator }
        }
        .navigationDestination(item: $selectedCreator) { creator in
            PublicCreatorProfileView(session: session, creator: creator)
        }
    }

    private func initials(for name: String) -> String {
        let pieces = name
            .split(whereSeparator: \.isWhitespace)
            .prefix(2)
            .map { $0.prefix(1).uppercased() }
        return pieces.isEmpty ? "C" : pieces.joined()
    }
}

private struct StudentPlusView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                Text("Pathivon Plus")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(AppPalette.ink)

                Text("Deeper evidence, more saved scenarios, richer comparisons, and stronger signal tracking across your path decisions.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(spacing: 0) {
                    plusFeatureRow(title: "Richer compare mode", detail: "Go deeper on tradeoffs between primary and alternate paths.")
                    Rectangle().fill(AppPalette.line).frame(height: 1).padding(.leading, 36)
                    plusFeatureRow(title: "Expanded saved history", detail: "Keep more scenarios, feed saves, and path snapshots in one place.")
                    Rectangle().fill(AppPalette.line).frame(height: 1).padding(.leading, 36)
                    plusFeatureRow(title: "Deeper evidence layer", detail: "See more structured rationale behind Pathivon recommendations.")
                }

                NavigationLink {
                    PaywallView()
                } label: {
                    Text("See plans")
                }
                .pdsButton(.primary)
                .padding(.top, 8)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 36)
        }
        .navigationBarBackButtonHidden()
        .enablesInteractivePopGesture()
        .directoryBackButton(color: AppPalette.ink) { dismiss() }
        .screenBackground()
    }
}

private struct StudentHelpCenterView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                Text("Help Center")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(AppPalette.ink)

                VStack(spacing: 0) {
                    plusFeatureRow(title: "Account and profile", detail: "Update school, username, preferred name, and public profile details from Settings and activity.")
                    Rectangle().fill(AppPalette.line).frame(height: 1).padding(.leading, 36)
                    plusFeatureRow(title: "Feed and follows", detail: "Follow trusted voices, save updates, and review your network from the left-side menu.")
                    Rectangle().fill(AppPalette.line).frame(height: 1).padding(.leading, 36)
                    plusFeatureRow(title: "Safety and policies", detail: "Open Privacy, Community Guidelines, and Terms from the sidebar or settings.")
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
    }
}

private struct StudentNotificationsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                Text("Notifications will surface creator replies, review updates, feed activity, and product alerts here.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                AppSurface {
                    VStack(alignment: .leading, spacing: 14) {
                        NotificationInfoRow(
                            title: "Creator activity",
                            subtitle: "Replies, reactions, reposts, and follows can be grouped into one stream."
                        )

                        Divider()

                        NotificationInfoRow(
                            title: "Path updates",
                            subtitle: "Important market updates and major recommendation changes can show up here."
                        )

                        Divider()

                        NotificationInfoRow(
                            title: "Account and review",
                            subtitle: "Creator applications, moderation decisions, and support responses can also live here."
                        )
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 100)
        }
        .screenBackground()
        .toolbar(.hidden, for: .navigationBar)
        .directoryBackButton {
            dismiss()
        }
        .enablesInteractivePopGesture()
    }
}

private struct NotificationInfoRow: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(AppTypography.bodyStrong)
                .foregroundStyle(AppPalette.ink)

            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 4)
    }
}

private struct StudentSidebarEmptyState: View {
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

private func plusFeatureRow(title: String, detail: String) -> some View {
    HStack(alignment: .top, spacing: 12) {
        Image(systemName: "sparkles")
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(AppPalette.navy)
            .frame(width: 24, height: 24)
            .padding(.top, 2)

        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(AppTypography.bodyStrong)
                .foregroundStyle(AppPalette.ink)

            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
    .padding(.vertical, 14)
}


// MARK: - Sidebar pan (directional, UIKit-backed)

/// Drives the sidebar with a UIKit pan recognizer.
///
/// SwiftUI's `DragGesture` cannot be made directional: `.highPriorityGesture`
/// claims vertical scrolls (breaking the feed) and `.simultaneousGesture` lets
/// inner horizontal scroll views (post media, hashtag rows) steal the swipe.
/// This recognizer only engages for the sidebar's open/close direction, yields
/// vertical drags to scroll views so the page scrolls from anywhere, and
/// preempts inner horizontal scroll views so a post picture does not move while
/// the drawer is pulled over. Touches are scoped to the root content so a
/// pushed detail screen's back-swipe is left untouched.
private struct SidebarPanInstaller: ViewModifier {
    let shouldEngage: () -> Bool
    let isSidebarOpen: () -> Bool
    let onChanged: (CGFloat) -> Void
    let onEnded: (CGFloat, CGFloat) -> Void

    func body(content: Content) -> some View {
        content.background(
            SidebarPanRepresentable(
                shouldEngage: shouldEngage,
                isSidebarOpen: isSidebarOpen,
                onChanged: onChanged,
                onEnded: onEnded
            )
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
        )
    }
}

private struct SidebarPanRepresentable: UIViewRepresentable {
    let shouldEngage: () -> Bool
    let isSidebarOpen: () -> Bool
    let onChanged: (CGFloat) -> Void
    let onEnded: (CGFloat, CGFloat) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            shouldEngage: shouldEngage,
            isSidebarOpen: isSidebarOpen,
            onChanged: onChanged,
            onEnded: onEnded
        )
    }

    func makeUIView(context: Context) -> SidebarPanAnchorView {
        let view = SidebarPanAnchorView()
        view.onMoveToWindow = { [weak view] in
            context.coordinator.install(anchor: view)
        }
        return view
    }

    func updateUIView(_ uiView: SidebarPanAnchorView, context: Context) {
        context.coordinator.shouldEngage = shouldEngage
        context.coordinator.isSidebarOpen = isSidebarOpen
        context.coordinator.onChanged = onChanged
        context.coordinator.onEnded = onEnded
        context.coordinator.install(anchor: uiView)
    }

    static func dismantleUIView(_ uiView: SidebarPanAnchorView, coordinator: Coordinator) {
        coordinator.uninstall()
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var shouldEngage: () -> Bool
        var isSidebarOpen: () -> Bool
        var onChanged: (CGFloat) -> Void
        var onEnded: (CGFloat, CGFloat) -> Void

        private weak var installedWindow: UIWindow?
        private var recognizer: DirectionalSidebarPanRecognizer?

        init(
            shouldEngage: @escaping () -> Bool,
            isSidebarOpen: @escaping () -> Bool,
            onChanged: @escaping (CGFloat) -> Void,
            onEnded: @escaping (CGFloat, CGFloat) -> Void
        ) {
            self.shouldEngage = shouldEngage
            self.isSidebarOpen = isSidebarOpen
            self.onChanged = onChanged
            self.onEnded = onEnded
        }

        func install(anchor: SidebarPanAnchorView?) {
            guard let window = anchor?.window else { return }
            guard installedWindow !== window else {
                recognizer?.anchorView = anchor
                return
            }
            uninstall()

            let recognizer = DirectionalSidebarPanRecognizer(target: self, action: #selector(handlePan(_:)))
            recognizer.delegate = self
            recognizer.anchorView = anchor
            recognizer.shouldEngage = { [weak self] in self?.shouldEngage() ?? false }
            recognizer.isSidebarOpen = { [weak self] in self?.isSidebarOpen() ?? false }
            window.addGestureRecognizer(recognizer)

            self.recognizer = recognizer
            self.installedWindow = window
        }

        func uninstall() {
            if let recognizer {
                recognizer.view?.removeGestureRecognizer(recognizer)
            }
            recognizer = nil
            installedWindow = nil
        }

        @objc func handlePan(_ gesture: DirectionalSidebarPanRecognizer) {
            guard let view = gesture.view else { return }
            switch gesture.state {
            case .began, .changed:
                onChanged(gesture.translation(in: view).x)
            case .ended, .cancelled, .failed:
                onEnded(gesture.translation(in: view).x, gesture.velocity(in: view).x)
            default:
                break
            }
        }

        // Run simultaneously with vertical scroll views so the feed scrolls
        // freely no matter where the finger starts (text, photos, empty space).
        // Block horizontal scroll views: we settle direction first, then either
        // we fail (photo strip scrolls) or we activate (sidebar opens, strip stays).
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool {
            if let scrollView = other.view as? UIScrollView {
                return !scrollView.alwaysBounceHorizontal
            }
            return true
        }

        // Horizontal scroll views must wait for our direction decision (8 pt).
        // After that: if we fail, they scroll; if we activate, sidebar wins.
        // Vertical scroll views never wait — they scroll the instant UIKit lets them.
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldBeRequiredToFailBy other: UIGestureRecognizer
        ) -> Bool {
            if let scrollView = other.view as? UIScrollView {
                return scrollView.alwaysBounceHorizontal
            }
            return false
        }
    }
}

private final class SidebarPanAnchorView: UIView {
    var onMoveToWindow: (() -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        onMoveToWindow?()
    }
}

private final class DirectionalSidebarPanRecognizer: UIPanGestureRecognizer {
    var shouldEngage: () -> Bool = { true }
    var isSidebarOpen: () -> Bool = { false }
    weak var anchorView: UIView?

    private var startLocation: CGPoint = .zero
    private var hasDecided = false
    private let decisionThreshold: CGFloat = 8

    override func reset() {
        super.reset()
        hasDecided = false
        startLocation = .zero
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        guard let touch = touches.first else { return }
        startLocation = touch.location(in: view)

        // Only act when interaction is allowed and the touch is on the root
        // content (not a pushed detail screen sitting on top of it).
        if !shouldEngage() || !isWithinRootContent(touch: touch, event: event) {
            state = .failed
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesMoved(touches, with: event)
        guard !hasDecided, let touch = touches.first else { return }

        let current = touch.location(in: view)
        let dx = current.x - startLocation.x
        let dy = current.y - startLocation.y

        guard abs(dx) + abs(dy) >= decisionThreshold else { return }
        hasDecided = true

        // Vertical movement belongs to the scroll views — let the page scroll.
        guard abs(dx) > abs(dy) else {
            state = .failed
            return
        }

        guard shouldEngage() else {
            state = .failed
            return
        }

        // Engage only in the direction that drives the drawer: open on a
        // rightward swipe, close on a leftward swipe. The opposite horizontal
        // direction is handed back to inner scroll views.
        if isSidebarOpen() {
            if dx > 0 { state = .failed }
        } else {
            if dx < 0 { state = .failed }
        }
    }

    private func isWithinRootContent(touch: UITouch, event: UIEvent?) -> Bool {
        guard let window = view as? UIWindow ?? view?.window,
              let root = rootContentView() else { return true }
        let point = touch.location(in: window)
        guard let hit = window.hitTest(point, with: event) else { return false }
        return hit === root || hit.isDescendant(of: root)
    }

    private func rootContentView() -> UIView? {
        var responder: UIResponder? = anchorView
        while let current = responder {
            if let viewController = current as? UIViewController {
                return viewController.view
            }
            responder = current.next
        }
        return nil
    }
}
