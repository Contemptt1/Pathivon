import SwiftUI

struct ProfileView: View {
    private enum ActiveSheet: String, Identifiable, Hashable {
        case editAccount
        case creatorApplication
        case creatorStudio

        var id: String { rawValue }
    }

    @ObservedObject var session: AppSession
    var topContentInset: CGFloat = 16
    @State private var activeSheet: ActiveSheet?
    @State private var activePolicy: PolicyDocumentKind?
    @State private var showingPublicProfile = false
    @State private var showingDataSources = false
    @State private var activeFollowList: FollowListPresentation?
    @State private var searchText = ""

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                profileHeader

                if !session.profile.hasCompletedPathFinderProfile || !session.profile.hasCompletedAccountSetup {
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
            .padding(.top, topContentInset)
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
        .navigationDestination(isPresented: $showingDataSources) {
            DataSourcesAttributionView()
        }
        .onAppear {
            #if DEBUG
            // Screenshot hook (same convention as -PathivonDebugInitialTab):
            // opens the attribution screen directly. Never ships: DEBUG-only.
            if ProcessInfo.processInfo.arguments.contains("-PathivonDebugOpenDataSources") {
                showingDataSources = true
            }
            if ProcessInfo.processInfo.arguments.contains("-PathivonDebugOpenCreatorApplication") {
                activeSheet = .creatorApplication
            }
            if ProcessInfo.processInfo.arguments.contains("-PathivonDebugOpenPublicProfile") {
                showingPublicProfile = true
            }
            #endif
        }
    }

    // MARK: Profile header — identity + decision-first snapshot (blueprint §3.11)

    private var profileHeader: some View {
        PDSProfileHeader(
            avatarImageData: session.profile.avatarImageData,
            initials: PDSAvatar.initials(from: publicProfileDisplayName),
            displayName: publicProfileDisplayName,
            handle: session.profile.username.trimmingCharacters(in: .whitespacesAndNewlines),
            stats: profileStats
        ) {
            VStack(alignment: .leading, spacing: PDS.Space.md) {
                decisionSnapshot

                HStack(spacing: PDS.Space.sm + 2) {
                    Button("Edit account") {
                        activeSheet = .editAccount
                    }
                    .pdsButton(.secondary, fullWidth: false)

                    Button("Preview public profile") {
                        showingPublicProfile = true
                    }
                    .pdsButton(.ghost, fullWidth: false)
                }
            }
        }
    }

    @ViewBuilder
    private var decisionSnapshot: some View {
        VStack(alignment: .leading, spacing: PDS.Space.xs + 2) {
            Text("YOUR DECISION SNAPSHOT")
                .font(PDS.TypeScale.label)
                .tracking(PDS.TypeScale.eyebrowTracking)
                .foregroundStyle(.secondary)

            if let scenario = session.currentScenario {
                Text(scenario.primaryRecommendation.label)
                    .font(PDS.TypeScale.bodyStrong)
                    .foregroundStyle(AppPalette.ink)
                Text("\(scenario.confidenceLabel) \(scenario.confidenceValue) • deterministic, data-weighted")
                    .font(PDS.TypeScale.callout)
                    .foregroundStyle(.secondary)
            } else {
                Text("No active recommendation yet")
                    .font(PDS.TypeScale.bodyStrong)
                    .foregroundStyle(AppPalette.ink)
                Text("Run the simulator to generate your first ranked path.")
                    .font(PDS.TypeScale.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.leading, 14)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(AppPalette.navy)
                .frame(width: 2)
        }
        .accessibilityElement(children: .combine)
    }

    private var profileStats: [PDSProfileStat] {
        [
            PDSProfileStat(value: "\(session.savedScenarios.count)", label: "Saved scenarios"),
            PDSProfileStat(value: "\(session.recommendationRuns.count)", label: "Runs"),
            PDSProfileStat(
                value: currentUserID.map { "\(session.followingCount(for: $0.uuidString))" } ?? "0",
                label: "Following",
                action: {
                    guard let currentUserID else { return }
                    activeFollowList = .studentFollowing(
                        authUserID: currentUserID,
                        title: "\(publicProfileDisplayName) follows"
                    )
                }
            )
        ]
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
                systemImage: "building.columns",
                badgeTone: session.profile.isSchoolVerified ? .positive : .warning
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
                systemImage: "checkmark.shield",
                badgeTone: session.profile.isSchoolVerified ? .positive : .warning
            ),
            SettingsItem(
                title: "Data sources & attribution",
                subtitle: "The public datasets behind Pathivon's figures — credits, licenses, and limitations.",
                value: "Read",
                systemImage: "checkmark.seal",
                action: {
                    showingDataSources = true
                }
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
