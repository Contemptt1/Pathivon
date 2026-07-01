import SwiftUI

private enum CreatorTab: Hashable {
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
    @State private var selectedTab: CreatorTab = .dashboard
    @State private var showingProfileSetup = false

    var body: some View {
        ZStack(alignment: .bottom) {
            creatorBackground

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

            CreatorBottomNavigationBar(selectedTab: $selectedTab)
        }
        .ignoresSafeArea(edges: .bottom)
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

    private var creatorBackground: some View {
        AppPalette.authHeroNavy
            .ignoresSafeArea()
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
            VStack(alignment: .leading, spacing: 22) {
                if session.creatorProfileNeedsSetup {
                    CreatorSettingsStatusBanner(
                        title: "Required creator profile details are still missing",
                        detail: "Complete your public creator profile before publishing or directing students to your page."
                    )
                }

                CreatorSettingsSearchBar(text: $searchText)

                CreatorSettingsGroup(
                    title: "Your profile",
                    items: filteredItems(for: profileItems)
                )

                CreatorSettingsGroup(
                    title: "Publishing and review",
                    items: filteredItems(for: publishingItems)
                )

                CreatorSettingsGroup(
                    title: "Trusted voice status",
                    items: filteredItems(for: accessItems)
                )

                CreatorSettingsGroup(
                    title: "Policies and publishing",
                    items: filteredItems(for: policyItems)
                )

                CreatorSettingsGroup(
                    title: "Support",
                    items: filteredItems(for: supportItems)
                )

                CreatorSettingsGroup(
                    title: "Session",
                    items: filteredItems(for: sessionItems)
                )
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 108)
        }
        .navigationTitle("Settings and activity")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .background(AppPalette.authHeroNavy.ignoresSafeArea())
        .navigationDestination(isPresented: $showingComposer) {
            CreatorStudioScreen(session: session)
        }
        .navigationDestination(item: $activePolicy) { policy in
            PolicyDocumentView(document: policy)
        }
    }

    private var profileItems: [CreatorSettingsItem] {
        [
            CreatorSettingsItem(
                title: "Profile details",
                subtitle: "Display name, role, organization, website, bio, and profile picture initials shown to students.",
                value: session.creatorApplication?.displayName.isEmpty == false ? session.creatorApplication?.displayName : "Incomplete",
                systemImage: "person.crop.circle",
                action: onEditProfile
            ),
            CreatorSettingsItem(
                title: "Handle",
                subtitle: "Public username shown with every trusted-voice post.",
                value: "@\(session.creatorApplication?.requestedHandle ?? "handle")",
                systemImage: "at"
            ),
            CreatorSettingsItem(
                title: "Organization",
                subtitle: session.creatorApplication?.roleTitle ?? "Role title not set",
                value: session.creatorApplication?.organization ?? "Not set",
                systemImage: "building.2"
            )
        ]
    }

    private var publishingItems: [CreatorSettingsItem] {
        [
            CreatorSettingsItem(
                title: "Creator studio",
                subtitle: session.creatorApplication?.canPublish == true
                    ? "Draft a trusted-voice post and send it into Pathivon review."
                    : "Publishing stays locked until this account is approved.",
                value: session.creatorApplication?.canPublish == true ? "Open" : "Locked",
                systemImage: "square.and.pencil",
                action: session.creatorApplication?.canPublish == true ? { showingComposer = true } : nil
            ),
            CreatorSettingsItem(
                title: "Submission status",
                subtitle: session.syncStatusMessage ?? "No recent creator submission message.",
                value: nil,
                systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90"
            ),
            CreatorSettingsItem(
                title: "Publishing rights",
                subtitle: session.creatorApplication?.canPublish == true
                    ? "This account can submit posts into Pathivon review."
                    : "This account cannot submit posts yet.",
                value: session.creatorApplication?.canPublish == true ? "Enabled" : "Disabled",
                systemImage: "checkmark.seal"
            )
        ]
    }

    private var accessItems: [CreatorSettingsItem] {
        [
            CreatorSettingsItem(
                title: "Verification",
                subtitle: verificationSubtitle,
                value: session.creatorApplication?.status.title ?? "Unknown",
                systemImage: "checkmark.shield"
            ),
            CreatorSettingsItem(
                title: "Public role",
                subtitle: "How this account is framed to students across trusted-voice surfaces.",
                value: session.creatorApplication?.roleTitle.isEmpty == false
                    ? session.creatorApplication?.roleTitle
                    : "Not set",
                systemImage: "person.text.rectangle"
            ),
            CreatorSettingsItem(
                title: "Profile setup",
                subtitle: session.creatorProfileNeedsSetup
                    ? "Complete setup before using the creator surface normally."
                    : "Your public creator profile is ready.",
                value: session.creatorProfileNeedsSetup ? "Required" : "Complete",
                systemImage: "slider.horizontal.3",
                action: onEditProfile
            ),
            CreatorSettingsItem(
                title: "Following",
                subtitle: "Creators and voices this account currently follows.",
                value: "\(session.followingCreatorCount)",
                systemImage: "person.2"
            ),
            CreatorSettingsItem(
                title: "Saved content",
                subtitle: "Posts or market updates saved from the feed.",
                value: "\(session.savedContentCount)",
                systemImage: "bookmark"
            )
        ]
    }

    private var supportItems: [CreatorSettingsItem] {
        [
            CreatorSettingsItem(
                title: "Profile sync",
                subtitle: session.supabaseStatusText,
                value: nil,
                systemImage: "arrow.triangle.2.circlepath",
                action: {
                    Task { await session.resyncFromSupabase() }
                }
            ),
            CreatorSettingsItem(
                title: "Sync status",
                subtitle: session.syncStatusMessage ?? "No current sync message.",
                value: nil,
                systemImage: "info.circle"
            ),
            CreatorSettingsItem(
                title: "Creator surface",
                subtitle: "Trusted-voice publishing and profile shell for Pathivon creators.",
                value: "Creator v1",
                systemImage: "gearshape.2"
            )
        ]
    }

    private var policyItems: [CreatorSettingsItem] {
        [
            CreatorSettingsItem(
                title: "Creator standards",
                subtitle: "Identity, sourcing, disclosure, and publishing expectations for verified voices.",
                value: "Read",
                systemImage: "checkmark.shield",
                action: {
                    activePolicy = .creatorStandards
                }
            ),
            CreatorSettingsItem(
                title: "Community guidelines",
                subtitle: "What students and creators can and cannot post or comment on Pathivon.",
                value: "Read",
                systemImage: "person.3",
                action: {
                    activePolicy = .communityGuidelines
                }
            ),
            CreatorSettingsItem(
                title: "Terms of service",
                subtitle: "Eligibility, moderation, creator access, and platform use conditions.",
                value: "Read",
                systemImage: "doc.text",
                action: {
                    activePolicy = .termsOfService
                }
            ),
            CreatorSettingsItem(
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

    private var sessionItems: [CreatorSettingsItem] {
        [
            CreatorSettingsItem(
                title: "Sign out",
                subtitle: "End your current creator session on this device.",
                value: nil,
                systemImage: "rectangle.portrait.and.arrow.right",
                isDestructive: true,
                action: {
                    Task { await session.signOut() }
                }
            ),
            CreatorSettingsItem(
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

    private func filteredItems(for items: [CreatorSettingsItem]) -> [CreatorSettingsItem] {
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

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                creatorHero
                    .padding(.horizontal, -20)

                creatorSection(title: "Publishing status", eyebrow: "Trusted voices") {
                    VStack(spacing: 0) {
                        creatorInfoRow(
                            systemImage: "checkmark.seal",
                            title: "Creator approval",
                            subtitle: session.creatorApplication?.isVerifiedCreator == true
                                ? "This account is approved to publish trusted-voice posts."
                                : "This account is not yet approved to publish.",
                            value: session.creatorApplication?.status.title ?? "Unknown"
                        )

                        CreatorDivider()

                        creatorInfoRow(
                            systemImage: "square.and.arrow.up",
                            title: "Publishing rights",
                            subtitle: session.creatorApplication?.canPublish == true
                                ? "Posts can be submitted into Pathivon review."
                                : "Publishing is not enabled for this account.",
                            value: session.creatorApplication?.canPublish == true ? "Enabled" : "Locked"
                        )
                    }
                }

                creatorSection(title: "Creator studio", eyebrow: "Next move") {
                    VStack(spacing: 0) {
                        Button {
                            showingComposer = true
                        } label: {
                            CreatorActionRow(
                                systemImage: "square.and.pencil",
                                title: "Draft a trusted-voice post",
                                subtitle: "Write an insight, explainer, study note, or update and send it into Pathivon review."
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(session.creatorApplication?.canPublish != true)

                        CreatorDivider()

                        creatorInfoRow(
                            systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90",
                            title: "Submission status",
                            subtitle: session.syncStatusMessage ?? "No recent submission message.",
                            value: nil
                        )
                    }
                }

                creatorSection(title: "What this dashboard is for", eyebrow: "Scope") {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("This creator surface is separate from the student product. Use it to manage your publishing access, submit trusted-voice content, and track what Pathivon has approved for your account.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        Text("Student onboarding, academic path simulation, and recommendation planning stay in the student app flow.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 0)
            .padding(.bottom, 108)
        }
        .safeAreaPadding(.top, 0)
        .toolbar(.hidden, for: .navigationBar)
        .background(AppPalette.authHeroNavy.ignoresSafeArea())
        .navigationDestination(isPresented: $showingComposer) {
            CreatorStudioScreen(session: session)
        }
    }

    private var creatorHero: some View {
        ZStack(alignment: .bottomLeading) {
            AppPalette.authHeroNavy

            VStack(alignment: .leading, spacing: 12) {
                Text("CREATOR DASHBOARD")
                    .font(.system(size: 14, weight: .semibold, design: .default))
                    .tracking(1.8)
                    .foregroundStyle(.white.opacity(0.72))

                Text(session.creatorApplication?.displayName.isEmpty == false
                     ? session.creatorApplication?.displayName ?? "Trusted Voice"
                     : "Trusted Voice")
                    .font(.system(size: 34, weight: .bold, design: .default))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.72)

                Text(session.creatorApplication?.organization.isEmpty == false
                     ? session.creatorApplication?.organization ?? "Pathivon Creator"
                     : "Approved publisher and educator access")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.82))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 34)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 192)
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
            VStack(alignment: .leading, spacing: 20) {
                creatorProfileHeader
                    .padding(.horizontal, -20)

                creatorSection(title: "Profile stream", eyebrow: "Content") {
                    CreatorProfileStreamPicker(selectedStream: $selectedStream)

                    switch selectedStream {
                    case .posts:
                        if postItems.isEmpty {
                            CreatorProfileEmptyState(
                                title: "No posts yet",
                                detail: "Trusted-voice posts you publish will appear here."
                            )
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(postItems.enumerated()), id: \.element.id) { index, item in
                                    CreatorProfilePostRow(session: session, item: item)

                                    if index < postItems.count - 1 {
                                        CreatorDivider()
                                    }
                                }
                            }
                        }
                    case .replies:
                        CreatorProfileEmptyState(
                            title: "No replies yet",
                            detail: "Reply activity is not live yet. This tab will show creator responses once that layer exists."
                        )
                    case .reposts:
                        if repostItems.isEmpty {
                            CreatorProfileEmptyState(
                                title: "No reposts yet",
                                detail: "Trusted-voice posts you repost will appear here."
                            )
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(repostItems.enumerated()), id: \.element.id) { index, item in
                                    CreatorProfilePostRow(session: session, item: item)

                                    if index < repostItems.count - 1 {
                                        CreatorDivider()
                                    }
                                }
                            }
                        }
                    }
                }

                creatorSection(title: "Profile details", eyebrow: "Identity") {
                    VStack(spacing: 0) {
                        creatorInfoRow(
                            systemImage: "building.2",
                            title: "Organization",
                            subtitle: session.creatorApplication?.organization ?? "No organization",
                            value: nil
                        )

                        CreatorDivider()

                        creatorInfoRow(
                            systemImage: "person.text.rectangle",
                            title: "Role",
                            subtitle: session.creatorApplication?.roleTitle ?? "No role title",
                            value: nil
                        )

                        CreatorDivider()

                        creatorInfoRow(
                            systemImage: "link",
                            title: "Website",
                            subtitle: session.creatorApplication?.websiteURL.isEmpty == false
                                ? session.creatorApplication?.websiteURL ?? ""
                                : "No website linked",
                            value: nil
                        )
                    }
                }

                creatorSection(title: "Access state", eyebrow: "Verification") {
                    VStack(spacing: 0) {
                        creatorInfoRow(
                            systemImage: "checkmark.shield",
                            title: "Verification",
                            subtitle: session.creatorApplication?.isVerifiedCreator == true ? "Verified and approved to publish." : "Not verified",
                            value: session.creatorApplication?.status.title
                        )

                        CreatorDivider()

                        creatorInfoRow(
                            systemImage: "info.circle",
                            title: "Sync status",
                            subtitle: session.syncStatusMessage ?? "No current sync message.",
                            value: nil
                        )
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 0)
            .padding(.bottom, 108)
        }
        .toolbar(.hidden, for: .navigationBar)
        .background(AppPalette.authHeroNavy.ignoresSafeArea())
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

                    Button("Edit profile") {
                        onEditProfile()
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .overlay(
                        Capsule()
                            .stroke(.white.opacity(0.22), lineWidth: 1)
                    )
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(session.creatorApplication?.displayName.isEmpty == false
                         ? session.creatorApplication?.displayName ?? "Trusted Voice"
                         : "Trusted Voice")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundStyle(.white)

                    Text("@\(session.creatorApplication?.requestedHandle ?? "handle")")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.76))

                    Text(session.creatorApplication?.applicationBio.isEmpty == false
                         ? session.creatorApplication?.applicationBio ?? ""
                         : "Add a creator bio to explain your perspective and what students should expect from your posts.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.84))
                        .lineLimit(4)
                }

                HStack(spacing: 24) {
                    creatorMetric(title: "Posts", value: "\(creatorPosts.count)")
                    creatorMetric(
                        title: "Followers",
                        value: "\(session.followerCount(for: session.creatorApplication?.creatorProfileID?.uuidString ?? ""))"
                    )
                    creatorMetric(title: "Following", value: "\(session.followingCreatorCount)")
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
        let source = session.creatorApplication?.displayName.isEmpty == false
            ? session.creatorApplication?.displayName ?? ""
            : session.creatorApplication?.requestedHandle ?? "TV"

        let parts = source
            .split(whereSeparator: \.isWhitespace)
            .prefix(2)
            .map { $0.prefix(1).uppercased() }

        return parts.isEmpty ? "TV" : parts.joined()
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
                VStack(alignment: .leading, spacing: 18) {
                    creatorSection(title: "New post", eyebrow: "Trusted voices") {
                        VStack(alignment: .leading, spacing: 12) {
                            creatorField("Title", text: $draft.title)

                            creatorMenuField("Format", currentValue: draft.contentFormat.title) {
                                ForEach(FeedContentFormat.allCases, id: \.self) { format in
                                    Button(format.title) {
                                        draft.contentFormat = format
                                    }
                                }
                            }

                            creatorMenuField("Post type", currentValue: draft.postType.title) {
                                ForEach(CreatorPostType.allCases, id: \.self) { type in
                                    Button(type.title) {
                                        draft.postType = type
                                    }
                                }
                            }

                            creatorField("Source link", text: $draft.sourceURL, capitalization: .never, keyboard: .URL)
                            creatorField("Linked study title", text: $draft.linkedStudyTitle)
                            creatorField("Linked study URL", text: $draft.linkedStudyURL, capitalization: .never, keyboard: .URL)
                            creatorTextEditor("Feed summary", text: $draft.excerpt, prompt: "Short summary students should see in the Trusted voices feed.")
                            creatorTextEditor("Body", text: $draft.body, prompt: "Write the full post content for Pathivon review.")
                            creatorTextEditor("Topic tags", text: $draft.tagsText, prompt: "Comma-separated tags like engineering, internships, planning.")
                            creatorTextEditor("Media attachments", text: $draft.mediaAttachmentsText, prompt: "One per line: image|https://..., gif|https://..., or video|https://...|thumbnail-url")
                        }
                    }

                    if let syncStatusMessage = session.syncStatusMessage {
                        Text(syncStatusMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 32)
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
                VStack(alignment: .leading, spacing: 18) {
                    creatorSection(title: "Set up your profile", eyebrow: "Creator") {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("This profile is what students will see when they open your page. Complete the basics before using the creator dashboard.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)

                            creatorField("Display name", text: $draft.displayName)
                            creatorField("Role title", text: $draft.roleTitle)
                            creatorField("Organization / publication", text: $draft.organization)
                            creatorField("Website", text: $draft.websiteURL, capitalization: .never, keyboard: .URL, disableAutocorrection: true)
                            creatorTextEditor("Bio", text: $draft.bio, prompt: "Explain who you are, what you study or publish, and why students should trust your perspective.")
                        }
                    }

                    if let syncStatusMessage = session.syncStatusMessage {
                        Text(syncStatusMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 32)
            }
            .background(AppPalette.authHeroNavy.ignoresSafeArea())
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

private struct CreatorBottomNavigationBar: View {
    @Binding var selectedTab: CreatorTab

    private let tabs: [CreatorTab] = [.dashboard, .profile, .settings]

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

private struct CreatorSettingsItem: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let value: String?
    let systemImage: String
    var isDestructive = false
    var action: (() -> Void)? = nil
}

private struct CreatorSettingsStatusBanner: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(AppTypography.bodyStrong)
                .foregroundStyle(.white)

            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.78))
        }
        .padding(.vertical, 14)
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(Color.orange)
                .frame(width: 3)
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(AppPalette.line.opacity(0.75))
                .frame(height: 1)
        }
    }
}

private struct CreatorSettingsSearchBar: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.white.opacity(0.62))

            TextField("Search", text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(AppPalette.navy.opacity(0.28))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AppPalette.line.opacity(0.9), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

private struct CreatorSettingsGroup: View {
    let title: String
    let items: [CreatorSettingsItem]

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(title)
                    .font(AppTypography.label)
                    .foregroundStyle(.white.opacity(0.62))

                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        CreatorSettingsRow(item: item)

                        if index < items.count - 1 {
                            Rectangle()
                                .fill(AppPalette.line.opacity(0.75))
                                .frame(height: 1)
                                .padding(.leading, 48)
                        }
                    }
                }
                .background(AppPalette.navy.opacity(0.18))
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(AppPalette.line.opacity(0.75), lineWidth: 1)
                )
            }
        }
    }
}

private struct CreatorSettingsRow: View {
    let item: CreatorSettingsItem

    var body: some View {
        Button {
            item.action?()
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: item.systemImage)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(item.isDestructive ? .red : .white)
                    .frame(width: 24, height: 24)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                        .foregroundStyle(item.isDestructive ? Color.red : .white)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Text(item.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                HStack(spacing: 8) {
                    if let value = item.value, !value.isEmpty {
                        Text(value)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.68))
                            .lineLimit(1)
                    }

                    if item.action != nil {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.54))
                    }
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(item.action == nil)
    }
}

private struct CreatorProfileStreamPicker: View {
    @Binding var selectedStream: CreatorProfileStream

    var body: some View {
        HStack(spacing: 10) {
            ForEach(CreatorProfileStream.allCases, id: \.self) { stream in
                Button(stream.rawValue) {
                    selectedStream = stream
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(selectedStream == stream ? .white : .white.opacity(0.75))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(selectedStream == stream ? AppPalette.navy : AppPalette.navy.opacity(0.18))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }
}

private struct CreatorProfilePostRow: View {
    @ObservedObject var session: AppSession
    let item: DashboardContentMatch
    @State private var showingComments = false
    @State private var showingReportSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.post.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)

                Spacer()

                Text(item.post.timestampLabel)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.58))
            }

            Text(item.post.summary)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.82))

            HStack(spacing: 10) {
                Text(item.post.topicLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.72))

                if let reason = item.relevanceReason.isEmpty ? nil : item.relevanceReason {
                    Text(reason)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.56))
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
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .navigationDestination(isPresented: $showingComments) {
            PostCommentsSheet(session: session, post: item.post)
        }
        .navigationDestination(isPresented: $showingReportSheet) {
            ReportContentSheet(session: session, post: item.post, comment: nil)
        }
    }
}

private struct CreatorProfileEmptyState: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)

            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.72))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
    }
}

private func creatorMetric(title: String, value: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
        Text(value)
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(.white)

        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white.opacity(0.62))
    }
}

@MainActor
private func creatorSection<Content: View>(title: String, eyebrow: String, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 12) {
        SectionEyebrow(text: eyebrow)
        Text(title)
            .font(AppTypography.sectionTitle)
            .foregroundStyle(AppPalette.ink)
        content()
    }
}

@MainActor
private func creatorInfoRow(systemImage: String, title: String, subtitle: String, value: String?) -> some View {
    HStack(alignment: .top, spacing: 14) {
        Image(systemName: systemImage)
            .font(.system(size: 18, weight: .medium))
            .foregroundStyle(AppPalette.navy)
            .frame(width: 22, height: 22)

        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppPalette.ink)

                Spacer()

                if let value, !value.isEmpty {
                    Text(value)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }

            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 16)
}

@MainActor
private struct CreatorActionRow: View {
    let systemImage: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(AppPalette.navy)
                .frame(width: 22, height: 22)

            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppPalette.ink)

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .contentShape(Rectangle())
    }
}

@MainActor
private struct CreatorDivider: View {
    var body: some View {
        Rectangle()
            .fill(AppPalette.line)
            .frame(height: 1)
            .padding(.leading, 52)
    }
}

@MainActor
private func creatorField(
    _ title: String,
    text: Binding<String>,
    capitalization: TextInputAutocapitalization = .sentences,
    keyboard: UIKeyboardType = .default,
    disableAutocorrection: Bool = false
) -> some View {
    VStack(alignment: .leading, spacing: 8) {
        Text(title)
            .font(AppTypography.label)
            .foregroundStyle(.secondary)

        TextField(title, text: text)
            .textInputAutocapitalization(capitalization)
            .keyboardType(keyboard)
            .autocorrectionDisabled(disableAutocorrection)
            .appFieldStyle()
    }
}

@MainActor
private func creatorMenuField<MenuContent: View>(
    _ title: String,
    currentValue: String,
    @ViewBuilder content: () -> MenuContent
) -> some View {
    VStack(alignment: .leading, spacing: 8) {
        Text(title)
            .font(AppTypography.label)
            .foregroundStyle(.secondary)

        Menu {
            content()
        } label: {
            HStack {
                Text(currentValue)
                    .foregroundStyle(AppPalette.ink)
                Spacer()
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(AppPalette.surfaceRaised)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(AppPalette.line, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
    }
}

@MainActor
private func creatorTextEditor(
    _ title: String,
    text: Binding<String>,
    prompt: String
) -> some View {
    VStack(alignment: .leading, spacing: 8) {
        Text(title)
            .font(AppTypography.label)
            .foregroundStyle(.secondary)

        ZStack(alignment: .topLeading) {
            if text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(prompt)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 16)
            }

            TextEditor(text: text)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 120)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .foregroundStyle(AppPalette.ink)
                .background(Color.clear)
        }
        .background(AppPalette.surfaceRaised)
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(AppPalette.line, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
