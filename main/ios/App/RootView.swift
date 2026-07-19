import SwiftUI

private enum AppLaunchState {
    case checkingSession
    case unauthenticated
    case preparingAuthenticatedHome
    case showingWelcome
    case showingIntro
    case showingHome

    var resolvedScreenName: String {
        switch self {
        case .checkingSession:
            return "pathivonLoading"
        case .unauthenticated:
            return "login"
        case .preparingAuthenticatedHome:
            return "pathivonLoading"
        case .showingWelcome:
            return "pathivonWelcome"
        case .showingIntro:
            return "pathivonIntro"
        case .showingHome:
            return "authenticatedDestination"
        }
    }
}

struct RootView: View {
    @ObservedObject var session: AppSession
    @State private var appLaunchState: AppLaunchState = .checkingSession
    @State private var shouldPlayIntro = false
    // Onboarding remodel (P2): the arrival "Welcome" interstitial plays on a
    // real sign-in/up event this session, not on a cold-launch session restore.
    @State private var shouldPlayWelcome = false

    var body: some View {
        Group {
            #if DEBUG
            // Screenshot/demo hook (same convention as -PathivonDebugInitialTab):
            // short-circuits straight to the animation lab. Never ships: DEBUG-only.
            if ProcessInfo.processInfo.arguments.contains("-PathivonDebugAnimationLab") {
                PathivonAnimationLabView()
            } else if ProcessInfo.processInfo.arguments.contains("-PathivonDebugArrivalSequence") {
                // Onboarding remodel (P2) screenshot/video hook: plays the arrival
                // interstitial (checkmark → spinner → triangles fade → "Welcome")
                // headlessly. Never ships: DEBUG-only.
                WelcomeInterstitialView(isAccountReady: true)
            } else {
                launchStateView
            }
            #else
            launchStateView
            #endif
        }
        .task {
            // Founder fix №3 (2026-07-12): the line-assembly intro IS the
            // startup animation — it plays on every signed-in app open,
            // covering the session restore (no "Restoring your session"
            // spinner). Only the welcome ceremony is signup-exclusive.
            if session.hadPersistedAuthenticatedSession {
                shouldPlayIntro = true
            }
            syncLaunchState()
            session.noteResolvedScreen(currentResolvedScreenName)
        }
        .onChange(of: session.isAuthenticated) { _, isAuthenticated in
            if isAuthenticated {
                // Signup gets checkmark → "Welcome" → intro; log-in and
                // cold-launch restore get the intro alone ("the one that runs
                // when a user returns to the app").
                shouldPlayWelcome = session.didCreateAccountThisSession
                shouldPlayIntro = true
            } else {
                shouldPlayIntro = false
                shouldPlayWelcome = false
            }
            syncLaunchState()
            session.noteResolvedScreen(currentResolvedScreenName)
        }
        .onChange(of: session.isBootstrappingSession) { _, _ in
            syncLaunchState()
            session.noteResolvedScreen(currentResolvedScreenName)
        }
        .onChange(of: session.isResolvingRoute) { _, _ in
            syncLaunchState()
            session.noteResolvedScreen(currentResolvedScreenName)
        }
        .onChange(of: session.isOnboarded) { _, _ in
            syncLaunchState()
            session.noteResolvedScreen(currentResolvedScreenName)
        }
        .onChange(of: session.hasCompletedBaseAccount) { _, _ in
            syncLaunchState()
            session.noteResolvedScreen(currentResolvedScreenName)
        }
        .onChange(of: session.adminStatus != nil) { _, _ in
            syncLaunchState()
            session.noteResolvedScreen(currentResolvedScreenName)
        }
        .onChange(of: session.creatorApplication?.isVerifiedCreator == true) { _, _ in
            syncLaunchState()
            session.noteResolvedScreen(currentResolvedScreenName)
        }
    }

    @ViewBuilder
    private var launchStateView: some View {
        Group {
            switch appLaunchState {
            case .checkingSession:
                PathivonLoadingView(message: "Restoring your session")
            case .unauthenticated:
                LoginView(session: session)
            case .preparingAuthenticatedHome:
                PathivonLoadingView(message: "Preparing your dashboard")
            case .showingWelcome:
                WelcomeInterstitialView(
                    isAccountReady: !session.isResolvingRoute && !session.isBootstrappingSession,
                    onFinished: {
                        shouldPlayWelcome = false
                        syncLaunchState()
                    }
                )
            case .showingIntro:
                PathivonIntroTransitionView(
                    // Founder fix №4 (2026-07-12): with a cached session the
                    // intro starts the moment the app opens — no waiting on
                    // the session restore / profile fetch / feed load ("don't
                    // worry about loading the main page's content yet"). The
                    // assembly + iris runtime covers the restore; anything
                    // still loading pops in behind it. Interactive sign-in/up
                    // keeps the readiness gate (no cached page to show yet).
                    canStartAnimation: session.hadPersistedAuthenticatedSession || isAuthenticatedDestinationReadyForIntro,
                    destination: {
                        AuthenticatedDestinationView(session: session)
                    },
                    onFinished: {
                        shouldPlayIntro = false
                        syncLaunchState()
                    }
                )
            case .showingHome:
                AuthenticatedDestinationView(session: session)
            }
        }
    }

    private var currentResolvedScreenName: String {
        switch appLaunchState {
        case .showingHome:
            return session.debugResolvedScreenName
        default:
            return appLaunchState.resolvedScreenName
        }
    }

    private func syncLaunchState() {
        if session.isBootstrappingSession {
            // Cached authenticated session → straight into the line-assembly
            // intro (its cover hides the restore; no "Restoring your session"
            // spinner). If the async restore fails, bootstrap clears the hint
            // and this falls through to .unauthenticated on the next sync.
            if session.hadPersistedAuthenticatedSession {
                appLaunchState = shouldPlayIntro ? .showingIntro : .showingHome
            } else {
                appLaunchState = .checkingSession
            }
        } else if session.isAuthenticated && shouldPlayWelcome {
            // Welcome before the resolving check: the interstitial is designed
            // to *cover* the account load (isAccountReady waits on it).
            appLaunchState = .showingWelcome
        } else if session.isAuthenticated && session.isResolvingRoute && !session.hadPersistedAuthenticatedSession {
            appLaunchState = .preparingAuthenticatedHome
        } else if session.isAuthenticated && shouldPlayIntro {
            appLaunchState = .showingIntro
        } else if !session.isAuthenticated {
            appLaunchState = .unauthenticated
        } else {
            appLaunchState = .showingHome
        }
    }

    private var isAuthenticatedDestinationReadyForIntro: Bool {
        guard session.isAuthenticated, !session.isBootstrappingSession, !session.isResolvingRoute else {
            return false
        }

        if session.isAdminSession || session.isCreatorSession {
            return true
        }

        if !session.hasCompletedBaseAccount {
            return true
        }

        return session.hasLoadedDashboardFeed && !session.isLoadingDashboardFeed
    }
}

private struct AuthenticatedDestinationView: View {
    @ObservedObject var session: AppSession

    var body: some View {
        ZStack {
            AppBackdrop()

            if session.isAccountRestricted {
                AccountRestrictionView(session: session)
            } else if session.isAdminSession {
                AdminRootView(session: session)
            } else if session.isCreatorSession {
                CreatorRootView(session: session)
            } else if !session.hasCompletedBaseAccount {
                // Onboarding remodel (P1): the heavy OnboardingView + AccountSetupView
                // funnel no longer routes here. A base account (username + birthday)
                // is collected at signup, so this branch is a safety net for an
                // authenticated session whose base account is somehow incomplete
                // (e.g. a legacy profile missing a birthday). Plan §3.
                BaseAccountCompletionView(session: session)
            } else {
                MainTabView(session: session)
                    .modifier(FirstRunArrivalFlow(session: session))
            }
        }
        // D12: non-blocking cover, not a router state — presented on top of
        // whatever screen is current so it never gates onboarding/account
        // setup/home. Skipping or dismissing just closes it.
        .fullScreenCover(isPresented: $session.isPresentingEmailVerification) {
            EmailVerificationView(session: session)
        }
    }
}

private struct AccountRestrictionView: View {
    @ObservedObject var session: AppSession

    var body: some View {
        VStack(spacing: PDS.Space.lg) {
            Image(systemName: "lock.shield")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(AppPalette.navy)

            Text("Account access restricted")
                .font(PDS.TypeScale.screenTitle)
                .foregroundStyle(AppPalette.ink)

            Text(restrictionMessage)
                .font(PDS.TypeScale.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Button("Sign out") {
                Task { await session.signOut() }
            }
            .buttonStyle(.borderedProminent)
            .tint(AppPalette.navy)
        }
        .padding(PDS.Space.xxl)
        .frame(maxWidth: 420)
        .accessibilityElement(children: .contain)
    }

    private var restrictionMessage: String {
        if let expiry = session.accountModeration.restrictionExpiresAt {
            return "Access is unavailable until \(expiry.formatted(date: .abbreviated, time: .shortened))."
        }
        return "Access is unavailable for this account. Contact Pathivon support if you believe this is a mistake."
    }
}

struct RootView_Previews: PreviewProvider {
    static var previews: some View {
        RootView(session: AppSession())
    }
}

// MARK: - Admin (moderation shell — blueprint §3.15, restyled onto PDS 2026-07-05)
//
// Founder-only surface: pending creator posts, content reports, and creator
// access requests. Every review action, permission gate (canPublishCreatorPosts /
// canModerateReports / canReviewCreators), and action string ("approve" /
// "reject" / "resolve" / "dismiss") is behavior-identical to the legacy
// version; only the presentation moved onto PDS.

private enum AdminTab: Hashable {
    case posts
    case reports
    case creators

    var title: String {
        switch self {
        case .posts: return "Posts"
        case .reports: return "Reports"
        case .creators: return "Creators"
        }
    }

    var iconName: String {
        switch self {
        case .posts: return "doc.text.magnifyingglass"
        case .reports: return "flag"
        case .creators: return "person.badge.shield.checkmark"
        }
    }
}

/// PDSStatusBadge tone for admin queue status strings (report/request rows).
private func adminStatusTone(_ status: String) -> PDSStatusBadge.Tone {
    switch status.lowercased() {
    case "approved", "resolved":
        return .positive
    case "rejected":
        return .warning
    default:
        return .neutral
    }
}

private struct AdminRootView: View {
    @ObservedObject var session: AppSession
    @State private var selectedTab: AdminTab = .posts

    private var availableTabs: [AdminTab] {
        var tabs: [AdminTab] = []
        if session.canPublishCreatorPosts {
            tabs.append(.posts)
        }
        if session.canModerateReports {
            tabs.append(.reports)
        }
        if session.canReviewCreators {
            tabs.append(.creators)
        }
        return tabs
    }

    private var navItems: [PDSBottomNavItem<AdminTab>] {
        availableTabs.map { tab in
            PDSBottomNavItem(id: tab, systemImage: tab.iconName, accessibilityLabel: tab.title)
        }
    }

    private func normalizeSelection() {
        guard let firstTab = availableTabs.first else { return }
        if !availableTabs.contains(selectedTab) {
            selectedTab = firstTab
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            AppPalette.pageBackground
                .ignoresSafeArea()

            Group {
                switch selectedTab {
                case .posts:
                    if session.canPublishCreatorPosts {
                        NavigationStack {
                            AdminPendingPostsView(session: session)
                        }
                    }
                case .reports:
                    if session.canModerateReports {
                        NavigationStack {
                            AdminReportsView(session: session)
                        }
                    }
                case .creators:
                    if session.canReviewCreators {
                        NavigationStack {
                            AdminCreatorRequestsView(session: session)
                        }
                    }
                }
            }

            PDSBottomNavBar(items: navItems, selection: $selectedTab)
        }
        .task {
            normalizeSelection()
            await session.refreshAdminQueues()
        }
        .onAppear {
            normalizeSelection()
            #if DEBUG
            // Screenshot hook (same convention as -PathivonDebugInitialTab):
            // opens a specific admin tab directly. Never ships: DEBUG-only.
            switch UserDefaults.standard.string(forKey: "PathivonDebugAdminTab") {
            case "reports" where session.canModerateReports:
                selectedTab = .reports
            case "creators" where session.canReviewCreators:
                selectedTab = .creators
            default:
                break
            }
            #endif
        }
        .onChange(of: session.adminStatus) { _, _ in
            normalizeSelection()
        }
    }
}

private struct AdminPendingPostsView: View {
    @ObservedObject var session: AppSession

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                adminHeader(
                    eyebrow: session.adminStatus?.title ?? "Admin",
                    title: "Pending posts",
                    detail: "Review trusted-voice posts before they reach the student feed."
                )

                if session.pendingCreatorPosts.isEmpty {
                    PDSEmptyState(
                        title: "No pending creator posts",
                        message: "Creator submissions waiting for review will appear here.",
                        systemImage: "doc.text.magnifyingglass"
                    )
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(session.pendingCreatorPosts.enumerated()), id: \.element.id) { index, post in
                            NavigationLink {
                                AdminPendingPostDetailView(session: session, post: post)
                            } label: {
                                AdminPendingPostRow(post: post)
                            }
                            .buttonStyle(.plain)

                            if index < session.pendingCreatorPosts.count - 1 {
                                PDSDivider()
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, PDS.Space.lg)
            .padding(.bottom, PDS.Space.bottomChrome)
        }
        .toolbar(.hidden, for: .navigationBar)
        .screenBackground()
    }
}

private struct AdminReportsView: View {
    @ObservedObject var session: AppSession

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                adminHeader(
                    eyebrow: session.adminStatus?.title ?? "Admin",
                    title: "Reports",
                    detail: "Review reported trusted-voice posts and comments."
                )

                if session.contentReports.isEmpty {
                    PDSEmptyState(
                        title: "No reports in queue",
                        message: "Submitted reports will appear here once users flag content.",
                        systemImage: "flag"
                    )
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(session.contentReports.enumerated()), id: \.element.id) { index, report in
                            NavigationLink {
                                AdminReportDetailView(session: session, report: report)
                            } label: {
                                AdminReportRow(report: report)
                            }
                            .buttonStyle(.plain)

                            if index < session.contentReports.count - 1 {
                                PDSDivider()
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, PDS.Space.lg)
            .padding(.bottom, PDS.Space.bottomChrome)
        }
        .toolbar(.hidden, for: .navigationBar)
        .screenBackground()
    }
}

private struct AdminCreatorRequestsView: View {
    @ObservedObject var session: AppSession

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                adminHeader(
                    eyebrow: session.adminStatus?.title ?? "Admin",
                    title: "Creator requests",
                    detail: "Approve or reject non-student access before those users enter the creator surface."
                )

                if session.creatorAccessRequests.isEmpty {
                    PDSEmptyState(
                        title: "No creator requests",
                        message: "Access applications and review-ready creator requests will appear here.",
                        systemImage: "person.badge.shield.checkmark"
                    )
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(session.creatorAccessRequests.enumerated()), id: \.element.id) { index, request in
                            NavigationLink {
                                AdminCreatorRequestDetailView(session: session, request: request)
                            } label: {
                                AdminCreatorRequestRow(request: request)
                            }
                            .buttonStyle(.plain)

                            if index < session.creatorAccessRequests.count - 1 {
                                PDSDivider()
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, PDS.Space.lg)
            .padding(.bottom, PDS.Space.bottomChrome)
        }
        .toolbar(.hidden, for: .navigationBar)
        .screenBackground()
    }
}

private struct AdminPendingPostRow: View {
    let post: AdminPendingCreatorPost

    var body: some View {
        HStack(alignment: .top, spacing: PDS.Space.md) {
            VStack(alignment: .leading, spacing: PDS.Space.sm) {
                Text(post.title)
                    .font(PDS.TypeScale.bodyStrong)
                    .foregroundStyle(AppPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text("@\(post.creatorHandle) • \(post.creatorName)")
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(.secondary)

                Text(post.excerpt.isEmpty ? post.body : post.excerpt)
                    .font(PDS.TypeScale.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)

                if let sourceURL = post.sourceURL, !sourceURL.isEmpty {
                    Text(sourceURL)
                        .font(PDS.TypeScale.monoSmall)
                        .foregroundStyle(AppPalette.navy)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: PDS.Space.sm)

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.tertiary)
                .padding(.top, PDS.Space.xs)
        }
        .padding(.vertical, PDS.Space.lg)
        .contentShape(Rectangle())
    }
}

private struct AdminReportRow: View {
    let report: AdminContentReport

    var body: some View {
        HStack(alignment: .top, spacing: PDS.Space.md) {
            VStack(alignment: .leading, spacing: PDS.Space.sm) {
                HStack(alignment: .firstTextBaseline) {
                    Text(report.reason.capitalized)
                        .font(PDS.TypeScale.bodyStrong)
                        .foregroundStyle(AppPalette.ink)

                    Spacer(minLength: PDS.Space.sm)

                    PDSStatusBadge(label: report.status.capitalized, tone: adminStatusTone(report.status))
                }

                if let creatorPostTitle = report.creatorPostTitle, !creatorPostTitle.isEmpty {
                    Text("Post: \(creatorPostTitle)")
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let commentBody = report.commentBody, !commentBody.isEmpty {
                    Text("Comment: \(commentBody)")
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !report.notes.isEmpty {
                    Text(report.notes)
                        .font(PDS.TypeScale.label)
                        .foregroundStyle(.tertiary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.tertiary)
                .padding(.top, PDS.Space.xs)
        }
        .padding(.vertical, PDS.Space.lg)
        .contentShape(Rectangle())
    }
}

private struct AdminCreatorRequestRow: View {
    let request: AdminCreatorAccessRequest

    var body: some View {
        HStack(alignment: .top, spacing: PDS.Space.md) {
            VStack(alignment: .leading, spacing: PDS.Space.sm) {
                HStack(alignment: .firstTextBaseline) {
                    Text(request.displayName)
                        .font(PDS.TypeScale.bodyStrong)
                        .foregroundStyle(AppPalette.ink)

                    Spacer(minLength: PDS.Space.sm)

                    PDSStatusBadge(label: request.status.capitalized, tone: adminStatusTone(request.status))
                }

                Text("@\(request.requestedHandle) • \(request.applicantType.capitalized)")
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(.secondary)

                Text("\(request.roleTitle) • \(request.organization)")
                    .font(PDS.TypeScale.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(request.contactEmail)
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(.tertiary)
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.tertiary)
                .padding(.top, PDS.Space.xs)
        }
        .padding(.vertical, PDS.Space.lg)
        .contentShape(Rectangle())
    }
}

private struct AdminPendingPostDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    let post: AdminPendingCreatorPost
    @State private var moderationNotes = ""

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                adminHeader(
                    eyebrow: "Post review",
                    title: post.title,
                    detail: "@\(post.creatorHandle) • \(post.creatorName)"
                )

                VStack(alignment: .leading, spacing: PDS.Space.sm + 2) {
                    PDSSectionHeader(title: "Submission")

                    VStack(spacing: 0) {
                        adminDetailLine("Post type", value: post.postType.capitalized)
                        PDSDivider()
                        adminDetailLine("Created", value: adminDateString(post.createdAt))
                        if let sourceURL = post.sourceURL, !sourceURL.isEmpty {
                            PDSDivider()
                            adminDetailLine("Source", value: sourceURL)
                        }
                        if let linkedStudyTitle = post.linkedStudyTitle, !linkedStudyTitle.isEmpty {
                            PDSDivider()
                            adminDetailLine("Study", value: linkedStudyTitle)
                        }
                        if let linkedStudyURL = post.linkedStudyURL, !linkedStudyURL.isEmpty {
                            PDSDivider()
                            adminDetailLine("Study link", value: linkedStudyURL)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: PDS.Space.md) {
                    PDSSectionHeader(title: "Excerpt")
                    adminBodyText(post.excerpt.isEmpty ? "No excerpt provided." : post.excerpt)
                }

                VStack(alignment: .leading, spacing: PDS.Space.md) {
                    PDSSectionHeader(title: "Body")
                    adminBodyText(post.body)
                }

                creatorFormEditor(
                    "Reviewer note",
                    text: $moderationNotes,
                    prompt: "Optional context for approval or rejection."
                )

                HStack(spacing: PDS.Space.sm + 2) {
                    Button("Approve") {
                        Task {
                            await session.reviewCreatorPost(post, action: "approve", moderationNotes: moderationNotes)
                            dismiss()
                        }
                    }
                    .pdsButton(.primary, fullWidth: false)

                    Button("Reject") {
                        Task {
                            await session.reviewCreatorPost(post, action: "reject", moderationNotes: moderationNotes)
                            dismiss()
                        }
                    }
                    .pdsButton(.destructive, fullWidth: false)
                }
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, PDS.Space.lg)
            .padding(.bottom, PDS.Space.xxxl + PDS.Space.xs)
        }
        .toolbar(.hidden, for: .navigationBar)
        .screenBackground()
    }
}

private struct AdminReportDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    let report: AdminContentReport

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                VStack(alignment: .leading, spacing: PDS.Space.sm) {
                    adminHeader(
                        eyebrow: "Report review",
                        title: report.reason.capitalized,
                        detail: "Submitted \(adminDateString(report.reportedAt))"
                    )

                    PDSStatusBadge(label: report.status.capitalized, tone: adminStatusTone(report.status))
                }

                VStack(alignment: .leading, spacing: PDS.Space.md) {
                    PDSSectionHeader(title: "Reporter note")
                    adminBodyText(report.notes.isEmpty ? "No additional reporter note was provided." : report.notes)
                }

                if let creatorPostTitle = report.creatorPostTitle, !creatorPostTitle.isEmpty {
                    VStack(alignment: .leading, spacing: PDS.Space.md) {
                        PDSSectionHeader(title: "Reported post")
                        Text(creatorPostTitle)
                            .font(PDS.TypeScale.bodyStrong)
                            .foregroundStyle(AppPalette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        if let creatorPostBody = report.creatorPostBody, !creatorPostBody.isEmpty {
                            adminBodyText(creatorPostBody)
                        }
                    }
                }

                if let commentBody = report.commentBody, !commentBody.isEmpty {
                    VStack(alignment: .leading, spacing: PDS.Space.md) {
                        PDSSectionHeader(title: "Reported comment")
                        adminBodyText(commentBody)
                    }
                }

                HStack(spacing: PDS.Space.sm + 2) {
                    Button("Resolve") {
                        Task {
                            await session.reviewContentReport(report, action: "resolve")
                            dismiss()
                        }
                    }
                    .pdsButton(.primary, fullWidth: false)

                    Button("Dismiss") {
                        Task {
                            await session.reviewContentReport(report, action: "dismiss")
                            dismiss()
                        }
                    }
                    .pdsButton(.secondary, fullWidth: false)
                }
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, PDS.Space.lg)
            .padding(.bottom, PDS.Space.xxxl + PDS.Space.xs)
        }
        .toolbar(.hidden, for: .navigationBar)
        .screenBackground()
    }
}

private struct AdminCreatorRequestDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    let request: AdminCreatorAccessRequest
    @State private var reviewerNotes = ""

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                VStack(alignment: .leading, spacing: PDS.Space.sm) {
                    adminHeader(
                        eyebrow: "Creator review",
                        title: request.displayName,
                        detail: "@\(request.requestedHandle) • \(request.applicantType.capitalized)"
                    )

                    PDSStatusBadge(label: request.status.capitalized, tone: adminStatusTone(request.status))
                }

                VStack(alignment: .leading, spacing: PDS.Space.sm + 2) {
                    PDSSectionHeader(title: "Applicant")

                    VStack(spacing: 0) {
                        adminDetailLine("Email", value: request.contactEmail)
                        PDSDivider()
                        adminDetailLine("Role", value: request.roleTitle)
                        PDSDivider()
                        adminDetailLine("Organization", value: request.organization)
                        PDSDivider()
                        adminDetailLine("Submitted", value: adminDateString(request.createdAt))
                        if let websiteURL = request.websiteURL, !websiteURL.isEmpty {
                            PDSDivider()
                            adminDetailLine("Website", value: websiteURL)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: PDS.Space.md) {
                    PDSSectionHeader(title: "Application bio")
                    adminBodyText(request.applicationBio)
                }

                VStack(alignment: .leading, spacing: PDS.Space.md) {
                    PDSSectionHeader(title: "Credential summary")
                    adminBodyText(request.credentialSummary)
                }

                if !request.evidenceLinks.isEmpty {
                    VStack(alignment: .leading, spacing: PDS.Space.md) {
                        PDSSectionHeader(title: "Evidence links")
                        VStack(alignment: .leading, spacing: PDS.Space.sm) {
                            ForEach(request.evidenceLinks, id: \.self) { link in
                                Text(link)
                                    .font(PDS.TypeScale.monoSmall)
                                    .foregroundStyle(AppPalette.navy)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }

                creatorFormEditor(
                    "Reviewer note",
                    text: $reviewerNotes,
                    prompt: "Optional context for approval, rejection, or revision."
                )

                HStack(spacing: PDS.Space.sm + 2) {
                    Button("Approve") {
                        Task {
                            await session.reviewCreatorAccessRequest(request, action: "approve", reviewerNotes: reviewerNotes)
                            dismiss()
                        }
                    }
                    .pdsButton(.primary, fullWidth: false)

                    Button("Reject") {
                        Task {
                            await session.reviewCreatorAccessRequest(request, action: "reject", reviewerNotes: reviewerNotes)
                            dismiss()
                        }
                    }
                    .pdsButton(.destructive, fullWidth: false)
                }
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, PDS.Space.lg)
            .padding(.bottom, PDS.Space.xxxl + PDS.Space.xs)
        }
        .toolbar(.hidden, for: .navigationBar)
        .screenBackground()
    }
}

@ViewBuilder
private func adminHeader(eyebrow: String, title: String, detail: String) -> some View {
    VStack(alignment: .leading, spacing: PDS.Space.sm) {
        Text(eyebrow.uppercased())
            .font(PDS.TypeScale.label)
            .tracking(PDS.TypeScale.eyebrowTracking)
            .foregroundStyle(.secondary)

        Text(title)
            .font(PDS.TypeScale.screenTitle)
            .foregroundStyle(AppPalette.ink)
            .fixedSize(horizontal: false, vertical: true)

        Text(detail)
            .font(PDS.TypeScale.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

@ViewBuilder
private func adminDetailLine(_ title: String, value: String) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: PDS.Space.md) {
        Text(title)
            .font(PDS.TypeScale.label)
            .foregroundStyle(.secondary)
            .frame(width: 84, alignment: .leading)

        Text(value)
            .font(PDS.TypeScale.callout)
            .foregroundStyle(AppPalette.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
    .padding(.vertical, PDS.Space.sm + 2)
}

@ViewBuilder
private func adminBodyText(_ value: String) -> some View {
    Text(value)
        .font(PDS.TypeScale.body)
        .foregroundStyle(AppPalette.ink)
        .fixedSize(horizontal: false, vertical: true)
}

private func adminDateString(_ date: Date?) -> String {
    guard let date else { return "Unknown" }
    return date.formatted(date: .abbreviated, time: .shortened)
}

// MARK: - First-run arrival flow (onboarding remodel P3/P4)
//
// After the arrival animation lands the user on the feed, run — once, flag-gated
// — a minimal button tour, then the optional "3 Quick questions" feed
// optimization. Honest by construction: the tour is skippable, the questions
// are genuinely optional (a persistent Skip, dismiss-to-partial, zero visible
// penalty), and nothing here gates feed access. Suppressed under the DEBUG
// screenshot hooks so existing auto-login flows are undisturbed; DEBUG hooks
// -PathivonDebugFirstRunTour / -PathivonDebugFeedOptimization force each surface
// for headless capture.

private struct FirstRunArrivalFlow: ViewModifier {
    @ObservedObject var session: AppSession
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showTour = false
    @State private var showOptimization = false
    @State private var didEvaluate = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if showTour {
                    FirstRunTourOverlay {
                        session.markFirstRunTourSeen()
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                            showTour = false
                        }
                        if !session.hasSeenFeedOptimization {
                            showOptimization = true
                        }
                    }
                    .transition(.opacity)
                }
            }
            .sheet(isPresented: $showOptimization) {
                FeedOptimizationSheet(session: session) {
                    showOptimization = false
                }
            }
            .task { evaluateArrivalFlow() }
    }

    private func evaluateArrivalFlow() {
        guard !didEvaluate else { return }
        didEvaluate = true
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-PathivonDebugFirstRunTour") {
            showTour = true
            return
        }
        if args.contains("-PathivonDebugFeedOptimization") {
            showOptimization = true
            return
        }
        if isDebugScreenshotLaunch {
            return
        }
        #endif
        if !session.hasSeenFirstRunTour {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                showTour = true
            }
        } else if !session.hasSeenFeedOptimization {
            showOptimization = true
        }
    }

    #if DEBUG
    private var isDebugScreenshotLaunch: Bool {
        let args = ProcessInfo.processInfo.arguments
        return args.contains("-PathivonDebugAutoLogin")
            || UserDefaults.standard.string(forKey: "PathivonDebugInitialTab") != nil
            || UserDefaults.standard.string(forKey: "PathivonDebugInitialDestination") != nil
    }
    #endif
}

private struct FirstRunTourStep: Identifiable {
    let id = UUID()
    let systemImage: String
    let title: String
    let detail: String
}

/// Minimal first-run tour (founder: "most people know how to use a scrolling
/// app" — keep it light). A calm stepped card over a dimmed backdrop naming the
/// main surfaces. Skippable; reduced-motion collapses the step transition.
private struct FirstRunTourOverlay: View {
    let onFinish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0

    private let steps: [FirstRunTourStep] = [
        FirstRunTourStep(systemImage: "house", title: "Your feed", detail: "Education and career insights are ready the moment you arrive — just scroll."),
        FirstRunTourStep(systemImage: "globe.americas", title: "Explore", detail: "Browse topics and trusted voices, and curate what shows up for you."),
        FirstRunTourStep(systemImage: "point.bottomleft.forward.to.point.topright.scurvepath", title: "Path Finder", detail: "When you're ready, model a stay, switch, or add-a-path decision with your own details."),
        FirstRunTourStep(systemImage: "line.3.horizontal", title: "You", detail: "Your profile, saved items, and settings live in the menu.")
    ]

    private var isLastStep: Bool { index >= steps.count - 1 }

    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()

            VStack(spacing: PDS.Space.xl) {
                Spacer()

                VStack(spacing: PDS.Space.lg) {
                    Image(systemName: steps[index].systemImage)
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(AppPalette.navy)
                        .frame(height: 44)

                    Text(steps[index].title)
                        .font(PDS.TypeScale.sectionTitle)
                        .foregroundStyle(AppPalette.ink)

                    Text(steps[index].detail)
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: PDS.Space.sm) {
                        ForEach(steps.indices, id: \.self) { dot in
                            Circle()
                                .fill(dot == index ? AppPalette.navy : AppPalette.line)
                                .frame(width: 7, height: 7)
                        }
                    }
                    .padding(.top, PDS.Space.xs)

                    VStack(spacing: PDS.Space.sm) {
                        Button(isLastStep ? "Start exploring" : "Next") {
                            if isLastStep {
                                onFinish()
                            } else {
                                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                                    index += 1
                                }
                            }
                        }
                        .pdsButton(.primary)

                        Button("Skip") {
                            onFinish()
                        }
                        .pdsButton(.ghost, fullWidth: false)
                    }
                    .padding(.top, PDS.Space.sm)
                }
                .padding(PDS.Space.xl)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: PDS.Radius.lg, style: .continuous)
                        .fill(AppPalette.surfaceRaised)
                )
                .padding(.horizontal, PDS.Space.screenH)

                Spacer()
            }
        }
        .accessibilityAddTraits(.isModal)
    }
}

/// The optional feed-optimization sheet — "3 Quick questions to optimize your
/// experience" (D3 taxonomy: interests · stage · goals). Genuinely skippable at
/// every point; a partial selection persists on dismissal, a fully-empty one is
/// discarded (see AppSession.completeFeedOptimization). No dark patterns — the
/// only framing is benefit-to-the-user.
private struct FeedOptimizationSheet: View {
    @ObservedObject var session: AppSession
    let onClose: () -> Void

    @State private var clusters: Set<FeedInterestCluster> = []
    @State private var stage: FeedInterestStage?
    @State private var goals: Set<FeedInterestGoal> = []
    @State private var didCommit = false

    private var currentSeed: FeedInterestSeed {
        FeedInterestSeed(
            clusters: FeedInterestCluster.allCases.filter { clusters.contains($0) },
            stage: stage,
            goals: FeedInterestGoal.allCases.filter { goals.contains($0) }
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                    VStack(alignment: .leading, spacing: PDS.Space.sm) {
                        Text("3 Quick questions to optimize your experience")
                            .font(PDS.TypeScale.screenTitle)
                            .foregroundStyle(AppPalette.ink)
                            .fixedSize(horizontal: false, vertical: true)

                        Text("Optional — it only tunes your feed. You can skip and change this anytime.")
                            .font(PDS.TypeScale.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    question(title: "What are you curious about?", subtitle: "Pick any that fit.") {
                        chipFlow(FeedInterestCluster.allCases, isSelected: { clusters.contains($0) }) { cluster in
                            toggle(cluster, in: &clusters)
                        } label: { $0.title }
                    }

                    question(title: "Where are you right now?", subtitle: "Choose one.") {
                        chipFlow(FeedInterestStage.allCases, isSelected: { stage == $0 }) { picked in
                            stage = (stage == picked) ? nil : picked
                        } label: { $0.title }
                    }

                    question(title: "What do you want out of Pathivon?", subtitle: "Pick any that fit.") {
                        chipFlow(FeedInterestGoal.allCases, isSelected: { goals.contains($0) }) { goal in
                            toggle(goal, in: &goals)
                        } label: { $0.title }
                    }

                    VStack(spacing: PDS.Space.sm) {
                        Button("Optimize my feed") {
                            commit()
                            onClose()
                        }
                        .pdsButton(.primary)

                        Button("Skip for now") {
                            commit()
                            onClose()
                        }
                        .pdsButton(.ghost, fullWidth: false)
                    }
                }
                .padding(.horizontal, PDS.Space.screenH)
                .padding(.top, PDS.Space.xl)
                .padding(.bottom, PDS.Space.xxxl)
            }
            .screenBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
        }
        // Dismiss-by-swipe still records the (possibly partial) seed so the
        // sheet doesn't re-appear next launch.
        .onDisappear { commit() }
    }

    private func commit() {
        guard !didCommit else { return }
        didCommit = true
        session.completeFeedOptimization(seed: currentSeed)
    }

    private func toggle<T: Hashable>(_ value: T, in set: inout Set<T>) {
        if set.contains(value) { set.remove(value) } else { set.insert(value) }
    }

    @ViewBuilder
    private func question<Content: View>(
        title: String,
        subtitle: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            VStack(alignment: .leading, spacing: PDS.Space.xs) {
                Text(title)
                    .font(PDS.TypeScale.bodyStrong)
                    .foregroundStyle(AppPalette.ink)
                Text(subtitle)
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(.secondary)
            }
            content()
        }
    }

    private func chipFlow<T: Identifiable>(
        _ items: [T],
        isSelected: @escaping (T) -> Bool,
        onTap: @escaping (T) -> Void,
        label: @escaping (T) -> String
    ) -> some View {
        FlowLayout(spacing: PDS.Space.sm) {
            ForEach(items) { item in
                let selected = isSelected(item)
                Button {
                    onTap(item)
                } label: {
                    Text(label(item))
                        .font(PDS.TypeScale.label)
                        .foregroundStyle(selected ? AppPalette.pageBackground : AppPalette.ink)
                        .padding(.horizontal, PDS.Space.md)
                        .padding(.vertical, PDS.Space.sm)
                        .background(
                            Capsule(style: .continuous)
                                .fill(selected ? AppPalette.navy : AppPalette.surfaceRaised)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(selected ? Color.clear : AppPalette.line, lineWidth: PDS.Border.hairline)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? [.isSelected, .isButton] : [.isButton])
            }
        }
    }
}

/// Minimal wrapping flow layout for the interest chips.
private struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var rows: [[CGSize]] = [[]]
        var currentRowWidth: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentRowWidth + size.width > maxWidth, !rows[rows.count - 1].isEmpty {
                rows.append([])
                currentRowWidth = 0
            }
            rows[rows.count - 1].append(size)
            currentRowWidth += size.width + spacing
        }
        let height = rows.reduce(0) { partial, row in
            partial + (row.map(\.height).max() ?? 0) + spacing
        }
        return CGSize(width: maxWidth == .infinity ? currentRowWidth : maxWidth, height: max(0, height - spacing))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxWidth = bounds.width
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.minX + maxWidth, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
