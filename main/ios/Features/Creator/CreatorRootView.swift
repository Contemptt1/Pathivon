import SwiftUI

// Creator shell — trusted-voice publishing: dashboard, profile, studio
// composer, profile setup, and creator settings. Restyled onto PDS
// (blueprint §3.14, 2026-07-03): adaptive canvas, PDSBottomNavBar,
// PDSSettingsRow/PDSDataRow sections, PDSProfileHeader, and PDSStatusBadge
// for approval/publishing states. The application → review → studio →
// post submission → admin approval pipeline is behavior-identical.

private enum CreatorTab: Hashable, CaseIterable {
    case dashboard
    case profile
    case settings

    var iconName: String {
        switch self {
        case .dashboard:
            return "megaphone"
        case .profile:
            return "person.crop.circle"
        case .settings:
            return "line.3.horizontal"
        }
    }

    var title: String {
        switch self {
        case .dashboard:
            return "Dashboard"
        case .profile:
            return "Profile"
        case .settings:
            return "Settings"
        }
    }
}

struct CreatorRootView: View {
    @ObservedObject var session: AppSession
    @State private var selectedTab: CreatorTab = {
        #if DEBUG
        // Screenshot hook (same convention as -PathivonDebugInitialTab):
        // opens a specific creator tab directly. Never ships: DEBUG-only.
        switch UserDefaults.standard.string(forKey: "PathivonDebugCreatorTab") {
        case "profile": return .profile
        case "settings": return .settings
        default: break
        }
        #endif
        return .dashboard
    }()
    @State private var showingProfileSetup = false

    private var navItems: [PDSBottomNavItem<CreatorTab>] {
        CreatorTab.allCases.map { tab in
            PDSBottomNavItem(id: tab, systemImage: tab.iconName, accessibilityLabel: tab.title)
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            AppPalette.pageBackground
                .ignoresSafeArea()

            Group {
                switch selectedTab {
                case .dashboard:
                    NavigationStack {
                        CreatorDashboardView(session: session)
                    }
                case .profile:
                    NavigationStack {
                        CreatorProfileView(session: session) {
                            showingProfileSetup = true
                        }
                    }
                case .settings:
                    NavigationStack {
                        CreatorSettingsView(session: session) {
                            showingProfileSetup = true
                        }
                    }
                }
            }

            PDSBottomNavBar(items: navItems, selection: $selectedTab)
        }
        .onAppear {
            showingProfileSetup = session.creatorProfileNeedsSetup
        }
        .onChange(of: session.creatorProfileNeedsSetup) { _, needsSetup in
            showingProfileSetup = needsSetup
        }
        .navigationDestination(isPresented: $showingProfileSetup) {
            CreatorProfileSetupView(session: session)
        }
    }
}

private struct CreatorSettingsView: View {
    @ObservedObject var session: AppSession
    let onEditProfile: () -> Void
    @State private var searchText = ""
    @State private var showingComposer = false
    @State private var activePolicy: PolicyDocumentKind?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                if session.creatorProfileNeedsSetup {
                    SettingsStatusBanner(
                        title: "Required creator profile details are still missing",
                        detail: "Complete your public creator profile before publishing or directing students to your page."
                    )
                }

                SettingsSearchBar(text: $searchText)

                SettingsGroup(
                    title: "Your profile",
                    items: filteredItems(for: profileItems)
                )

                SettingsGroup(
                    title: "Publishing and review",
                    items: filteredItems(for: publishingItems)
                )

                SettingsGroup(
                    title: "Trusted voice status",
                    items: filteredItems(for: accessItems)
                )

                SettingsGroup(
                    title: "Policies and publishing",
                    items: filteredItems(for: policyItems)
                )

                SettingsGroup(
                    title: "Support",
                    items: filteredItems(for: supportItems)
                )

                SettingsGroup(
                    title: "Session",
                    items: filteredItems(for: sessionItems)
                )
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, PDS.Space.lg)
            .padding(.bottom, PDS.Space.bottomChrome)
        }
        .navigationTitle("Settings and activity")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .screenBackground()
        .navigationDestination(isPresented: $showingComposer) {
            CreatorStudioScreen(session: session)
        }
        .navigationDestination(item: $activePolicy) { policy in
            PolicyDocumentView(document: policy)
        }
    }

    private var profileItems: [SettingsItem] {
        [
            SettingsItem(
                title: "Profile details",
                subtitle: "Display name, role, organization, website, bio, and profile picture initials shown to students.",
                value: session.creatorApplication?.displayName.isEmpty == false ? session.creatorApplication?.displayName : "Incomplete",
                systemImage: "person.crop.circle",
                action: onEditProfile
            ),
            SettingsItem(
                title: "Handle",
                subtitle: "Public username shown with every trusted-voice post.",
                value: "@\(session.creatorApplication?.requestedHandle ?? "handle")",
                systemImage: "at"
            ),
            SettingsItem(
                title: "Organization",
                subtitle: session.creatorApplication?.roleTitle ?? "Role title not set",
                value: session.creatorApplication?.organization ?? "Not set",
                systemImage: "building.2"
            )
        ]
    }

    private var publishingItems: [SettingsItem] {
        [
            SettingsItem(
                title: "Creator studio",
                subtitle: session.creatorApplication?.canPublish == true
                    ? "Draft a trusted-voice post and send it into Pathivon review."
                    : "Publishing stays locked until this account is approved.",
                value: session.creatorApplication?.canPublish == true ? "Open" : "Locked",
                systemImage: "square.and.pencil",
                badgeTone: session.creatorApplication?.canPublish == true ? .positive : .neutral,
                action: session.creatorApplication?.canPublish == true ? { showingComposer = true } : nil
            ),
            SettingsItem(
                title: "Submission status",
                subtitle: session.syncStatusMessage ?? "No recent creator submission message.",
                value: nil,
                systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90"
            ),
            SettingsItem(
                title: "Publishing rights",
                subtitle: session.creatorApplication?.canPublish == true
                    ? "This account can submit posts into Pathivon review."
                    : "This account cannot submit posts yet.",
                value: session.creatorApplication?.canPublish == true ? "Enabled" : "Disabled",
                systemImage: "checkmark.seal",
                badgeTone: session.creatorApplication?.canPublish == true ? .positive : .neutral
            )
        ]
    }

    private var accessItems: [SettingsItem] {
        [
            SettingsItem(
                title: "Verification",
                subtitle: verificationSubtitle,
                value: session.creatorApplication?.status.title ?? "Unknown",
                systemImage: "checkmark.shield",
                badgeTone: session.creatorApplication?.status.pdsBadgeTone
            ),
            SettingsItem(
                title: "Public role",
                subtitle: "How this account is framed to students across trusted-voice surfaces.",
                value: session.creatorApplication?.roleTitle.isEmpty == false
                    ? session.creatorApplication?.roleTitle
                    : "Not set",
                systemImage: "person.text.rectangle"
            ),
            SettingsItem(
                title: "Profile setup",
                subtitle: session.creatorProfileNeedsSetup
                    ? "Complete setup before using the creator surface normally."
                    : "Your public creator profile is ready.",
                value: session.creatorProfileNeedsSetup ? "Required" : "Complete",
                systemImage: "slider.horizontal.3",
                badgeTone: session.creatorProfileNeedsSetup ? .warning : .positive,
                action: onEditProfile
            ),
            SettingsItem(
                title: "Following",
                subtitle: "Creators and voices this account currently follows.",
                value: "\(session.followingCreatorCount)",
                systemImage: "person.2"
            ),
            SettingsItem(
                title: "Saved content",
                subtitle: "Posts or market updates saved from the feed.",
                value: "\(session.savedContentCount)",
                systemImage: "bookmark"
            )
        ]
    }

    private var supportItems: [SettingsItem] {
        [
            SettingsItem(
                title: "Profile sync",
                subtitle: session.supabaseStatusText,
                value: nil,
                systemImage: "arrow.triangle.2.circlepath",
                action: {
                    Task { await session.resyncFromSupabase() }
                }
            ),
            SettingsItem(
                title: "Sync status",
                subtitle: session.syncStatusMessage ?? "No current sync message.",
                value: nil,
                systemImage: "info.circle"
            ),
            SettingsItem(
                title: "Creator surface",
                subtitle: "Trusted-voice publishing and profile shell for Pathivon creators.",
                value: "Creator v1",
                systemImage: "gearshape.2"
            )
        ]
    }

    private var policyItems: [SettingsItem] {
        [
            SettingsItem(
                title: "Creator standards",
                subtitle: "Identity, sourcing, disclosure, and publishing expectations for verified voices.",
                value: "Read",
                systemImage: "checkmark.shield",
                action: {
                    activePolicy = .creatorStandards
                }
            ),
            SettingsItem(
                title: "Community guidelines",
                subtitle: "What students and creators can and cannot post or comment on Pathivon.",
                value: "Read",
                systemImage: "person.3",
                action: {
                    activePolicy = .communityGuidelines
                }
            ),
            SettingsItem(
                title: "Terms of service",
                subtitle: "Eligibility, moderation, creator access, and platform use conditions.",
                value: "Read",
                systemImage: "doc.text",
                action: {
                    activePolicy = .termsOfService
                }
            ),
            SettingsItem(
                title: "Moderation and enforcement",
                subtitle: "How Pathivon reviews reports, restrictions, publishing decisions, and appeals.",
                value: "Read",
                systemImage: "shield.lefthalf.filled",
                action: {
                    activePolicy = .moderationPolicy
                }
            )
        ]
    }

    private var sessionItems: [SettingsItem] {
        [
            SettingsItem(
                title: "Sign out",
                subtitle: "End your current creator session on this device.",
                value: nil,
                systemImage: "rectangle.portrait.and.arrow.right",
                isDestructive: true,
                action: {
                    Task { await session.signOut() }
                }
            ),
            SettingsItem(
                title: "Reset local demo state",
                subtitle: "Clear cached local app state on this device.",
                value: nil,
                systemImage: "trash",
                isDestructive: true,
                action: {
                    session.resetDemoState()
                }
            )
        ]
    }

    private var verificationSubtitle: String {
        guard let creator = session.creatorApplication else {
            return "No creator access record is currently loaded."
        }

        if creator.isVerifiedCreator && creator.canPublish {
            return "This account is verified and approved to publish trusted-voice posts."
        }

        if !creator.reviewerNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return creator.reviewerNotes
        }

        return "This account has not completed verified creator access yet."
    }

    private func filteredItems(for items: [SettingsItem]) -> [SettingsItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else {
            return items
        }

        return items.filter { item in
            item.title.lowercased().contains(query) ||
            item.subtitle.lowercased().contains(query) ||
            (item.value?.lowercased().contains(query) ?? false)
        }
    }
}

private struct CreatorDashboardView: View {
    @ObservedObject var session: AppSession
    @State private var showingComposer = false

    private var canPublish: Bool {
        session.creatorApplication?.canPublish == true
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                dashboardHeader

                VStack(alignment: .leading, spacing: PDS.Space.sm + 2) {
                    PDSSectionHeader(title: "Publishing status", eyebrow: "Trusted voices")

                    VStack(spacing: 0) {
                        PDSSettingsRow(
                            title: "Creator approval",
                            subtitle: session.creatorApplication?.isVerifiedCreator == true
                                ? "This account is approved to publish trusted-voice posts."
                                : "This account is not yet approved to publish.",
                            value: session.creatorApplication?.status.title ?? "Unknown",
                            badgeTone: session.creatorApplication?.status.pdsBadgeTone,
                            systemImage: "checkmark.seal"
                        )

                        PDSDivider(inset: 36)

                        PDSSettingsRow(
                            title: "Publishing rights",
                            subtitle: canPublish
                                ? "Posts can be submitted into Pathivon review."
                                : "Publishing is not enabled for this account.",
                            value: canPublish ? "Enabled" : "Locked",
                            badgeTone: canPublish ? .positive : .neutral,
                            systemImage: "square.and.arrow.up"
                        )
                    }
                }

                VStack(alignment: .leading, spacing: PDS.Space.sm + 2) {
                    PDSSectionHeader(title: "Creator studio", eyebrow: "Next move")

                    VStack(spacing: 0) {
                        PDSSettingsRow(
                            title: "Draft a trusted-voice post",
                            subtitle: canPublish
                                ? "Write an insight, explainer, study note, or update and send it into Pathivon review."
                                : "Drafting unlocks once this account is approved to publish.",
                            systemImage: "square.and.pencil",
                            action: canPublish ? { showingComposer = true } : nil
                        )

                        PDSDivider(inset: 36)

                        PDSSettingsRow(
                            title: "Submission status",
                            subtitle: session.syncStatusMessage ?? "No recent submission message.",
                            systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90"
                        )
                    }
                }

                VStack(alignment: .leading, spacing: PDS.Space.md) {
                    PDSSectionHeader(title: "What this dashboard is for", eyebrow: "Scope")

                    Text("This creator surface is separate from the student product. Use it to manage your publishing access, submit trusted-voice content, and track what Pathivon has approved for your account.")
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Student onboarding, academic path simulation, and recommendation planning stay in the student app flow.")
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, PDS.Space.lg)
            .padding(.bottom, PDS.Space.bottomChrome)
        }
        .toolbar(.hidden, for: .navigationBar)
        .screenBackground()
        .navigationDestination(isPresented: $showingComposer) {
            CreatorStudioScreen(session: session)
        }
        .onAppear {
            #if DEBUG
            // Screenshot hook (same convention as -PathivonDebugOpenWorkbench):
            // opens the studio composer directly. Never ships: DEBUG-only.
            if ProcessInfo.processInfo.arguments.contains("-PathivonDebugOpenCreatorStudio") {
                showingComposer = true
            }
            #endif
        }
    }

    private var dashboardHeader: some View {
        VStack(alignment: .leading, spacing: PDS.Space.sm) {
            Text("CREATOR DASHBOARD")
                .font(PDS.TypeScale.label)
                .tracking(PDS.TypeScale.eyebrowTracking)
                .foregroundStyle(.secondary)

            Text(session.creatorApplication?.displayName.isEmpty == false
                 ? session.creatorApplication?.displayName ?? "Trusted Voice"
                 : "Trusted Voice")
                .font(PDS.TypeScale.screenTitle)
                .foregroundStyle(AppPalette.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.72)

            Text(session.creatorApplication?.organization.isEmpty == false
                 ? session.creatorApplication?.organization ?? "Pathivon Creator"
                 : "Approved publisher and educator access")
                .font(PDS.TypeScale.callout)
                .foregroundStyle(.secondary)
        }
    }
}

private struct CreatorProfileView: View {
    @ObservedObject var session: AppSession
    let onEditProfile: () -> Void
    @State private var selectedStream: CreatorProfileStream = .posts

    var body: some View {
        let postItems = creatorPosts
        let repostItems = creatorReposts

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                creatorProfileHeader

                VStack(alignment: .leading, spacing: PDS.Space.md) {
                    PDSSectionHeader(title: "Profile stream", eyebrow: "Content")

                    PDSSegmentedControl(
                        options: CreatorProfileStream.allCases,
                        selection: $selectedStream,
                        title: { $0.rawValue }
                    )

                    switch selectedStream {
                    case .posts:
                        if postItems.isEmpty {
                            PDSEmptyState(
                                title: "No posts yet",
                                message: "Trusted-voice posts you publish will appear here.",
                                systemImage: "square.and.pencil"
                            )
                        } else {
                            streamRows(postItems)
                        }
                    case .replies:
                        PDSEmptyState(
                            title: "No replies yet",
                            message: "Reply activity is not live yet. This tab will show creator responses once that layer exists.",
                            systemImage: "bubble.left"
                        )
                    case .reposts:
                        if repostItems.isEmpty {
                            PDSEmptyState(
                                title: "No reposts yet",
                                message: "Trusted-voice posts you repost will appear here.",
                                systemImage: "arrow.2.squarepath"
                            )
                        } else {
                            streamRows(repostItems)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: PDS.Space.sm + 2) {
                    PDSSectionHeader(title: "Profile details", eyebrow: "Identity")

                    VStack(spacing: 0) {
                        PDSDataRow(
                            title: "Organization",
                            subtitle: session.creatorApplication?.organization ?? "No organization",
                            systemImage: "building.2"
                        )

                        PDSDivider(inset: 40)

                        PDSDataRow(
                            title: "Role",
                            subtitle: session.creatorApplication?.roleTitle ?? "No role title",
                            systemImage: "person.text.rectangle"
                        )

                        PDSDivider(inset: 40)

                        PDSDataRow(
                            title: "Website",
                            subtitle: session.creatorApplication?.websiteURL.isEmpty == false
                                ? session.creatorApplication?.websiteURL ?? ""
                                : "No website linked",
                            systemImage: "link"
                        )
                    }
                }

                VStack(alignment: .leading, spacing: PDS.Space.sm + 2) {
                    PDSSectionHeader(title: "Access state", eyebrow: "Verification")

                    VStack(spacing: 0) {
                        PDSDataRow(
                            title: "Verification",
                            subtitle: session.creatorApplication?.isVerifiedCreator == true
                                ? "Verified and approved to publish."
                                : "Not verified",
                            systemImage: "checkmark.shield"
                        ) {
                            if let application = session.creatorApplication {
                                PDSStatusBadge(label: application.status.title, tone: application.status.pdsBadgeTone)
                            }
                        }

                        PDSDivider(inset: 40)

                        PDSDataRow(
                            title: "Sync status",
                            subtitle: session.syncStatusMessage ?? "No current sync message.",
                            systemImage: "info.circle"
                        )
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

    @ViewBuilder
    private func streamRows(_ items: [DashboardContentMatch]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                CreatorProfilePostRow(session: session, item: item)

                if index < items.count - 1 {
                    PDSDivider()
                }
            }
        }
    }

    private var creatorPosts: [DashboardContentMatch] {
        guard let creatorProfileID = session.creatorApplication?.creatorProfileID?.uuidString else {
            return []
        }

        return DashboardContentStudio.trustedVoices(
            for: session.profile,
            scenario: session.currentScenario,
            posts: session.dashboardPosts,
            creators: session.dashboardCreators
        )
        .filter { $0.post.creatorID == creatorProfileID }
    }

    private var creatorReposts: [DashboardContentMatch] {
        DashboardContentStudio.trustedVoices(
            for: session.profile,
            scenario: session.currentScenario,
            posts: session.dashboardPosts,
            creators: session.dashboardCreators
        )
        .filter { session.hasReposted($0.post.id) }
    }

    private var creatorProfileHeader: some View {
        PDSProfileHeader(
            avatarImageData: nil,
            initials: PDSAvatar.initials(from: creatorNameSource, fallback: "TV"),
            displayName: session.creatorApplication?.displayName.isEmpty == false
                ? session.creatorApplication?.displayName ?? "Trusted Voice"
                : "Trusted Voice",
            handle: session.creatorApplication?.requestedHandle,
            stats: [
                PDSProfileStat(value: "\(creatorPosts.count)", label: "Posts"),
                PDSProfileStat(
                    value: "\(session.followerCount(for: session.creatorApplication?.creatorProfileID?.uuidString ?? ""))",
                    label: "Followers"
                ),
                PDSProfileStat(value: "\(session.followingCreatorCount)", label: "Following")
            ]
        ) {
            VStack(alignment: .leading, spacing: PDS.Space.md) {
                // Verified seal appears only for isVerifiedCreator accounts —
                // same semantics the admin review pipeline grants.
                if session.creatorApplication?.isVerifiedCreator == true {
                    PDSStatusBadge(label: "Verified voice", tone: .positive)
                }

                Text(session.creatorApplication?.applicationBio.isEmpty == false
                     ? session.creatorApplication?.applicationBio ?? ""
                     : "Add a creator bio to explain your perspective and what students should expect from your posts.")
                    .font(PDS.TypeScale.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)

                Button("Edit profile") {
                    onEditProfile()
                }
                .pdsButton(.secondary, fullWidth: false)
            }
        }
    }

    private var creatorNameSource: String {
        session.creatorApplication?.displayName.isEmpty == false
            ? session.creatorApplication?.displayName ?? ""
            : session.creatorApplication?.requestedHandle ?? "TV"
    }
}

private enum CreatorProfileStream: String, CaseIterable {
    case posts = "Posts"
    case replies = "Replies"
    case reposts = "Reposts"
}

private struct CreatorStudioScreen: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    @State private var draft = CreatorPostDraft()

    private var canSubmit: Bool {
        session.creatorApplication?.canPublish == true &&
            !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.excerpt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                    creatorFormSection(title: "New post", eyebrow: "Trusted voices") {
                        creatorFormField("Title", text: $draft.title)

                        creatorFormMenu("Format", currentValue: draft.contentFormat.title) {
                            ForEach(FeedContentFormat.allCases, id: \.self) { format in
                                Button(format.title) {
                                    draft.contentFormat = format
                                }
                            }
                        }

                        creatorFormMenu("Post type", currentValue: draft.postType.title) {
                            ForEach(CreatorPostType.allCases, id: \.self) { type in
                                Button(type.title) {
                                    draft.postType = type
                                }
                            }
                        }
                    }

                    creatorFormSection(title: "Sources", eyebrow: "Show your work") {
                        PDSInlineNote(
                            text: "Pathivon is trust-first: link the source behind any figure or claim so review and students can check it.",
                            tone: .info
                        )

                        creatorFormField("Source link", text: $draft.sourceURL, capitalization: .never, keyboard: .URL)
                        creatorFormField("Linked study title", text: $draft.linkedStudyTitle)
                        creatorFormField("Linked study URL", text: $draft.linkedStudyURL, capitalization: .never, keyboard: .URL)
                    }

                    creatorFormSection(title: "Content", eyebrow: "What students read") {
                        creatorFormEditor("Feed summary", text: $draft.excerpt, prompt: "Short summary students should see in the Trusted voices feed.")
                        creatorFormEditor("Body", text: $draft.body, prompt: "Write the full post content for Pathivon review.")
                        creatorFormEditor("Topic tags", text: $draft.tagsText, prompt: "Comma-separated tags like engineering, internships, planning.")
                        creatorFormEditor("Media attachments", text: $draft.mediaAttachmentsText, prompt: "One per line: image|https://..., gif|https://..., or video|https://...|thumbnail-url")
                    }

                    if let syncStatusMessage = session.syncStatusMessage {
                        PDSInlineNote(text: syncStatusMessage, tone: .info)
                    }
                }
                .padding(.horizontal, PDS.Space.screenH)
                .padding(.top, PDS.Space.xl)
                .padding(.bottom, PDS.Space.xxxl)
            }
            .screenBackground()
            .navigationBarBackButtonHidden()
            .enablesInteractivePopGesture()
            .directoryBackButton(color: AppPalette.ink) { dismiss() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(session.isSubmittingCreatorPost ? "Submitting..." : "Submit") {
                        Task {
                            await session.submitCreatorPost(draft)
                        }
                    }
                    .disabled(!canSubmit || session.isSubmittingCreatorPost)
                }
            }
        }
    }
}

private struct CreatorProfileSetupView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    @State private var draft: CreatorProfileDraft

    init(session: AppSession) {
        self.session = session
        _draft = State(initialValue: CreatorProfileDraft(
            displayName: session.creatorApplication?.displayName ?? "",
            roleTitle: session.creatorApplication?.roleTitle ?? "",
            organization: session.creatorApplication?.organization ?? "",
            bio: session.creatorApplication?.applicationBio ?? "",
            websiteURL: session.creatorApplication?.websiteURL ?? ""
        ))
    }

    private var canContinue: Bool {
        !draft.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.roleTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.organization.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                    creatorFormSection(title: "Set up your profile", eyebrow: "Creator") {
                        Text("This profile is what students will see when they open your page. Complete the basics before using the creator dashboard.")
                            .font(PDS.TypeScale.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)

                        creatorFormField("Display name", text: $draft.displayName)
                        creatorFormField("Role title", text: $draft.roleTitle)
                        creatorFormField("Organization / publication", text: $draft.organization)
                        creatorFormField("Website", text: $draft.websiteURL, capitalization: .never, keyboard: .URL, disableAutocorrection: true)
                        creatorFormEditor("Bio", text: $draft.bio, prompt: "Explain who you are, what you study or publish, and why students should trust your perspective.")
                    }

                    if let syncStatusMessage = session.syncStatusMessage {
                        PDSInlineNote(text: syncStatusMessage, tone: .info)
                    }
                }
                .padding(.horizontal, PDS.Space.screenH)
                .padding(.top, PDS.Space.xl)
                .padding(.bottom, PDS.Space.xxxl)
            }
            .screenBackground()
            .navigationBarBackButtonHidden()
            .enablesInteractivePopGesture()
            .directoryBackButton(color: AppPalette.ink) {
                if !session.creatorProfileNeedsSetup {
                    dismiss()
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(session.isPersistingCreatorProfile ? "Saving..." : "Save") {
                        Task {
                            let didSave = await session.updateCreatorProfile(draft)
                            if didSave {
                                dismiss()
                            }
                        }
                    }
                    .disabled(!canContinue || session.isPersistingCreatorProfile)
                }
            }
            .interactiveDismissDisabled(session.creatorProfileNeedsSetup)
        }
    }
}

private struct CreatorProfilePostRow: View {
    @ObservedObject var session: AppSession
    let item: DashboardContentMatch
    @State private var showingComments = false
    @State private var showingReportSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.post.title)
                    .font(PDS.TypeScale.bodyStrong)
                    .foregroundStyle(AppPalette.ink)
                    .lineLimit(2)

                Spacer()

                Text(item.post.timestampLabel)
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(.tertiary)
            }

            Text(item.post.summary)
                .font(PDS.TypeScale.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: PDS.Space.sm + 2) {
                Text(item.post.topicLabel)
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(AppPalette.navy)

                if let reason = item.relevanceReason.isEmpty ? nil : item.relevanceReason {
                    Text(reason)
                        .font(PDS.TypeScale.label)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }

                Spacer()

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
            }
        }
        .padding(.vertical, PDS.Space.lg)
        .navigationDestination(isPresented: $showingComments) {
            PostCommentsSheet(session: session, post: item.post)
        }
        .navigationDestination(isPresented: $showingReportSheet) {
            ReportContentSheet(session: session, post: item.post, comment: nil)
        }
    }
}
