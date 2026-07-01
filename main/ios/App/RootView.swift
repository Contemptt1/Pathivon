import PhotosUI
import SwiftUI

private enum AppLaunchState {
    case checkingSession
    case unauthenticated
    case preparingAuthenticatedHome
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

    var body: some View {
        Group {
            switch appLaunchState {
            case .checkingSession:
                PathivonLoadingView(message: "Restoring your session")
            case .unauthenticated:
                LoginView(session: session)
            case .preparingAuthenticatedHome:
                PathivonLoadingView(message: "Preparing your dashboard")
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
            } else {
                shouldPlayIntro = false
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
        .onChange(of: session.profile.hasCompletedAccountSetup) { _, _ in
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

        if !session.isOnboarded || !session.profile.hasCompletedAccountSetup {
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
            } else if !session.isOnboarded {
                OnboardingView(session: session)
            } else if !session.profile.hasCompletedAccountSetup {
                AccountSetupView(session: session)
            } else {
                MainTabView(session: session)
            }
        }
    }
}

struct RootView_Previews: PreviewProvider {
    static var previews: some View {
        RootView(session: AppSession())
    }
}

private struct AccountSetupView: View {
    private enum Field: Hashable {
        case username
        case preferredName
    }

    @ObservedObject var session: AppSession
    @State private var username: String
    @State private var preferredName: String
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var avatarImageData: Data?
    @State private var isGeneratingUsername = false
    @State private var isSubmitting = false
    @State private var moderationMessage: String?
    @FocusState private var focusedField: Field?

    init(session: AppSession) {
        self.session = session
        _username = State(initialValue: session.profile.username)
        _preferredName = State(
            initialValue: session.profile.preferredName.isEmpty ? session.profile.firstName : session.profile.preferredName
        )
        _avatarImageData = State(initialValue: session.profile.avatarImageData)
    }

    private var canContinue: Bool {
        !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !preferredName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var usernamePreview: String {
        let trimmed = username.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "yourname" : trimmed
    }

    var body: some View {
        let avatarUIImage = avatarImageData.flatMap(UIImage.init(data:))
        let hasAvatarImage = avatarImageData != nil

        ScrollView {
            VStack(spacing: 18) {
                Spacer(minLength: 24)

                AppSurface {
                    VStack(alignment: .leading, spacing: 18) {
                        SectionEyebrow(text: "Account")
                        Text("Create your account")
                            .font(AppTypography.screenTitle)
                        Text("Set the basics other users and future recommendations will recognize.")
                            .foregroundStyle(.secondary)

                        HStack {
                            Spacer()
                            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                VStack(spacing: 10) {
                                    ZStack {
                                        if let avatarUIImage {
                                            Image(uiImage: avatarUIImage)
                                                .resizable()
                                                .scaledToFill()
                                        } else {
                                            Circle()
                                                .fill(AppPalette.surfaceRaised)
                                                .overlay(
                                                    Image(systemName: "camera.fill")
                                                        .font(.system(size: 22, weight: .medium))
                                                        .foregroundStyle(.secondary)
                                                )
                                        }
                                    }
                                    .frame(width: 108, height: 108)
                                    .clipShape(Circle())
                                    .overlay(
                                        Circle()
                                            .stroke(AppPalette.line, lineWidth: 1)
                                    )

                                    Text(hasAvatarImage ? "Change profile photo" : "Add profile photo")
                                        .font(AppTypography.label)
                                        .foregroundStyle(AppPalette.navy)
                                }
                            }
                            Spacer()
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            SectionEyebrow(text: "Username")
                            TextField("Username", text: Binding(
                                get: { username },
                                set: { username = AppSession.normalizedUsername(from: $0) }
                            ))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .appFieldStyle()
                            .focused($focusedField, equals: .username)

                            HStack {
                                Text("@\(usernamePreview)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)

                                Spacer()

                                if isGeneratingUsername {
                                    ProgressView()
                                        .scaleEffect(0.8)
                                        .tint(AppPalette.navy)
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            SectionEyebrow(text: "Preferred Name")
                            TextField("Preferred name", text: $preferredName)
                                .textInputAutocapitalization(.words)
                                .appFieldStyle()
                                .focused($focusedField, equals: .preferredName)

                            Text("This is the name Pathivon will show across the app.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Button(isSubmitting ? "Saving..." : "Continue to dashboard") {
                            focusedField = nil
                            moderationMessage = nil
                            if let blockedField = AccountModeration.firstBlockedField(
                                username: username,
                                preferredName: preferredName,
                                firstName: session.profile.firstName,
                                lastName: session.profile.lastName,
                                middleInitial: session.profile.middleInitial
                            ) {
                                moderationMessage = "Remove inappropriate language from the \(blockedField) before continuing."
                                return
                            }
                            isSubmitting = true
                            Task {
                                await session.completeAccountSetup(
                                    username: username,
                                    preferredName: preferredName,
                                    avatarImageData: avatarImageData
                                )
                                isSubmitting = false
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(AppPalette.navy)
                        .disabled(!canContinue || isSubmitting || session.isPersistingProfile)

                        if let syncStatusMessage = session.syncStatusMessage,
                           syncStatusMessage.localizedCaseInsensitiveContains("failed") {
                            Text(syncStatusMessage)
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }

                        if let moderationMessage {
                            Text(moderationMessage)
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                }

                Spacer(minLength: 20)
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .contentShape(Rectangle())
        .onTapGesture {
            focusedField = nil
        }
        .task(id: selectedPhotoItem) {
            guard let selectedPhotoItem else {
                return
            }

            if let data = try? await selectedPhotoItem.loadTransferable(type: Data.self) {
                avatarImageData = data
            }
        }
        .task {
            if preferredName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                preferredName = session.profile.firstName
            }

            if username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                await populateSuggestedUsername()
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    focusedField = nil
                }
            }
        }
    }

    private func populateSuggestedUsername() async {
        isGeneratingUsername = true
        defer { isGeneratingUsername = false }
        username = await session.suggestedUsernameForCurrentProfile()
    }
}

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

    private func normalizeSelection() {
        guard let firstTab = availableTabs.first else { return }
        if !availableTabs.contains(selectedTab) {
            selectedTab = firstTab
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            AppPalette.authHeroNavy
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

            AdminBottomNavigationBar(selectedTab: $selectedTab, tabs: availableTabs)
        }
        .task {
            normalizeSelection()
            await session.refreshAdminQueues()
        }
        .onAppear {
            normalizeSelection()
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
            VStack(alignment: .leading, spacing: 20) {
                adminHeader(
                    eyebrow: session.adminStatus?.title.uppercased() ?? "ADMIN",
                    title: "Pending posts",
                    detail: "Review trusted-voice posts before they reach the student feed."
                )

                if session.pendingCreatorPosts.isEmpty {
                    adminEmptyState(
                        title: "No pending creator posts",
                        detail: "Creator submissions waiting for review will appear here."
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
                                adminDivider()
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 108)
        }
        .toolbar(.hidden, for: .navigationBar)
        .background(AppPalette.authHeroNavy.ignoresSafeArea())
    }
}

private struct AdminReportsView: View {
    @ObservedObject var session: AppSession

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                adminHeader(
                    eyebrow: session.adminStatus?.title.uppercased() ?? "ADMIN",
                    title: "Reports",
                    detail: "Review reported trusted-voice posts and comments."
                )

                if session.contentReports.isEmpty {
                    adminEmptyState(
                        title: "No reports in queue",
                        detail: "Submitted reports will appear here once users flag content."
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
                                adminDivider()
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 108)
        }
        .toolbar(.hidden, for: .navigationBar)
        .background(AppPalette.authHeroNavy.ignoresSafeArea())
    }
}

private struct AdminCreatorRequestsView: View {
    @ObservedObject var session: AppSession

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                adminHeader(
                    eyebrow: session.adminStatus?.title.uppercased() ?? "ADMIN",
                    title: "Creator requests",
                    detail: "Approve or reject non-student access before those users enter the creator surface."
                )

                if session.creatorAccessRequests.isEmpty {
                    adminEmptyState(
                        title: "No creator requests",
                        detail: "Access applications and review-ready creator requests will appear here."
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
                                adminDivider()
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 108)
        }
        .toolbar(.hidden, for: .navigationBar)
        .background(AppPalette.authHeroNavy.ignoresSafeArea())
    }
}

private struct AdminPendingPostRow: View {
    let post: AdminPendingCreatorPost

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(post.title)
                .font(AppTypography.bodyStrong)
                .foregroundStyle(.white)

            Text("@\(post.creatorHandle) • \(post.creatorName)")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.72))

            Text(post.excerpt.isEmpty ? post.body : post.excerpt)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.78))
                .fixedSize(horizontal: false, vertical: true)

            if let sourceURL = post.sourceURL, !sourceURL.isEmpty {
                Text(sourceURL)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.58))
                    .lineLimit(1)
            }

            Text("Open review")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.62))
        }
        .padding(.vertical, 16)
    }
}

private struct AdminReportRow: View {
    let report: AdminContentReport

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(report.reason.capitalized)
                .font(AppTypography.bodyStrong)
                .foregroundStyle(.white)

            if let creatorPostTitle = report.creatorPostTitle, !creatorPostTitle.isEmpty {
                Text("Post: \(creatorPostTitle)")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.78))
            }

            if let commentBody = report.commentBody, !commentBody.isEmpty {
                Text("Comment: \(commentBody)")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.78))
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !report.notes.isEmpty {
                Text(report.notes)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.62))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(report.status.capitalized)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.56))

            Text("Open review")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.62))
        }
        .padding(.vertical, 16)
    }
}

private struct AdminCreatorRequestRow: View {
    let request: AdminCreatorAccessRequest

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(request.displayName)
                .font(AppTypography.bodyStrong)
                .foregroundStyle(.white)

            Text("@\(request.requestedHandle) • \(request.applicantType.capitalized)")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.72))

            Text("\(request.roleTitle) • \(request.organization)")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.78))
                .fixedSize(horizontal: false, vertical: true)

            Text(request.contactEmail)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.58))

            Text(request.status.capitalized)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.56))

            Text("Open review")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.62))
        }
        .padding(.vertical, 16)
    }
}

private struct AdminPendingPostDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    let post: AdminPendingCreatorPost
    @State private var moderationNotes = ""

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                adminHeader(
                    eyebrow: "POST REVIEW",
                    title: post.title,
                    detail: "@\(post.creatorHandle) • \(post.creatorName)"
                )

                adminDetailCard(title: "Submission") {
                    adminDetailLine("Post type", value: post.postType.capitalized)
                    adminDetailLine("Created", value: adminDateString(post.createdAt))
                    if let sourceURL = post.sourceURL, !sourceURL.isEmpty {
                        adminDetailLine("Source", value: sourceURL)
                    }
                    if let linkedStudyTitle = post.linkedStudyTitle, !linkedStudyTitle.isEmpty {
                        adminDetailLine("Study", value: linkedStudyTitle)
                    }
                    if let linkedStudyURL = post.linkedStudyURL, !linkedStudyURL.isEmpty {
                        adminDetailLine("Study link", value: linkedStudyURL)
                    }
                }

                adminDetailCard(title: "Excerpt") {
                    adminBodyText(post.excerpt.isEmpty ? "No excerpt provided." : post.excerpt)
                }

                adminDetailCard(title: "Body") {
                    adminBodyText(post.body)
                }

                adminDetailCard(title: "Reviewer note") {
                    adminNotesEditor(text: $moderationNotes, prompt: "Optional context for approval or rejection.")
                }

                HStack(spacing: 10) {
                    adminActionButton(title: "Approve", tint: AppPalette.navy) {
                        Task {
                            await session.reviewCreatorPost(post, action: "approve", moderationNotes: moderationNotes)
                            dismiss()
                        }
                    }

                    adminActionButton(title: "Reject", tint: Color.red.opacity(0.85)) {
                        Task {
                            await session.reviewCreatorPost(post, action: "reject", moderationNotes: moderationNotes)
                            dismiss()
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 36)
        }
        .toolbar(.hidden, for: .navigationBar)
        .background(AppPalette.authHeroNavy.ignoresSafeArea())
    }
}

private struct AdminReportDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    let report: AdminContentReport

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                adminHeader(
                    eyebrow: "REPORT REVIEW",
                    title: report.reason.capitalized,
                    detail: "Status: \(report.status.capitalized)"
                )

                adminDetailCard(title: "Report") {
                    adminDetailLine("Submitted", value: adminDateString(report.reportedAt))
                    if !report.notes.isEmpty {
                        adminBodyText(report.notes)
                    } else {
                        adminBodyText("No additional reporter note was provided.")
                    }
                }

                if let creatorPostTitle = report.creatorPostTitle, !creatorPostTitle.isEmpty {
                    adminDetailCard(title: "Reported post") {
                        Text(creatorPostTitle)
                            .font(AppTypography.bodyStrong)
                            .foregroundStyle(.white)
                        if let creatorPostBody = report.creatorPostBody, !creatorPostBody.isEmpty {
                            adminBodyText(creatorPostBody)
                        }
                    }
                }

                if let commentBody = report.commentBody, !commentBody.isEmpty {
                    adminDetailCard(title: "Reported comment") {
                        adminBodyText(commentBody)
                    }
                }

                HStack(spacing: 10) {
                    adminActionButton(title: "Resolve", tint: AppPalette.navy) {
                        Task {
                            await session.reviewContentReport(report, action: "resolve")
                            dismiss()
                        }
                    }

                    adminActionButton(title: "Dismiss", tint: AppPalette.surfaceRaised) {
                        Task {
                            await session.reviewContentReport(report, action: "dismiss")
                            dismiss()
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 36)
        }
        .toolbar(.hidden, for: .navigationBar)
        .background(AppPalette.authHeroNavy.ignoresSafeArea())
    }
}

private struct AdminCreatorRequestDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    let request: AdminCreatorAccessRequest
    @State private var reviewerNotes = ""

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                adminHeader(
                    eyebrow: "CREATOR REVIEW",
                    title: request.displayName,
                    detail: "@\(request.requestedHandle) • \(request.applicantType.capitalized)"
                )

                adminDetailCard(title: "Applicant") {
                    adminDetailLine("Email", value: request.contactEmail)
                    adminDetailLine("Role", value: request.roleTitle)
                    adminDetailLine("Organization", value: request.organization)
                    adminDetailLine("Submitted", value: adminDateString(request.createdAt))
                    if let websiteURL = request.websiteURL, !websiteURL.isEmpty {
                        adminDetailLine("Website", value: websiteURL)
                    }
                }

                adminDetailCard(title: "Application bio") {
                    adminBodyText(request.applicationBio)
                }

                adminDetailCard(title: "Credential summary") {
                    adminBodyText(request.credentialSummary)
                }

                if !request.evidenceLinks.isEmpty {
                    adminDetailCard(title: "Evidence links") {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(request.evidenceLinks, id: \.self) { link in
                                adminBodyText(link)
                            }
                        }
                    }
                }

                adminDetailCard(title: "Reviewer note") {
                    adminNotesEditor(text: $reviewerNotes, prompt: "Optional context for approval, rejection, or revision.")
                }

                HStack(spacing: 10) {
                    adminActionButton(title: "Approve", tint: AppPalette.navy) {
                        Task {
                            await session.reviewCreatorAccessRequest(request, action: "approve", reviewerNotes: reviewerNotes)
                            dismiss()
                        }
                    }

                    adminActionButton(title: "Reject", tint: Color.red.opacity(0.85)) {
                        Task {
                            await session.reviewCreatorAccessRequest(request, action: "reject", reviewerNotes: reviewerNotes)
                            dismiss()
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 36)
        }
        .toolbar(.hidden, for: .navigationBar)
        .background(AppPalette.authHeroNavy.ignoresSafeArea())
    }
}

private struct AdminBottomNavigationBar: View {
    @Binding var selectedTab: AdminTab
    let tabs: [AdminTab]

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(AppPalette.line)
                .frame(height: 1)

            HStack(spacing: 0) {
                ForEach(tabs, id: \.self) { tab in
                    Button {
                        selectedTab = tab
                    } label: {
                        VStack(spacing: 0) {
                            Capsule()
                                .fill(selectedTab == tab ? AppPalette.navy : .clear)
                                .frame(width: 26, height: 3)
                                .padding(.bottom, 9)

                            Image(systemName: tab.iconName)
                                .font(.system(size: 20, weight: selectedTab == tab ? .semibold : .medium))
                                .foregroundStyle(selectedTab == tab ? AppPalette.navy : .secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 2)
            .padding(.bottom, 16)
            .background(AppPalette.surfaceRaised.ignoresSafeArea(edges: .bottom))
        }
    }
}

@ViewBuilder
private func adminHeader(eyebrow: String, title: String, detail: String) -> some View {
    VStack(alignment: .leading, spacing: 10) {
        Text(eyebrow)
            .font(AppTypography.label)
            .tracking(1.2)
            .foregroundStyle(.white.opacity(0.62))

        Text(title)
            .font(AppTypography.screenTitle)
            .foregroundStyle(.white)

        Text(detail)
            .font(.subheadline)
            .foregroundStyle(.white.opacity(0.78))
            .fixedSize(horizontal: false, vertical: true)
    }
}

@ViewBuilder
private func adminEmptyState(title: String, detail: String) -> some View {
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

@ViewBuilder
private func adminActionButton(title: String, tint: Color, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(tint)
            .clipShape(Capsule())
    }
    .buttonStyle(.plain)
}

@ViewBuilder
private func adminDivider() -> some View {
    Rectangle()
        .fill(AppPalette.line.opacity(0.7))
        .frame(height: 1)
}

@ViewBuilder
private func adminDetailCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 12) {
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
private func adminDetailLine(_ title: String, value: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white.opacity(0.58))
        Text(value)
            .font(.subheadline)
            .foregroundStyle(.white.opacity(0.84))
            .fixedSize(horizontal: false, vertical: true)
    }
}

@ViewBuilder
private func adminBodyText(_ value: String) -> some View {
    Text(value)
        .font(.subheadline)
        .foregroundStyle(.white.opacity(0.84))
        .fixedSize(horizontal: false, vertical: true)
}

@ViewBuilder
private func adminNotesEditor(text: Binding<String>, prompt: String) -> some View {
    ZStack(alignment: .topLeading) {
        if text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            Text(prompt)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.46))
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
        }

        TextEditor(text: text)
            .scrollContentBackground(.hidden)
            .frame(minHeight: 128)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .foregroundStyle(.white)
            .background(Color.clear)
    }
    .background(AppPalette.authHeroNavy.opacity(0.35))
    .overlay(
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .stroke(AppPalette.line.opacity(0.7), lineWidth: 1)
    )
    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
}

private func adminDateString(_ date: Date?) -> String {
    guard let date else { return "Unknown" }
    return date.formatted(date: .abbreviated, time: .shortened)
}
