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
            if session.isAuthenticated {
                shouldPlayIntro = true
            }
            syncLaunchState()
            session.noteResolvedScreen(currentResolvedScreenName)
        }
        .onChange(of: session.isAuthenticated) { _, isAuthenticated in
            if isAuthenticated {
                shouldPlayIntro = true
                // A genuine sign-in/up transition (false -> true) is the arrival.
                shouldPlayWelcome = true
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
                    canStartAnimation: isAuthenticatedDestinationReadyForIntro,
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
            appLaunchState = .checkingSession
        } else if session.isAuthenticated && session.isResolvingRoute {
            appLaunchState = .preparingAuthenticatedHome
        } else if session.isAuthenticated && shouldPlayWelcome {
            appLaunchState = .showingWelcome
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

            if session.isAdminSession {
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
