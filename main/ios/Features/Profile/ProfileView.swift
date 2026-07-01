import SwiftUI

struct ProfileView: View {
    private enum ActiveSheet: String, Identifiable, Hashable {
        case editAccount
        case creatorApplication
        case creatorStudio

        var id: String { rawValue }
    }

    @ObservedObject var session: AppSession
    @State private var activeSheet: ActiveSheet?
    @State private var activePolicy: PolicyDocumentKind?
    @State private var showingPublicProfile = false
    @State private var activeFollowList: FollowListPresentation?
    @State private var searchText = ""

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                if !session.profile.hasCompletedOnboarding || !session.profile.hasCompletedAccountSetup {
                    SettingsStatusBanner(
                        title: "Required account details are still missing",
                        detail: "Open Account details and complete every required field so recommendations, syncing, and account access stay consistent."
                    )
                }

                SettingsSearchBar(text: $searchText)

                SettingsGroup(
                    title: "Your account",
                    items: filteredItems(for: accountItems)
                )

                SettingsGroup(
                    title: "How Pathivon works for you",
                    items: filteredItems(for: recommendationItems)
                )

                SettingsGroup(
                    title: "Trusted voices",
                    items: filteredItems(for: creatorItems)
                )

                SettingsGroup(
                    title: "Privacy and data",
                    items: filteredItems(for: privacyItems)
                )

                SettingsGroup(
                    title: "Policies and safety",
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
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 108)
        }
        .navigationTitle("Settings and activity")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .screenBackground()
        .navigationDestination(item: $activeSheet) { sheet in
            switch sheet {
            case .editAccount:
                AccountEditorView(
                    session: session,
                    profile: session.profile,
                    onSave: { updatedProfile in
                        session.updateProfile(updatedProfile)
                    }
                )
            case .creatorApplication:
                CreatorApplicationView(session: session)
            case .creatorStudio:
                CreatorStudioView(session: session)
            }
        }
        .navigationDestination(item: $activePolicy) { policy in
            PolicyDocumentView(document: policy)
        }
        .navigationDestination(isPresented: $showingPublicProfile) {
            if let authUserID = session.currentAuthUserID {
                PublicStudentProfileView(session: session, authUserID: authUserID)
            }
        }
        .navigationDestination(item: $activeFollowList) { presentation in
            FollowListView(session: session, presentation: presentation)
        }
    }

    private var accountItems: [SettingsItem] {
        [
            SettingsItem(
                title: "Account details",
                subtitle: "Preferred name, username, school email, date of birth, and home location.",
                value: session.profile.displayName,
                systemImage: "person.circle",
                action: {
                    activeSheet = .editAccount
                }
            ),
            SettingsItem(
                title: "Username",
                subtitle: usernameSubtitle,
                value: usernameValue,
                systemImage: "at"
            ),
            SettingsItem(
                title: "Public profile",
                subtitle: "See the student-facing profile with followers, following, comments, and reposts.",
                value: "Preview",
                systemImage: "person.text.rectangle",
                action: {
                    showingPublicProfile = true
                }
            ),
            SettingsItem(
                title: "Verified school",
                subtitle: verifiedSchoolSubtitle,
                value: session.profile.isSchoolVerified ? "Verified" : "Pending",
                systemImage: "building.columns"
            )
        ]
    }

    private var recommendationItems: [SettingsItem] {
        [
            SettingsItem(
                title: "Recommendation inputs",
                subtitle: "School, year, major, goal, and location settings affecting your decision engine.",
                value: "\(session.profile.decisionSummary.count) active",
                systemImage: "slider.horizontal.3",
                action: {
                    activeSheet = .editAccount
                }
            ),
            SettingsItem(
                title: "Recommendation history",
                subtitle: "Historical runs showing how your best path changed over time.",
                value: "\(session.recommendationRuns.count)",
                systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90"
            ),
            SettingsItem(
                title: "Saved scenarios",
                subtitle: "Scenarios you kept for later review and comparison.",
                value: "\(session.savedScenarios.count)",
                systemImage: "bookmark"
            ),
            SettingsItem(
                title: "Followers",
                subtitle: "Students currently following your public profile.",
                value: currentUserID.map { "\(session.studentFollowerCount(for: $0.uuidString))" } ?? "0",
                systemImage: "person.2.wave.2",
                action: {
                    guard let currentUserID else { return }
                    activeFollowList = .studentFollowers(
                        authUserID: currentUserID,
                        title: "\(publicProfileDisplayName) followers"
                    )
                }
            ),
            SettingsItem(
                title: "Following",
                subtitle: "Students and trusted voices you currently follow.",
                value: currentUserID.map { "\(session.followingCount(for: $0.uuidString))" } ?? "0",
                systemImage: "person.2"
                ,
                action: {
                    guard let currentUserID else { return }
                    activeFollowList = .studentFollowing(
                        authUserID: currentUserID,
                        title: "\(publicProfileDisplayName) follows"
                    )
                }
            ),
            SettingsItem(
                title: "Saved feed items",
                subtitle: "Market updates and trusted-voice posts you saved for later.",
                value: "\(session.savedContentCount)",
                systemImage: "tray.full"
            )
        ]
    }

    private var creatorItems: [SettingsItem] {
        var items = [
            SettingsItem(
                title: creatorApplicationTitle,
                subtitle: creatorApplicationSubtitle,
                value: creatorApplicationValue,
                systemImage: "megaphone",
                action: {
                    activeSheet = .creatorApplication
                }
            )
        ]

        if session.creatorApplication?.canPublish == true {
            items.append(
                SettingsItem(
                    title: "Creator studio",
                    subtitle: "Draft a trusted-voice post and send it into Pathivon review.",
                    value: "Publish",
                    systemImage: "square.and.pencil",
                    action: {
                        activeSheet = .creatorStudio
                    }
                )
            )
        }

        return items
    }

    private var privacyItems: [SettingsItem] {
        [
            SettingsItem(
                title: "School verification",
                subtitle: "Academic email verification and institution-based access state.",
                value: session.profile.isSchoolVerified ? "On" : "Pending",
                systemImage: "checkmark.shield"
            ),
            SettingsItem(
                title: "Cloud storage",
                subtitle: "Profile, recommendation history, and saved scenarios sync while signed in.",
                value: "Supabase",
                systemImage: "externaldrive"
            )
        ]
    }

    private var policyItems: [SettingsItem] {
        [
            SettingsItem(
                title: "Community guidelines",
                subtitle: "Behavior, comment standards, report categories, and trust rules for Pathivon users.",
                value: "Read",
                systemImage: "person.3",
                action: {
                    activePolicy = .communityGuidelines
                }
            ),
            SettingsItem(
                title: "Terms of service",
                subtitle: "Eligibility, account rules, moderation rights, and platform-use conditions.",
                value: "Read",
                systemImage: "doc.text",
                action: {
                    activePolicy = .termsOfService
                }
            ),
            SettingsItem(
                title: "Privacy overview",
                subtitle: "How Pathivon handles account, moderation, and participation data.",
                value: "Read",
                systemImage: "hand.raised",
                action: {
                    activePolicy = .privacyOverview
                }
            ),
            SettingsItem(
                title: "Moderation and enforcement",
                subtitle: "How reports, review, restrictions, suspensions, and appeals are expected to work.",
                value: "Read",
                systemImage: "shield.lefthalf.filled",
                action: {
                    activePolicy = .moderationPolicy
                }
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
                title: "App version surface",
                subtitle: "Deterministic recommendation engine release line.",
                value: "MVP v1",
                systemImage: "gearshape.2"
            )
        ]
    }

    private var sessionItems: [SettingsItem] {
        [
            SettingsItem(
                title: "Sign out",
                subtitle: "End your current session on this device.",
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

    private var usernameValue: String {
        let username = session.profile.username.trimmingCharacters(in: .whitespacesAndNewlines)
        return username.isEmpty ? "Not set" : "@\(username)"
    }

    private var currentUserID: UUID? {
        session.currentAuthUserID
    }

    private var publicProfileDisplayName: String {
        let preferredName = session.profile.preferredName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !preferredName.isEmpty {
            return preferredName
        }

        let displayName = session.profile.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !displayName.isEmpty {
            return displayName
        }

        return "Student"
    }

    private var usernameSubtitle: String {
        let preferredName = session.profile.preferredName.trimmingCharacters(in: .whitespacesAndNewlines)
        return preferredName.isEmpty ? "Account handle and preferred name." : "Preferred name: \(preferredName)"
    }

    private var verifiedSchoolSubtitle: String {
        let school = session.profile.verifiedSchoolName.trimmingCharacters(in: .whitespacesAndNewlines)
        return school.isEmpty ? "No verified school selected." : school
    }

    private var creatorApplicationTitle: String {
        if session.creatorApplication?.isVerifiedCreator == true && session.creatorApplication?.canPublish == true {
            return "Trusted voice status"
        }
        return "Trusted voice application"
    }

    private var creatorApplicationSubtitle: String {
        guard let application = session.creatorApplication else {
            return "Apply to become a verified Pathivon voice before you can publish posts or studies."
        }

        if application.isVerifiedCreator && application.canPublish {
            return "Your creator profile is approved and can publish trusted-voice posts."
        }

        if !application.reviewerNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return application.reviewerNotes
        }

        switch application.status {
        case .submitted:
            return "Your application has been submitted and is waiting for review."
        case .inReview:
            return "Your application is being reviewed by Pathivon."
        case .approved:
            return "Your application is approved."
        case .rejected:
            return "Revise your details and resubmit when you are ready."
        case .withdrawn:
            return "Your creator application is currently withdrawn."
        }
    }

    private var creatorApplicationValue: String? {
        session.creatorApplication?.status.title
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

private struct SettingsItem: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let value: String?
    let systemImage: String
    var isDestructive = false
    var action: (() -> Void)? = nil
}

private struct SettingsStatusBanner: View {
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
                .fill(AppPalette.line)
                .frame(height: 1)
        }
    }
}

private struct SettingsSearchBar: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            TextField("Search", text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .foregroundStyle(AppPalette.ink)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(AppPalette.surfaceRaised)
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AppPalette.line, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

private struct SettingsGroup: View {
    let title: String
    let items: [SettingsItem]

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(title)
                    .font(AppTypography.label)
                    .foregroundStyle(.secondary)

                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        SettingsRow(item: item)

                        if index < items.count - 1 {
                            Rectangle()
                                .fill(AppPalette.line)
                                .frame(height: 1)
                                .padding(.leading, 48)
                        }
                    }
                }
            }
        }
    }
}

private struct SettingsRow: View {
    let item: SettingsItem

    var body: some View {
        Button {
            item.action?()
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: item.systemImage)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(item.isDestructive ? .red : AppPalette.ink)
                    .frame(width: 24, height: 24)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                        .foregroundStyle(item.isDestructive ? Color.red : AppPalette.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Text(item.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                HStack(spacing: 8) {
                    if let value = item.value, !value.isEmpty {
                        Text(value)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    if item.action != nil {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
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

private struct CreatorApplicationView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    @State private var draft: CreatorApplicationDraft
    @State private var localMessage: String?
    @State private var acceptedCreatorStandards = false
    @State private var acceptedTerms = false
    @State private var activePolicy: PolicyDocumentKind?

    init(session: AppSession) {
        self.session = session
        if let application = session.creatorApplication {
            _draft = State(initialValue: CreatorApplicationDraft(
                requestedHandle: application.requestedHandle,
                displayName: application.displayName,
                roleTitle: application.roleTitle,
                organization: application.organization,
                applicationBio: application.applicationBio,
                websiteURL: application.websiteURL,
                credentialSummary: application.credentialSummary,
                evidenceLinksText: application.evidenceLinks.joined(separator: "\n")
            ))
        } else {
            let defaultDisplayName = [session.profile.firstName, session.profile.lastName]
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")

            _draft = State(initialValue: CreatorApplicationDraft(
                requestedHandle: session.profile.username,
                displayName: defaultDisplayName,
                roleTitle: "",
                organization: "",
                applicationBio: "",
                websiteURL: "",
                credentialSummary: "",
                evidenceLinksText: ""
            ))
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    if let application = session.creatorApplication {
                        creatorStatusBanner(for: application)
                    }

                    if let localMessage {
                        Text(localMessage)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }

                    creatorSection(
                        eyebrow: "Trusted voices",
                        title: "Application",
                        fields: {
                            creatorField("Requested handle", text: $draft.requestedHandle, capitalization: .never)
                            creatorField("Display name", text: $draft.displayName)
                            creatorField("Role title", text: $draft.roleTitle)
                            creatorField("Organization / publication", text: $draft.organization)
                            creatorField("Website or profile link", text: $draft.websiteURL, capitalization: .never, keyboard: .URL)
                        }
                    )

                    creatorSection(
                        eyebrow: "Credibility",
                        title: "Why users should trust you",
                        fields: {
                            creatorTextEditor(
                                "Application bio",
                                text: $draft.applicationBio,
                                prompt: "Explain what you cover, who you help, and why your voice belongs on Pathivon."
                            )
                            creatorTextEditor(
                                "Credential summary",
                                text: $draft.credentialSummary,
                                prompt: "List your relevant experience, role, credentials, or research background."
                            )
                            creatorTextEditor(
                                "Evidence links",
                                text: $draft.evidenceLinksText,
                                prompt: "One URL per line for a faculty page, LinkedIn, publications, portfolio, or other proof."
                            )
                        }
                    )

                    creatorSection(
                        eyebrow: "Policies",
                        title: "Publishing acknowledgments",
                        fields: {
                            PolicyAcknowledgmentToggle(
                                isOn: $acceptedCreatorStandards,
                                text: "I have read the Creator Standards and understand that verified creators are held to stricter publishing and disclosure expectations."
                            )

                            PolicyAcknowledgmentToggle(
                                isOn: $acceptedTerms,
                                text: "I agree to the Terms of Service and understand that creator access and verification can be restricted or revoked."
                            )

                            PolicyInlineLinks(links: [
                                (.creatorStandards, { activePolicy = .creatorStandards }),
                                (.communityGuidelines, { activePolicy = .communityGuidelines }),
                                (.termsOfService, { activePolicy = .termsOfService })
                            ])
                        }
                    )
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 36)
            }
            .navigationBarBackButtonHidden()
            .enablesInteractivePopGesture()
            .directoryBackButton(color: AppPalette.ink) { dismiss() }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(submitButtonTitle) {
                        submit()
                    }
                    .disabled(!canSubmit)
                    .foregroundStyle(AppPalette.navy)
                }
            }
            .screenBackground()
        }
        .navigationDestination(item: $activePolicy) { policy in
            PolicyDocumentView(document: policy)
        }
    }

    private var canSubmit: Bool {
        !session.isSubmittingCreatorApplication &&
            !normalizedHandle.isEmpty &&
            !draft.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.roleTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.organization.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.applicationBio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.credentialSummary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            acceptedCreatorStandards &&
            acceptedTerms
    }

    private var normalizedHandle: String {
        AppSession.normalizedUsername(from: draft.requestedHandle.replacingOccurrences(of: "@", with: ""))
    }

    private var submitButtonTitle: String {
        session.isSubmittingCreatorApplication ? "Submitting..." : "Submit"
    }

    @ViewBuilder
    private func creatorStatusBanner(for application: CreatorApplicationSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(application.isVerifiedCreator && application.canPublish ? "Trusted voice approved" : "Application status: \(application.status.title)")
                .font(AppTypography.bodyStrong)
                .foregroundStyle(AppPalette.ink)

            if !application.reviewerNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(application.reviewerNotes)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if application.isVerifiedCreator && application.canPublish {
                Text("Your account can publish verified posts into the Trusted voices feed.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 14)
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(application.isVerifiedCreator && application.canPublish ? AppPalette.navy : Color.orange)
                .frame(width: 3)
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(AppPalette.line)
                .frame(height: 1)
        }
    }

    @ViewBuilder
    private func creatorSection<Fields: View>(
        eyebrow: String,
        title: String,
        @ViewBuilder fields: () -> Fields
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionEyebrow(text: eyebrow)
            Text(title)
                .font(AppTypography.sectionTitle)
                .foregroundStyle(AppPalette.ink)
            VStack(spacing: 12) {
                fields()
            }
        }
        .padding(16)
        .background(AppPalette.surfaceRaised)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    @ViewBuilder
    private func creatorField(
        _ title: String,
        text: Binding<String>,
        capitalization: TextInputAutocapitalization = .words,
        keyboard: UIKeyboardType = .default
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(AppTypography.label)
                .foregroundStyle(.secondary)

            TextField(title, text: text)
                .textInputAutocapitalization(capitalization)
                .keyboardType(keyboard)
                .autocorrectionDisabled()
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(AppPalette.surfaceRaised)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(AppPalette.line, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .foregroundStyle(AppPalette.ink)
        }
    }

    @ViewBuilder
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
                    .frame(minHeight: 128)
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

    private func submit() {
        localMessage = nil
        guard canSubmit else {
            localMessage = "Complete every required field and accept the creator standards and terms before submitting."
            return
        }

        draft.requestedHandle = normalizedHandle

        Task {
            await session.submitCreatorApplication(draft)
            dismiss()
        }
    }
}

private struct CreatorStudioView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    @State private var draft = CreatorPostDraft()
    @State private var localMessage: String?
    @State private var activePolicy: PolicyDocumentKind?

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    creatorSection(
                        eyebrow: "Trusted voices",
                        title: "Post details",
                        fields: {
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
                            creatorField("Source link (optional)", text: $draft.sourceURL, capitalization: .never, keyboard: .URL)
                            creatorField("Linked study title (optional)", text: $draft.linkedStudyTitle)
                            creatorField("Linked study URL (optional)", text: $draft.linkedStudyURL, capitalization: .never, keyboard: .URL)
                        }
                    )

                    creatorSection(
                        eyebrow: "Content",
                        title: "What users will read",
                        fields: {
                            creatorTextEditor(
                                "Excerpt",
                                text: $draft.excerpt,
                                prompt: "Write the short summary that should appear in the Trusted voices feed."
                            )
                            creatorTextEditor(
                                "Body",
                                text: $draft.body,
                                prompt: "Write the full post body or structured insight you want Pathivon to review."
                            )
                            creatorTextEditor(
                                "Topic tags",
                                text: $draft.tagsText,
                                prompt: "Comma-separated tags such as planning, job-market, engineering, graduate-school."
                            )
                            creatorTextEditor(
                                "Media attachments",
                                text: $draft.mediaAttachmentsText,
                                prompt: "One per line: image|https://..., gif|https://..., or video|https://...|thumbnail-url"
                            )
                        }
                    )

                    if let localMessage {
                        Text(localMessage)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }

                    creatorSection(
                        eyebrow: "Policy reminder",
                        title: "Before you publish",
                        fields: {
                            Text("By submitting, you confirm this post follows Pathivon Creator Standards and Community Guidelines.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)

                            PolicyInlineLinks(links: [
                                (.creatorStandards, { activePolicy = .creatorStandards }),
                                (.communityGuidelines, { activePolicy = .communityGuidelines })
                            ])
                        }
                    )
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 36)
            }
            .navigationBarBackButtonHidden()
            .enablesInteractivePopGesture()
            .directoryBackButton(color: AppPalette.ink) { dismiss() }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(session.isSubmittingCreatorPost ? "Submitting..." : "Submit") {
                        submit()
                    }
                    .disabled(!canSubmit)
                    .foregroundStyle(AppPalette.navy)
                }
            }
            .screenBackground()
        }
        .navigationDestination(item: $activePolicy) { policy in
            PolicyDocumentView(document: policy)
        }
    }

    private var canSubmit: Bool {
        !session.isSubmittingCreatorPost &&
            !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.excerpt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.tags.isEmpty
    }

    private func submit() {
        localMessage = nil
        guard canSubmit else {
            localMessage = "Complete title, excerpt, body, and at least one tag before submitting."
            return
        }

        Task {
            await session.submitCreatorPost(draft)
            dismiss()
        }
    }

    @ViewBuilder
    private func creatorSection<Fields: View>(
        eyebrow: String,
        title: String,
        @ViewBuilder fields: () -> Fields
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionEyebrow(text: eyebrow)
            Text(title)
                .font(AppTypography.sectionTitle)
                .foregroundStyle(AppPalette.ink)
            VStack(spacing: 12) {
                fields()
            }
        }
        .padding(16)
        .background(AppPalette.surfaceRaised)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    @ViewBuilder
    private func creatorField(
        _ title: String,
        text: Binding<String>,
        capitalization: TextInputAutocapitalization = .words,
        keyboard: UIKeyboardType = .default
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(AppTypography.label)
                .foregroundStyle(.secondary)

            TextField(title, text: text)
                .textInputAutocapitalization(capitalization)
                .keyboardType(keyboard)
                .autocorrectionDisabled()
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(AppPalette.surfaceRaised)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(AppPalette.line, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .foregroundStyle(AppPalette.ink)
        }
    }

    @ViewBuilder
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
                    Text(currentValue.isEmpty ? title : currentValue)
                        .foregroundStyle(currentValue.isEmpty ? .secondary : AppPalette.ink)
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

    @ViewBuilder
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
                    .frame(minHeight: 128)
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
}

enum PolicyDocumentKind: String, Identifiable, Hashable {
    case communityGuidelines
    case creatorStandards
    case termsOfService
    case privacyOverview
    case moderationPolicy

    var id: String { rawValue }

    var title: String {
        switch self {
        case .communityGuidelines: return "Community Guidelines"
        case .creatorStandards: return "Creator Standards"
        case .termsOfService: return "Terms of Service"
        case .privacyOverview: return "Privacy Overview"
        case .moderationPolicy: return "Moderation and Enforcement"
        }
    }

    var eyebrow: String {
        switch self {
        case .communityGuidelines: return "SAFETY"
        case .creatorStandards: return "PUBLISHING"
        case .termsOfService: return "TERMS"
        case .privacyOverview: return "PRIVACY"
        case .moderationPolicy: return "ENFORCEMENT"
        }
    }

    var summary: String {
        switch self {
        case .communityGuidelines:
            return "These rules define acceptable behavior for comments, creator posts, reposts, profile content, and reports across Pathivon."
        case .creatorStandards:
            return "Verified creators are held to stronger standards around identity, sourcing, disclosure, and student trust."
        case .termsOfService:
            return "These terms govern account eligibility, platform use, moderation rights, and creator access conditions."
        case .privacyOverview:
            return "This overview explains the kinds of account, participation, and moderation data Pathivon handles."
        case .moderationPolicy:
            return "This policy explains how reports, automated signals, human review, enforcement levels, and appeals are expected to work."
        }
    }

    var sections: [(String, [String])] {
        switch self {
        case .communityGuidelines:
            return [
                ("Core expectations", [
                    "Communicate honestly and respectfully.",
                    "Keep content relevant to education, careers, and student decision-making.",
                    "Respect privacy, consent, and intellectual property."
                ]),
                ("Not allowed", [
                    "Harassment, hate, threats, or targeted abuse.",
                    "Impersonation, fake credentials, fabricated evidence, or deceptive claims.",
                    "Spam, manipulation, and harmful misinformation."
                ]),
                ("How it affects the app", [
                    "Comment moderation and report reasons map directly to these categories.",
                    "Violations can lead to warnings, removals, restrictions, or bans."
                ])
            ]
        case .creatorStandards:
            return [
                ("Creator obligations", [
                    "Represent identity, role, and organization accurately.",
                    "Disclose material conflicts of interest when relevant.",
                    "Avoid overstating certainty or guarantees to students."
                ]),
                ("Evidence and sourcing", [
                    "Use source-backed claims for admissions, earnings, labor-market, licensure, and policy statements.",
                    "Do not fabricate studies or distort evidence."
                ]),
                ("How it affects the app", [
                    "Creator applications, verification, publishing review, and trust decisions use these standards.",
                    "Violations can remove publishing rights or verification."
                ])
            ]
        case .termsOfService:
            return [
                ("Account and eligibility", [
                    "Users must provide accurate account information.",
                    "Pathivon may set minimum age and access eligibility rules."
                ]),
                ("Platform rights", [
                    "Pathivon may moderate, remove, restrict, suspend, or terminate accounts and content.",
                    "Creator access is conditional and can be revoked."
                ]),
                ("How it affects the app", [
                    "Signup, creator application, and admin enforcement all rely on these terms."
                ])
            ]
        case .privacyOverview:
            return [
                ("What Pathivon may handle", [
                    "Account data such as email, profile details, and school information.",
                    "Participation data such as follows, saves, comments, reports, and creator submissions.",
                    "Moderation and review data related to safety and enforcement."
                ]),
                ("How it affects the app", [
                    "This informs signup disclosures, moderation records, and creator verification handling."
                ])
            ]
        case .moderationPolicy:
            return [
                ("Moderation inputs", [
                    "User reports, automated detection, human review, and proactive trust review may all contribute."
                ]),
                ("Enforcement ladder", [
                    "No action, warning, content restriction, feature restriction, suspension, and permanent removal.",
                    "Creator penalties can also include verification removal or publishing lock."
                ]),
                ("How it affects the app", [
                    "Admin actions, report queues, and future appeals should map to these enforcement levels."
                ])
            ]
        }
    }
}

struct PolicyDocumentView: View {
    let document: PolicyDocumentKind
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    SectionEyebrow(text: document.eyebrow)
                    Text(document.title)
                        .font(AppTypography.screenTitle)
                        .foregroundStyle(AppPalette.ink)
                    Text(document.summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                ForEach(Array(document.sections.enumerated()), id: \.offset) { _, section in
                    VStack(alignment: .leading, spacing: 12) {
                        Text(section.0)
                            .font(AppTypography.sectionTitle)
                            .foregroundStyle(AppPalette.ink)

                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(section.1, id: \.self) { line in
                                HStack(alignment: .top, spacing: 10) {
                                    Circle()
                                        .fill(AppPalette.navy)
                                        .frame(width: 6, height: 6)
                                        .padding(.top, 7)
                                    Text(line)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                    .padding(16)
                    .background(AppPalette.surfaceRaised)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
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

struct PolicyAcknowledgmentToggle: View {
    @Binding var isOn: Bool
    let text: String
    var markdownText: String? = nil
    var links: [(String, () -> Void)] = []
    var onOpenLink: ((URL) -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button {
                isOn.toggle()
            } label: {
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(isOn ? AppPalette.navy : .secondary)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: links.isEmpty ? 0 : 6) {
                if let markdownText {
                    Text(.init(markdownText))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .tint(AppPalette.navy)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .environment(\.openURL, OpenURLAction { url in
                            onOpenLink?(url)
                            return .handled
                        })
                        .onTapGesture {
                            isOn.toggle()
                        }
                } else {
                    Text(text)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .onTapGesture {
                            isOn.toggle()
                        }
                }

                if !links.isEmpty {
                    HStack(spacing: 10) {
                        ForEach(Array(links.enumerated()), id: \.offset) { _, link in
                            Button(link.0) {
                                link.1()
                            }
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppPalette.navy)
                        }
                    }
                }
            }

            Spacer(minLength: 0)
        }
    }
}

struct PolicyInlineLinks: View {
    let links: [(PolicyDocumentKind, () -> Void)]

    var body: some View {
        HStack(spacing: 10) {
            ForEach(Array(links.enumerated()), id: \.offset) { _, link in
                Button(link.0.title) {
                    link.1()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppPalette.navy)
            }
        }
    }
}

private struct AccountEditorView: View {
    private enum Field: Hashable {
        case school
        case homeCity
        case currentMajor
        case alternateMajor
        case additionalAlternateMajor(Int)
    }

    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    @State private var draft: StudentProfile
    @State private var homeCityOptions: [String]
    @State private var isLoadingHomeCities = false
    @State private var attemptedExit = false
    @State private var moderationMessage: String?
    @FocusState private var focusedField: Field?
    let onSave: (StudentProfile) -> Void
    private let homeLocationService: HomeLocationServicing
    private static let maxAlternatePathCount = 4
    private static let maxAdditionalAlternatePaths = maxAlternatePathCount - 1

    init(
        session: AppSession,
        profile: StudentProfile,
        homeLocationService: HomeLocationServicing = CollegeScorecardLocationService(),
        onSave: @escaping (StudentProfile) -> Void
    ) {
        self.session = session
        var cappedProfile = profile
        if cappedProfile.additionalPaths.count > Self.maxAdditionalAlternatePaths {
            cappedProfile.additionalPaths = Array(cappedProfile.additionalPaths.prefix(Self.maxAdditionalAlternatePaths))
        }
        if cappedProfile.additionalPathTypes.count > cappedProfile.additionalPaths.count {
            cappedProfile.additionalPathTypes = Array(cappedProfile.additionalPathTypes.prefix(cappedProfile.additionalPaths.count))
        }
        _draft = State(initialValue: cappedProfile)
        _homeCityOptions = State(initialValue: [])
        self.homeLocationService = homeLocationService
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        if !canExitEditor {
                            Text("Fill every required field before leaving account details.")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.orange)

                            Text("Required fields include account basics, school context, and recommendation inputs.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        if let moderationMessage {
                            Text(moderationMessage)
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }

                    editorSection(
                        eyebrow: "Account",
                        title: "Identity",
                        fields: {
                            editorField("Preferred name", text: $draft.preferredName)
                            editorField(
                                "Username",
                                text: $draft.username,
                                capitalization: .never,
                                disableAutocorrection: true
                            )
                            editorField("First name", text: $draft.firstName)
                            editorField("Last name", text: $draft.lastName)
                            editorField(
                                "Middle initial",
                                text: Binding(
                                    get: { draft.middleInitial },
                                    set: { draft.middleInitial = String($0.prefix(1)).uppercased() }
                                )
                            )
                        }
                    )

                    editorSection(
                        eyebrow: "Personal",
                        title: "Personal details",
                        fields: {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Date of birth")
                                    .font(AppTypography.label)
                                    .foregroundStyle(.secondary)

                                DatePicker(
                                    "",
                                    selection: Binding(
                                        get: { draft.dateOfBirth ?? .now },
                                        set: { draft.dateOfBirth = $0 }
                                    ),
                                    displayedComponents: .date
                                )
                                .datePickerStyle(.compact)
                                .labelsHidden()
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .background(AppPalette.surfaceRaised)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(AppPalette.line, lineWidth: 1)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }

                            editorField(
                                "School email",
                                text: $draft.schoolEmail,
                                capitalization: .never,
                                keyboard: .emailAddress,
                                disableAutocorrection: true
                            )
                            editorSelectionField(
                                "Home state",
                                text: $draft.homeState,
                                suggestions: OnboardingOptions.states,
                                onSelect: { value in
                                    if draft.homeState != value {
                                        draft.homeCity = ""
                                        homeCityOptions = []
                                    }
                                    draft.homeState = value
                                    focusedField = nil
                                    Task {
                                        await loadHomeCities(for: value)
                                    }
                                }
                            )
                            editorSuggestionField(
                                "Home city",
                                text: $draft.homeCity,
                                suggestions: filteredSuggestions(
                                    query: draft.homeCity,
                                    in: homeCityOptions
                                ),
                                focusedCase: .homeCity,
                                isDisabled: homeCityFieldDisabled
                            )

                            if homeCityFieldDisabled {
                                Text("Select a home state first.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else if isLoadingHomeCities {
                                HStack(spacing: 10) {
                                    ProgressView()
                                        .tint(AppPalette.navy)
                                    Text("Loading city matches for \(draft.homeState)...")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    )

                    editorSection(
                        eyebrow: "Recommendation",
                        title: "Recommendation inputs",
                        fields: {
                            editorSuggestionField(
                                "School",
                                text: $draft.school,
                                suggestions: filteredSuggestions(
                                    query: draft.school,
                                    in: session.schoolOptions
                                ),
                                focusedCase: .school,
                                onSelect: { value in
                                    handleSchoolSelection(value)
                                }
                            )
                            editorSelectionField(
                                "Current year in school",
                                text: $draft.standing,
                                suggestions: OnboardingOptions.schoolYears
                            )
                            editorSelectionField(
                                "Expected graduation year",
                                text: $draft.graduationYear,
                                suggestions: OnboardingOptions.graduationYears
                            )
                            editorMenuField(
                                "Academic starting point",
                                currentValue: draft.academicStartingPoint?.title ?? ""
                            ) {
                                ForEach(AcademicStartingPoint.allCases, id: \.self) { option in
                                    Button(option.title) {
                                        draft.academicStartingPoint = option
                                        if !draft.requiresCurrentMajor {
                                            draft.currentMajor = nil
                                        }
                                    }
                                }
                            }
                            editorSuggestionField(
                                "Current major",
                                text: Binding(
                                    get: { draft.currentMajor ?? "" },
                                    set: { draft.currentMajor = $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
                                ),
                                suggestions: filteredSuggestions(
                                    query: draft.currentMajorValue,
                                    in: session.majorOptions
                                ),
                                focusedCase: .currentMajor
                            )
                            editorMenuField(
                                "Alternate path type",
                                currentValue: draft.alternatePathType.title
                            ) {
                                ForEach(AcademicPathType.allCases, id: \.self) { type in
                                    Button(type.title) {
                                        draft.alternatePathType = type
                                    }
                                }
                            }
                            editorSuggestionField(
                                "Alternate path",
                                text: $draft.alternateMajor,
                                suggestions: filteredSuggestions(
                                    query: draft.alternateMajor,
                                    in: availablePathSuggestions(
                                        for: draft.alternatePathType,
                                        excluding: [draft.currentMajorValue]
                                    )
                                ),
                                focusedCase: .alternateMajor
                            )
                            ForEach(draft.additionalPaths.indices, id: \.self) { index in
                                editorMenuField(
                                    "Alternate path \(index + 2) type",
                                    currentValue: additionalPathType(at: index).title
                                ) {
                                    ForEach(AcademicPathType.allCases, id: \.self) { type in
                                        Button(type.title) {
                                            updateAdditionalPathType(type, at: index)
                                        }
                                    }
                                }

                                editorSuggestionField(
                                    "Alternate path \(index + 2)",
                                    text: Binding(
                                        get: { additionalPath(at: index) },
                                        set: { updateAdditionalPath($0, at: index) }
                                    ),
                                    suggestions: filteredSuggestions(
                                        query: additionalPath(at: index),
                                        in: availablePathSuggestions(
                                            for: additionalPathType(at: index),
                                            excluding: alternatePathExclusions(upTo: index)
                                        )
                                    ),
                                    focusedCase: .additionalAlternateMajor(index)
                                )

                                Button {
                                    removeAdditionalPath(at: index)
                                    focusedField = nil
                                } label: {
                                    Label("Remove alternate path \(index + 2)", systemImage: "minus.circle")
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(.secondary)
                            }

                            if alternatePathCount < Self.maxAlternatePathCount {
                                Button {
                                    addAdditionalPath()
                                    focusedField = nil
                                } label: {
                                    Label("Add alternate path", systemImage: "plus.circle")
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(AppPalette.navy)
                            }
                            editorSelectionField(
                                "Primary goal",
                                text: $draft.primaryGoal,
                                suggestions: OnboardingOptions.primaryGoals
                            )
                            editorSelectionField(
                                "Preferred state",
                                text: $draft.preferredLocationState,
                                suggestions: OnboardingOptions.destinationStates
                            )
                            editorField("Preferred city", text: $draft.preferredLocationCity)
                        }
                    )
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 36)
            }
            .navigationBarBackButtonHidden()
            .enablesInteractivePopGesture()
            .directoryBackButton(color: AppPalette.ink) {
                focusedField = nil
                dismiss()
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        focusedField = nil
                        attemptedExit = true
                        moderationMessage = nil
                        if let blockedField = blockedFieldName {
                            moderationMessage = "Remove inappropriate language from the \(blockedField) before saving."
                            return
                        }
                        guard canExitEditor else {
                            return
                        }
                        onSave(draft)
                        dismiss()
                    }
                    .foregroundStyle(AppPalette.navy)
                }
            }
            .screenBackground()
        }
        .interactiveDismissDisabled(true)
        .task(id: draft.school) {
            let trimmedSchool = draft.school.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedSchool.isEmpty {
                await session.refreshMajors(for: trimmedSchool)
            }
        }
        .task(id: draft.homeState) {
            await loadHomeCitiesIfNeeded(for: draft.homeState)
        }
    }

    private var canExitEditor: Bool {
        draft.hasCompletedOnboarding && draft.hasCompletedAccountSetup
    }

    private var blockedFieldName: String? {
        AccountModeration.firstBlockedField(
            username: draft.username,
            preferredName: draft.preferredName,
            firstName: draft.firstName,
            lastName: draft.lastName,
            middleInitial: draft.middleInitial
        )
    }

    @ViewBuilder
    private func editorSection<Fields: View>(
        eyebrow: String,
        title: String,
        @ViewBuilder fields: () -> Fields
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionEyebrow(text: eyebrow)
            Text(title)
                .font(AppTypography.sectionTitle)
                .foregroundStyle(AppPalette.ink)
            VStack(spacing: 12) {
                fields()
            }
        }
        .padding(16)
        .background(AppPalette.surfaceRaised)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    @ViewBuilder
    private func editorField(
        _ title: String,
        text: Binding<String>,
        capitalization: TextInputAutocapitalization = .words,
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
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(AppPalette.surfaceRaised)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(AppPalette.line, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .foregroundStyle(AppPalette.ink)
        }
    }

    @ViewBuilder
    private func editorSelectionField(
        _ title: String,
        text: Binding<String>,
        suggestions: [String],
        onSelect: ((String) -> Void)? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(AppTypography.label)
                .foregroundStyle(.secondary)

            Menu {
                ForEach(suggestions, id: \.self) { suggestion in
                    Button(suggestion) {
                        text.wrappedValue = suggestion
                        onSelect?(suggestion)
                        focusedField = nil
                    }
                }
            } label: {
                HStack {
                    Text(text.wrappedValue.isEmpty ? title : text.wrappedValue)
                        .foregroundStyle(text.wrappedValue.isEmpty ? .secondary : AppPalette.ink)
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

    @ViewBuilder
    private func editorMenuField<MenuContent: View>(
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
                    Text(currentValue.isEmpty ? title : currentValue)
                        .foregroundStyle(currentValue.isEmpty ? .secondary : AppPalette.ink)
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

    @ViewBuilder
    private func editorSuggestionField(
        _ title: String,
        text: Binding<String>,
        suggestions: [String],
        focusedCase: Field,
        isDisabled: Bool = false,
        onSelect: ((String) -> Void)? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(AppTypography.label)
                .foregroundStyle(.secondary)

            TextField(title, text: text)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .disabled(isDisabled)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(AppPalette.surfaceRaised)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(AppPalette.line, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .foregroundStyle(AppPalette.ink)
                .focused($focusedField, equals: focusedCase)
                .opacity(isDisabled ? 0.55 : 1)

            if !isDisabled && focusedField == focusedCase && !suggestions.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(suggestions, id: \.self) { suggestion in
                            Button {
                                onSelect?(suggestion)
                                if onSelect == nil {
                                    text.wrappedValue = suggestion
                                }
                                focusedField = nil
                            } label: {
                                HStack {
                                    Text(suggestion)
                                        .foregroundStyle(AppPalette.ink)
                                    Spacer()
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if suggestion != suggestions.last {
                                Divider()
                            }
                        }
                    }
                }
                .frame(maxHeight: 220)
                .background(AppPalette.surfaceRaised)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }

    private func filteredSuggestions(query: String, in values: [String]) -> [String] {
        SuggestionMatcher.filteredSuggestions(query: query, in: values)
    }

    private func handleSchoolSelection(_ schoolName: String) {
        let normalizedSchoolName = SchoolDirectory.normalizedSchoolName(schoolName)
        guard normalizedSchoolName != draft.school else {
            return
        }

        draft.school = normalizedSchoolName
        draft.verifiedSchoolName = normalizedSchoolName
        draft.currentMajor = nil
        draft.alternateMajor = ""
        focusedField = nil

        Task {
            await session.refreshMajors(for: normalizedSchoolName)
        }
    }

    private var alternatePathCount: Int {
        (draft.alternateMajor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0 : 1) +
            draft.additionalPaths.count
    }

    private func additionalPath(at index: Int) -> String {
        guard draft.additionalPaths.indices.contains(index) else {
            return ""
        }
        return draft.additionalPaths[index]
    }

    private func additionalPathType(at index: Int) -> AcademicPathType {
        guard draft.additionalPathTypes.indices.contains(index) else {
            return .major
        }
        return draft.additionalPathTypes[index]
    }

    private func updateAdditionalPath(_ value: String, at index: Int) {
        guard draft.additionalPaths.indices.contains(index) else {
            return
        }
        draft.additionalPaths[index] = value
    }

    private func updateAdditionalPathType(_ value: AcademicPathType, at index: Int) {
        while draft.additionalPathTypes.count <= index {
            draft.additionalPathTypes.append(.major)
        }
        draft.additionalPathTypes[index] = value
    }

    private func addAdditionalPath() {
        guard alternatePathCount < Self.maxAlternatePathCount else {
            return
        }
        draft.additionalPaths.append("")
        draft.additionalPathTypes.append(.major)
    }

    private func removeAdditionalPath(at index: Int) {
        guard draft.additionalPaths.indices.contains(index) else {
            return
        }
        draft.additionalPaths.remove(at: index)
        if draft.additionalPathTypes.indices.contains(index) {
            draft.additionalPathTypes.remove(at: index)
        }
    }

    private func alternatePathExclusions(upTo index: Int) -> [String] {
        [draft.currentMajorValue, draft.alternateMajor] +
            Array(draft.additionalPaths.prefix(index))
    }

    private func availablePathSuggestions(
        for pathType: AcademicPathType,
        excluding values: [String]
    ) -> [String] {
        let excluded = Set(
            values
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { !$0.isEmpty }
        )

        let matchingTypeOptions = session.pathOptions.filter {
            !excluded.contains($0.label.lowercased()) &&
            $0.type == pathType
        }.map(\.label)

        if !matchingTypeOptions.isEmpty {
            return matchingTypeOptions
        }

        return session.pathOptions.filter {
            !excluded.contains($0.label.lowercased())
        }.map(\.label)
    }

    private var homeCityFieldDisabled: Bool {
        let trimmedState = draft.homeState.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedState.isEmpty || trimmedState.caseInsensitiveCompare("Out of country") == .orderedSame
    }

    private func loadHomeCitiesIfNeeded(for stateName: String) async {
        let trimmedState = stateName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedState.isEmpty else {
            homeCityOptions = []
            return
        }

        if trimmedState.caseInsensitiveCompare("Out of country") == .orderedSame {
            homeCityOptions = []
            return
        }

        if !homeCityOptions.isEmpty {
            return
        }

        await loadHomeCities(for: trimmedState)
    }

    private func loadHomeCities(for stateName: String) async {
        let trimmedState = stateName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedState.isEmpty else {
            homeCityOptions = []
            return
        }

        if trimmedState.caseInsensitiveCompare("Out of country") == .orderedSame {
            homeCityOptions = []
            return
        }

        isLoadingHomeCities = true
        defer { isLoadingHomeCities = false }

        do {
            homeCityOptions = try await homeLocationService.fetchCities(forState: trimmedState)
        } catch {
            homeCityOptions = []
        }
    }
}
