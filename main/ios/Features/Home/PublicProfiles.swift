import SwiftUI

// Public creator/student profiles and follow lists, extracted verbatim from
// HomeView.swift (2026-07-02 structure pass). Reached from Home, Explore,
// Profile, and the sidebar drawer.

struct PublicCreatorProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    let creator: DashboardCreatorProfile
    @State private var selectedStream: CreatorPublicStream = .posts
    @State private var activeFollowList: FollowListPresentation?

    private var creatorPosts: [DashboardContentMatch] {
        session.personalizedTrustedVoices()
            .filter { $0.post.creatorID == creator.id }
    }

    private var creatorReposts: [DashboardContentMatch] {
        session.personalizedTrustedVoices()
            .filter { session.hasReposted($0.post.id) && $0.post.creatorID == creator.id }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                creatorHeader
                    .padding(.horizontal, -20)

                publicCreatorSection(title: "Profile stream", eyebrow: "Content") {
                    CreatorPublicStreamPicker(selectedStream: $selectedStream)

                    switch selectedStream {
                    case .posts:
                        if creatorPosts.isEmpty {
                            PublicCreatorEmptyState(
                                title: "No posts yet",
                                detail: "Trusted-voice posts from this creator will appear here."
                            )
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(creatorPosts.enumerated()), id: \.element.id) { index, item in
                                    PublicCreatorPostRow(session: session, item: item)

                                    if index < creatorPosts.count - 1 {
                                        PublicCreatorDivider()
                                    }
                                }
                            }
                        }
                    case .replies:
                        PublicCreatorEmptyState(
                            title: "No replies yet",
                            detail: "Reply activity is not live yet. This tab will show creator responses once that layer exists."
                        )
                    case .reposts:
                        if creatorReposts.isEmpty {
                            PublicCreatorEmptyState(
                                title: "No reposts yet",
                                detail: "Reposted trusted-voice posts from this creator will appear here."
                            )
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(creatorReposts.enumerated()), id: \.element.id) { index, item in
                                    PublicCreatorPostRow(session: session, item: item)

                                    if index < creatorReposts.count - 1 {
                                        PublicCreatorDivider()
                                    }
                                }
                            }
                        }
                    }
                }

                publicCreatorSection(title: "Profile details", eyebrow: "Identity") {
                    VStack(spacing: 0) {
                        publicCreatorInfoRow(
                            systemImage: "building.2",
                            title: "Organization",
                            subtitle: creator.organization,
                            value: nil
                        )

                        PublicCreatorDivider()

                        publicCreatorInfoRow(
                            systemImage: "person.text.rectangle",
                            title: "Role",
                            subtitle: creator.roleTitle,
                            value: nil
                        )

                        PublicCreatorDivider()

                        publicCreatorInfoRow(
                            systemImage: "tag",
                            title: "Topics",
                            subtitle: creator.topicTags.joined(separator: ", "),
                            value: nil
                        )
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 0)
            .padding(.bottom, 36)
        }
        .navigationBarBackButtonHidden()
        .enablesInteractivePopGesture()
        .directoryBackButton(color: AppPalette.ink) { dismiss() }
        .navigationDestination(item: $activeFollowList) { presentation in
            FollowListView(session: session, presentation: presentation)
        }
        .toolbarBackground(.hidden, for: .navigationBar)
        .background(AppPalette.authHeroNavy.ignoresSafeArea())
    }

    private var creatorHeader: some View {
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

                    FollowPillButton(
                        isFollowing: session.isFollowingCreator(creator.id),
                        count: session.followerCount(for: creator.id)
                    ) {
                        Task { await session.toggleCreatorFollow(creatorID: creator.id) }
                    }

                    BlockIconButton {
                        Task { await session.blockCreator(creatorID: creator.id) }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(creator.displayName)
                            .font(.system(size: 30, weight: .bold))
                            .foregroundStyle(.white)

                        if creator.isVerified {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.84))
                        }
                    }

                    Text("@\(creator.handle)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.76))

                    Text(creator.summary)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.84))
                        .lineLimit(4)
                }

                HStack(spacing: 24) {
                    publicCreatorMetric(title: "Posts", value: "\(creatorPosts.count)")
                    publicCreatorMetric(title: "Followers", value: "\(session.followerCount(for: creator.id))") {
                        guard let creatorProfileID = UUID(uuidString: creator.id) else { return }
                        activeFollowList = .creatorFollowers(creatorProfileID: creatorProfileID, title: "\(creator.displayName) followers")
                    }
                    publicCreatorMetric(title: "Following", value: "\(creatorFollowingCount)") {
                        guard let authUserID = creator.authUserID,
                              let creatorAuthUserID = UUID(uuidString: authUserID) else { return }
                        activeFollowList = .studentFollowing(authUserID: creatorAuthUserID, title: "\(creator.displayName) follows")
                    }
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
        let parts = creator.displayName
            .split(whereSeparator: \.isWhitespace)
            .prefix(2)
            .map { $0.prefix(1).uppercased() }

        return parts.isEmpty ? "TV" : parts.joined()
    }

    private var creatorFollowingCount: Int {
        guard let authUserID = creator.authUserID else { return 0 }
        return session.followingCount(for: authUserID)
    }
}

@ViewBuilder
private func publicCreatorSection<Content: View>(title: String, eyebrow: String, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 14) {
        SectionEyebrow(text: eyebrow)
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
private func publicCreatorInfoRow(systemImage: String, title: String, subtitle: String, value: String?) -> some View {
    HStack(alignment: .top, spacing: 12) {
        Image(systemName: systemImage)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white.opacity(0.72))
            .frame(width: 22)

        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(AppTypography.bodyStrong)
                .foregroundStyle(.white)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.78))
                .fixedSize(horizontal: false, vertical: true)
        }

        Spacer()

        if let value, !value.isEmpty {
            Text(value)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.62))
        }
    }
    .padding(.vertical, 14)
}

private struct PublicCreatorDivider: View {
    var body: some View {
        Rectangle()
            .fill(AppPalette.line.opacity(0.7))
            .frame(height: 1)
    }
}

@MainActor
@ViewBuilder
private func publicCreatorMetric(title: String, value: String, action: (() -> Void)? = nil) -> some View {
    if let action {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Text(value)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.white)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.62))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    } else {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.headline.weight(.semibold))
                .foregroundStyle(.white)
            Text(title)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.62))
        }
    }
}

enum FollowListPresentation: Identifiable, Hashable {
    case studentFollowers(authUserID: UUID, title: String)
    case studentFollowing(authUserID: UUID, title: String)
    case creatorFollowers(creatorProfileID: UUID, title: String)

    var id: String {
        switch self {
        case .studentFollowers(let authUserID, _):
            return "student-followers-\(authUserID.uuidString)"
        case .studentFollowing(let authUserID, _):
            return "student-following-\(authUserID.uuidString)"
        case .creatorFollowers(let creatorProfileID, _):
            return "creator-followers-\(creatorProfileID.uuidString)"
        }
    }

    var title: String {
        switch self {
        case .studentFollowers(_, let title), .studentFollowing(_, let title), .creatorFollowers(_, let title):
            return title
        }
    }
}

private enum StudentPublicStream: String, CaseIterable {
    case comments = "Comments"
    case reposts = "Reposts"
}

struct PublicStudentProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    let authUserID: UUID

    @State private var profile: PublicStudentProfile?
    @State private var comments: [StudentCommentActivity] = []
    @State private var reposts: [StudentRepostActivity] = []
    @State private var selectedStream: StudentPublicStream = .comments
    @State private var activeFollowList: FollowListPresentation?
    @State private var selectedCreator: DashboardCreatorProfile?

    private var isOwnProfile: Bool {
        session.currentAuthUserID == authUserID
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                studentHeader

                studentSection(title: "Profile activity", eyebrow: "Public stream") {
                    StudentPublicStreamPicker(selectedStream: $selectedStream)

                    switch selectedStream {
                    case .comments:
                        if comments.isEmpty {
                            StudentPublicEmptyState(
                                title: "No comments yet",
                                detail: "Student comments on trusted-voice posts will appear here."
                            )
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(comments.enumerated()), id: \.element.id) { index, comment in
                                    StudentCommentActivityRowView(comment: comment)

                                    if index < comments.count - 1 {
                                        DashboardDivider()
                                    }
                                }
                            }
                        }
                    case .reposts:
                        if reposts.isEmpty {
                            StudentPublicEmptyState(
                                title: "No reposts yet",
                                detail: "Trusted-voice posts this student reposts will appear here."
                            )
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(reposts.enumerated()), id: \.element.id) { index, repost in
                                    StudentRepostActivityRowView(
                                        repost: repost,
                                        creator: creatorProfile(for: repost)
                                    ) { creator in
                                        selectedCreator = creator
                                    }

                                    if index < reposts.count - 1 {
                                        DashboardDivider()
                                    }
                                }
                            }
                        }
                    }
                }

                studentSection(title: "Student snapshot", eyebrow: "Identity") {
                    VStack(spacing: 0) {
                        studentInfoRow(
                            systemImage: "building.columns",
                            title: "School",
                            subtitle: (profile?.school ?? "").nonEmptyValue ?? "No school listed"
                        )

                        DashboardDivider()

                        studentInfoRow(
                            systemImage: "graduationcap",
                            title: "Standing",
                            subtitle: (profile?.standing ?? "").nonEmptyValue ?? "No standing listed"
                        )

                        DashboardDivider()

                        studentInfoRow(
                            systemImage: "book.closed",
                            title: "Current major",
                            subtitle: (profile?.currentMajor ?? "").nonEmptyValue ?? "No current major listed"
                        )

                        DashboardDivider()

                        studentInfoRow(
                            systemImage: "target",
                            title: "Primary goal",
                            subtitle: (profile?.primaryGoal ?? "").nonEmptyValue ?? "No primary goal listed"
                        )
                    }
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
        .task {
            await loadPublicProfile()
        }
        .navigationDestination(item: $activeFollowList) { presentation in
            FollowListView(session: session, presentation: presentation)
        }
        .navigationDestination(item: $selectedCreator) { creator in
            PublicCreatorProfileView(session: session, creator: creator)
        }
    }

    private var studentHeader: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("STUDENT PROFILE")
                            .font(AppTypography.label)
                            .tracking(1.2)
                            .foregroundStyle(AppPalette.navySoft)

                        HStack(alignment: .center, spacing: 14) {
                            Circle()
                                .fill(AppPalette.navy.opacity(0.12))
                                .frame(width: 84, height: 84)
                                .overlay(
                                    Text(studentInitials)
                                        .font(.system(size: 28, weight: .bold))
                                        .foregroundStyle(AppPalette.navy)
                                )

                            VStack(alignment: .leading, spacing: 6) {
                                Text((profile?.displayName ?? "").nonEmptyValue ?? "Student")
                                    .font(.system(size: 30, weight: .bold))
                                    .foregroundStyle(AppPalette.ink)

                                if let handle = profile?.handle?.nonEmptyValue {
                                    Text("@\(handle)")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(AppPalette.navySoft)
                                }
                            }
                        }
                    }

                    Spacer()

                    if !isOwnProfile {
                        FollowPillButton(
                            isFollowing: session.isFollowingStudent(authUserID.uuidString),
                            count: session.studentFollowerCount(for: authUserID.uuidString)
                        ) {
                            Task { await session.toggleStudentFollow(authUserID: authUserID.uuidString) }
                        }
                    }
                }

                Text(studentSummary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    if let school = (profile?.school ?? "").nonEmptyValue {
                        studentHeaderChip(text: school)
                    }

                    if let major = (profile?.currentMajor ?? "").nonEmptyValue {
                        studentHeaderChip(text: major)
                    }

                    if let standing = (profile?.standing ?? "").nonEmptyValue {
                        studentHeaderChip(text: standing)
                    }
                }
            }
            .padding(18)
            .background(
                LinearGradient(
                    colors: [
                        AppPalette.mist.opacity(0.92),
                        AppPalette.paper.opacity(0.96)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

            Rectangle()
                .fill(AppPalette.line)
                .frame(height: 1)

            HStack(spacing: 24) {
                studentMetric(title: "Followers", value: "\(profile?.followerCount ?? session.studentFollowerCount(for: authUserID.uuidString))") {
                    activeFollowList = .studentFollowers(authUserID: authUserID, title: "\((profile?.displayName ?? "").nonEmptyValue ?? "Student") followers")
                }
                studentMetric(title: "Following", value: "\(profile?.followingCount ?? session.followingCount(for: authUserID.uuidString))") {
                    activeFollowList = .studentFollowing(authUserID: authUserID, title: "\((profile?.displayName ?? "").nonEmptyValue ?? "Student") follows")
                }
                studentMetric(title: "Comments", value: "\(profile?.commentCount ?? comments.count)")
                studentMetric(title: "Reposts", value: "\(profile?.repostCount ?? reposts.count)")
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
        }
        .background(AppPalette.surfaceRaised)
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(AppPalette.line, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var studentInitials: String {
        let parts = (profile?.displayName ?? "Student")
            .split(whereSeparator: \.isWhitespace)
            .prefix(2)
            .map { $0.prefix(1).uppercased() }

        return parts.isEmpty ? "S" : parts.joined()
    }

    private var studentSummary: String {
        guard let profile else {
            return "Public profile details are loading."
        }

        let major = profile.currentMajor.trimmingCharacters(in: .whitespacesAndNewlines)
        let school = profile.school.trimmingCharacters(in: .whitespacesAndNewlines)
        let goal = profile.primaryGoal.trimmingCharacters(in: .whitespacesAndNewlines)

        if !major.isEmpty && !school.isEmpty {
            let goalLine = goal.isEmpty ? "" : " Focused on \(goal.lowercased())."
            return "\(major) student at \(school).\(goalLine)"
        }

        if !goal.isEmpty {
            return "Focused on \(goal.lowercased())."
        }

        return "This student can comment on trusted-voice posts and surface reposted ideas publicly."
    }

    private func creatorProfile(for repost: StudentRepostActivity) -> DashboardCreatorProfile? {
        session.dashboardCreators.first {
            $0.id == repost.creatorPostID ||
            $0.handle == repost.creatorHandle ||
            $0.displayName == repost.creatorName
        }
    }

    private func loadPublicProfile() async {
        async let profileTask = session.fetchPublicStudentProfile(authUserID: authUserID)
        async let commentsTask = session.fetchStudentCommentActivity(for: authUserID)
        async let repostsTask = session.fetchStudentRepostActivity(for: authUserID)

        let (loadedProfile, loadedComments, loadedReposts) = await (profileTask, commentsTask, repostsTask)
        profile = loadedProfile
        comments = loadedComments
        reposts = loadedReposts
    }
}

@ViewBuilder
private func studentHeaderChip(text: String) -> some View {
    Text(text)
        .font(.caption.weight(.semibold))
        .foregroundStyle(AppPalette.navy)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(AppPalette.surfaceRaised.opacity(0.95))
        .overlay(
            Capsule()
                .stroke(AppPalette.line, lineWidth: 1)
        )
        .clipShape(Capsule())
}

struct FollowListView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    let presentation: FollowListPresentation

    @State private var entries: [FollowListEntry] = []
    @State private var selectedStudentProfileID: StudentProfileDestination?
    @State private var selectedCreator: DashboardCreatorProfile?

    var body: some View {
        List {
            if entries.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Nothing to show yet")
                        .font(AppTypography.bodyStrong)
                        .foregroundStyle(AppPalette.ink)

                    Text("This list will populate once follows exist for this profile.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .listRowBackground(Color.clear)
            } else {
                ForEach(entries) { entry in
                    FollowListEntryRowView(entry: entry) {
                        open(entry: entry)
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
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
            await loadEntries()
        }
        .navigationDestination(item: $selectedStudentProfileID) { destination in
            PublicStudentProfileView(session: session, authUserID: destination.id)
        }
        .navigationDestination(item: $selectedCreator) { creator in
            PublicCreatorProfileView(session: session, creator: creator)
        }
    }

    private func loadEntries() async {
        switch presentation {
        case .studentFollowers(let authUserID, _):
            entries = await session.fetchStudentFollowers(for: authUserID)
        case .studentFollowing(let authUserID, _):
            entries = await session.fetchFollowingList(for: authUserID)
        case .creatorFollowers(let creatorProfileID, _):
            entries = await session.fetchCreatorFollowers(for: creatorProfileID)
        }
    }

    private func open(entry: FollowListEntry) {
        switch entry.kind {
        case .student:
            guard let authUserID = entry.authUserID,
                  let uuid = UUID(uuidString: authUserID) else { return }
            selectedStudentProfileID = StudentProfileDestination(id: uuid)
        case .creator:
            selectedCreator = session.dashboardCreators.first {
                $0.id == entry.creatorProfileID || $0.authUserID == entry.authUserID || $0.handle == entry.handle
            }
        }
    }
}

private struct FollowListEntryRowView: View {
    let entry: FollowListEntry
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Circle()
                    .fill(AppPalette.navy.opacity(0.12))
                    .frame(width: 44, height: 44)
                    .overlay(
                        Text(initials)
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

                    if let handle = entry.handle?.nonEmptyValue {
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

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var initials: String {
        let parts = entry.displayName
            .split(whereSeparator: \.isWhitespace)
            .prefix(2)
            .map { $0.prefix(1).uppercased() }

        return parts.isEmpty ? "P" : parts.joined()
    }
}

private struct StudentCommentActivityRowView: View {
    let comment: StudentCommentActivity

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(comment.postTitle)
                    .font(AppTypography.bodyStrong)
                    .foregroundStyle(AppPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer()

                Text(relativeDateLabel(from: comment.createdAt))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text(comment.commentBody)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 14)
    }
}

private struct StudentRepostActivityRowView: View {
    let repost: StudentRepostActivity
    let creator: DashboardCreatorProfile?
    let onOpenCreator: (DashboardCreatorProfile) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(repost.postTitle)
                    .font(AppTypography.bodyStrong)
                    .foregroundStyle(AppPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer()

                Text(relativeDateLabel(from: repost.createdAt))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text(repost.postSummary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Text(repost.creatorHandle?.nonEmptyValue.map { "@\($0)" } ?? repost.creatorName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppPalette.navy)

                if let creator {
                    Button("View creator") {
                        onOpenCreator(creator)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppPalette.navy)
                }
            }
        }
        .padding(.vertical, 14)
    }
}

private struct StudentPublicStreamPicker: View {
    @Binding var selectedStream: StudentPublicStream

    var body: some View {
        HStack(spacing: 10) {
            ForEach(StudentPublicStream.allCases, id: \.self) { stream in
                Button {
                    selectedStream = stream
                } label: {
                    Text(stream.rawValue)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selectedStream == stream ? .white : AppPalette.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(selectedStream == stream ? AppPalette.navy : AppPalette.surfaceRaised)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

@ViewBuilder
private func studentSection<Content: View>(title: String, eyebrow: String, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 14) {
        SectionEyebrow(text: eyebrow)
        Text(title)
            .font(AppTypography.sectionTitle)
            .foregroundStyle(AppPalette.ink)
        content()
    }
    .padding(16)
    .background(AppPalette.surfaceRaised)
    .overlay(
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .stroke(AppPalette.line, lineWidth: 1)
    )
    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
}

@ViewBuilder
private func studentInfoRow(systemImage: String, title: String, subtitle: String) -> some View {
    HStack(alignment: .top, spacing: 12) {
        Image(systemName: systemImage)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(AppPalette.navy)
            .frame(width: 22)

        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(AppTypography.bodyStrong)
                .foregroundStyle(AppPalette.ink)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }

        Spacer()
    }
    .padding(.vertical, 14)
}

@MainActor
@ViewBuilder
private func studentMetric(title: String, value: String, action: (() -> Void)? = nil) -> some View {
    if let action {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Text(value)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(AppPalette.ink)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    } else {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.headline.weight(.semibold))
                .foregroundStyle(AppPalette.ink)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct StudentPublicEmptyState: View {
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

private func relativeDateLabel(from date: Date?) -> String {
    guard let date else {
        return "Now"
    }

    let formatter = RelativeDateTimeFormatter()
    formatter.unitsStyle = .short
    let value = formatter.localizedString(for: date, relativeTo: .now)
    return value.prefix(1).uppercased() + value.dropFirst()
}

private extension String {
    var nonEmptyValue: String? {
        let value = trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else {
            return nil
        }

        return value
    }
}

private struct PublicCreatorEmptyState: View {
    let title: String
    let detail: String

    var body: some View {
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
}

private enum CreatorPublicStream: String, CaseIterable {
    case posts = "Posts"
    case replies = "Replies"
    case reposts = "Reposts"
}

private struct CreatorPublicStreamPicker: View {
    @Binding var selectedStream: CreatorPublicStream

    var body: some View {
        HStack(spacing: 10) {
            ForEach(CreatorPublicStream.allCases, id: \.self) { stream in
                Button {
                    selectedStream = stream
                } label: {
                    Text(stream.rawValue)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selectedStream == stream ? .white : AppPalette.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(selectedStream == stream ? AppPalette.navy : AppPalette.surfaceRaised)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct PublicCreatorPostRow: View {
    @ObservedObject var session: AppSession
    let item: DashboardContentMatch
    @State private var showingComments = false
    @State private var showingReportSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(item.post.title)
                    .font(AppTypography.bodyStrong)
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer()

                Text(item.post.timestampLabel)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.58))
            }

            Text(item.post.summary)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.78))
                .fixedSize(horizontal: false, vertical: true)

            Text(item.relevanceReason)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.62))
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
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

                Spacer()

                SaveIconButton(isSaved: session.isSavedContent(item.post)) {
                    Task { await session.toggleSavedContent(item.post) }
                }
            }
        }
        .padding(.vertical, 14)
        .navigationDestination(isPresented: $showingComments) {
            PostCommentsSheet(session: session, post: item.post)
        }
        .navigationDestination(isPresented: $showingReportSheet) {
            ReportContentSheet(session: session, post: item.post, comment: nil)
        }
    }
}
