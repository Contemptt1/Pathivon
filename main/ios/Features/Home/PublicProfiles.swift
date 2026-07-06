import SwiftUI

// Public creator/student profiles and follow lists, extracted verbatim from
// HomeView.swift (2026-07-02 structure pass) and restyled onto PDS in the
// 2026-07-05 consistency sweep: adaptive canvas (the creator profile was the
// last fixed-navy surface), PDSProfileHeader identity blocks, PDSSegmentedControl
// streams, PDSPersonRow follow lists, PDSEmptyState. Follow/unfollow, block,
// report, and all fetches are behavior-identical. Reached from Home, Explore,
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
        let postItems = creatorPosts
        let repostItems = creatorReposts

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                creatorHeader

                VStack(alignment: .leading, spacing: PDS.Space.md) {
                    PDSSectionHeader(title: "Profile stream", eyebrow: "Content")

                    PDSSegmentedControl(
                        options: CreatorPublicStream.allCases,
                        selection: $selectedStream,
                        title: { $0.rawValue }
                    )

                    switch selectedStream {
                    case .posts:
                        if postItems.isEmpty {
                            PDSEmptyState(
                                title: "No posts yet",
                                message: "Trusted-voice posts from this creator will appear here.",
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
                                message: "Reposted trusted-voice posts from this creator will appear here.",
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
                            subtitle: creator.organization,
                            systemImage: "building.2"
                        )

                        PDSDivider(inset: 40)

                        PDSDataRow(
                            title: "Role",
                            subtitle: creator.roleTitle,
                            systemImage: "person.text.rectangle"
                        )

                        PDSDivider(inset: 40)

                        PDSDataRow(
                            title: "Topics",
                            subtitle: creator.topicTags.joined(separator: ", "),
                            systemImage: "tag"
                        )
                    }
                }
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, PDS.Space.lg)
            .padding(.bottom, PDS.Space.xxxl)
        }
        .navigationBarBackButtonHidden()
        .enablesInteractivePopGesture()
        .directoryBackButton(color: AppPalette.ink) { dismiss() }
        .navigationDestination(item: $activeFollowList) { presentation in
            FollowListView(session: session, presentation: presentation)
        }
        .screenBackground()
    }

    @ViewBuilder
    private func streamRows(_ items: [DashboardContentMatch]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                PublicCreatorPostRow(session: session, item: item)

                if index < items.count - 1 {
                    PDSDivider()
                }
            }
        }
    }

    private var creatorHeader: some View {
        PDSProfileHeader(
            avatarImageData: nil,
            initials: PDSAvatar.initials(from: creator.displayName, fallback: "TV"),
            displayName: creator.displayName,
            handle: creator.handle,
            stats: [
                PDSProfileStat(value: "\(creatorPosts.count)", label: "Posts"),
                PDSProfileStat(
                    value: "\(session.followerCount(for: creator.id))",
                    label: "Followers",
                    action: {
                        guard let creatorProfileID = UUID(uuidString: creator.id) else { return }
                        activeFollowList = .creatorFollowers(creatorProfileID: creatorProfileID, title: "\(creator.displayName) followers")
                    }
                ),
                PDSProfileStat(
                    value: "\(creatorFollowingCount)",
                    label: "Following",
                    action: {
                        guard let authUserID = creator.authUserID,
                              let creatorAuthUserID = UUID(uuidString: authUserID) else { return }
                        activeFollowList = .studentFollowing(authUserID: creatorAuthUserID, title: "\(creator.displayName) follows")
                    }
                )
            ]
        ) {
            VStack(alignment: .leading, spacing: PDS.Space.md) {
                // Verified seal appears only for isVerified creators — the
                // same semantics the admin review pipeline grants.
                if creator.isVerified {
                    PDSStatusBadge(label: "Verified voice", tone: .positive)
                }

                Text(creator.summary)
                    .font(PDS.TypeScale.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: PDS.Space.sm + 2) {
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
            }
        }
    }

    private var creatorFollowingCount: Int {
        guard let authUserID = creator.authUserID else { return 0 }
        return session.followingCount(for: authUserID)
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
            VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                studentHeader

                VStack(alignment: .leading, spacing: PDS.Space.md) {
                    PDSSectionHeader(title: "Profile activity", eyebrow: "Public stream")

                    PDSSegmentedControl(
                        options: StudentPublicStream.allCases,
                        selection: $selectedStream,
                        title: { $0.rawValue }
                    )

                    switch selectedStream {
                    case .comments:
                        if comments.isEmpty {
                            PDSEmptyState(
                                title: "No comments yet",
                                message: "Student comments on trusted-voice posts will appear here.",
                                systemImage: "bubble.left"
                            )
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(comments.enumerated()), id: \.element.id) { index, comment in
                                    StudentCommentActivityRowView(comment: comment)

                                    if index < comments.count - 1 {
                                        PDSDivider()
                                    }
                                }
                            }
                        }
                    case .reposts:
                        if reposts.isEmpty {
                            PDSEmptyState(
                                title: "No reposts yet",
                                message: "Trusted-voice posts this student reposts will appear here.",
                                systemImage: "arrow.2.squarepath"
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
                                        PDSDivider()
                                    }
                                }
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: PDS.Space.sm + 2) {
                    PDSSectionHeader(title: "Student snapshot", eyebrow: "Identity")

                    VStack(spacing: 0) {
                        PDSDataRow(
                            title: "School",
                            subtitle: (profile?.school ?? "").nonEmptyValue ?? "No school listed",
                            systemImage: "building.columns"
                        )

                        PDSDivider(inset: 40)

                        PDSDataRow(
                            title: "Standing",
                            subtitle: (profile?.standing ?? "").nonEmptyValue ?? "No standing listed",
                            systemImage: "graduationcap"
                        )

                        PDSDivider(inset: 40)

                        PDSDataRow(
                            title: "Current major",
                            subtitle: (profile?.currentMajor ?? "").nonEmptyValue ?? "No current major listed",
                            systemImage: "book.closed"
                        )

                        PDSDivider(inset: 40)

                        PDSDataRow(
                            title: "Primary goal",
                            subtitle: (profile?.primaryGoal ?? "").nonEmptyValue ?? "No primary goal listed",
                            systemImage: "target"
                        )
                    }
                }
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, PDS.Space.lg)
            .padding(.bottom, PDS.Space.xxxl)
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
        let displayName = (profile?.displayName ?? "").nonEmptyValue ?? "Student"

        return PDSProfileHeader(
            avatarImageData: nil,
            initials: PDSAvatar.initials(from: displayName, fallback: "S"),
            displayName: displayName,
            handle: profile?.handle?.nonEmptyValue,
            stats: [
                PDSProfileStat(
                    value: "\(profile?.followerCount ?? session.studentFollowerCount(for: authUserID.uuidString))",
                    label: "Followers",
                    action: {
                        activeFollowList = .studentFollowers(authUserID: authUserID, title: "\(displayName) followers")
                    }
                ),
                PDSProfileStat(
                    value: "\(profile?.followingCount ?? session.followingCount(for: authUserID.uuidString))",
                    label: "Following",
                    action: {
                        activeFollowList = .studentFollowing(authUserID: authUserID, title: "\(displayName) follows")
                    }
                ),
                PDSProfileStat(value: "\(profile?.commentCount ?? comments.count)", label: "Comments"),
                PDSProfileStat(value: "\(profile?.repostCount ?? reposts.count)", label: "Reposts")
            ]
        ) {
            VStack(alignment: .leading, spacing: PDS.Space.md) {
                Text(studentSummary)
                    .font(PDS.TypeScale.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: PDS.Space.sm) {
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

                if !isOwnProfile {
                    FollowPillButton(
                        isFollowing: session.isFollowingStudent(authUserID.uuidString),
                        count: session.studentFollowerCount(for: authUserID.uuidString)
                    ) {
                        Task { await session.toggleStudentFollow(authUserID: authUserID.uuidString) }
                    }
                }
            }
        }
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
        .font(PDS.TypeScale.label)
        .foregroundStyle(AppPalette.navy)
        .padding(.horizontal, PDS.Space.sm + 2)
        .padding(.vertical, 7)
        .background(AppPalette.surfaceRaised)
        .overlay(
            Capsule()
                .stroke(AppPalette.line, lineWidth: PDS.Border.hairline)
        )
        .clipShape(Capsule())
}

struct FollowListView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    let presentation: FollowListPresentation

    @State private var entries: [FollowListEntry] = []
    @State private var canLoadMore = false
    @State private var isLoadingMore = false
    @State private var selectedStudentProfileID: StudentProfileDestination?
    @State private var selectedCreator: DashboardCreatorProfile?

    var body: some View {
        List {
            if entries.isEmpty {
                PDSEmptyState(
                    title: "Nothing to show yet",
                    message: "This list will populate once follows exist for this profile.",
                    systemImage: "person.2"
                )
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            } else {
                ForEach(entries) { entry in
                    Button {
                        open(entry: entry)
                    } label: {
                        PDSPersonRow(
                            displayName: entry.displayName,
                            handle: entry.handle?.nonEmptyValue,
                            subtitle: entry.subtitle,
                            isVerified: entry.isVerified
                        ) {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(EdgeInsets(top: 0, leading: PDS.Space.screenH, bottom: 0, trailing: PDS.Space.screenH))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }

                if canLoadMore {
                    Button {
                        Task { await loadMoreEntries() }
                    } label: {
                        HStack(spacing: PDS.Space.sm) {
                            if isLoadingMore {
                                ProgressView()
                                    .controlSize(.small)
                            }
                            Text(isLoadingMore ? "Loading…" : "Show more")
                                .font(PDS.TypeScale.bodyStrong)
                                .foregroundStyle(AppPalette.navy)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, PDS.Space.md)
                    }
                    .buttonStyle(.plain)
                    .disabled(isLoadingMore)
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
        entries = await fetchPage(offset: 0)
        canLoadMore = entries.count == AppSession.ContentPageSize.follows
    }

    private func loadMoreEntries() async {
        guard !isLoadingMore else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }

        let nextPage = await fetchPage(offset: entries.count)
        let known = Set(entries.map(\.id))
        entries += nextPage.filter { !known.contains($0.id) }
        canLoadMore = nextPage.count == AppSession.ContentPageSize.follows
    }

    private func fetchPage(offset: Int) async -> [FollowListEntry] {
        switch presentation {
        case .studentFollowers(let authUserID, _):
            return await session.fetchStudentFollowers(for: authUserID, offset: offset)
        case .studentFollowing(let authUserID, _):
            return await session.fetchFollowingList(for: authUserID, offset: offset)
        case .creatorFollowers(let creatorProfileID, _):
            return await session.fetchCreatorFollowers(for: creatorProfileID, offset: offset)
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

private struct StudentCommentActivityRowView: View {
    let comment: StudentCommentActivity

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.sm) {
            HStack(alignment: .firstTextBaseline, spacing: PDS.Space.sm) {
                Text(comment.postTitle)
                    .font(PDS.TypeScale.bodyStrong)
                    .foregroundStyle(AppPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer()

                Text(relativeDateLabel(from: comment.createdAt))
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(.tertiary)
            }

            Text(comment.commentBody)
                .font(PDS.TypeScale.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, PDS.Space.md + 2)
    }
}

private struct StudentRepostActivityRowView: View {
    let repost: StudentRepostActivity
    let creator: DashboardCreatorProfile?
    let onOpenCreator: (DashboardCreatorProfile) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.sm) {
            HStack(alignment: .firstTextBaseline, spacing: PDS.Space.sm) {
                Text(repost.postTitle)
                    .font(PDS.TypeScale.bodyStrong)
                    .foregroundStyle(AppPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer()

                Text(relativeDateLabel(from: repost.createdAt))
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(.tertiary)
            }

            Text(repost.postSummary)
                .font(PDS.TypeScale.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: PDS.Space.sm + 2) {
                Text(repost.creatorHandle?.nonEmptyValue.map { "@\($0)" } ?? repost.creatorName)
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(AppPalette.navy)

                if let creator {
                    Button("View creator") {
                        onOpenCreator(creator)
                    }
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(AppPalette.navy)
                }
            }
        }
        .padding(.vertical, PDS.Space.md + 2)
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

private enum CreatorPublicStream: String, CaseIterable {
    case posts = "Posts"
    case replies = "Replies"
    case reposts = "Reposts"
}

private struct PublicCreatorPostRow: View {
    @ObservedObject var session: AppSession
    let item: DashboardContentMatch
    @State private var showingComments = false
    @State private var showingReportSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.sm) {
            HStack(alignment: .firstTextBaseline, spacing: PDS.Space.sm) {
                Text(item.post.title)
                    .font(PDS.TypeScale.bodyStrong)
                    .foregroundStyle(AppPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer()

                Text(item.post.timestampLabel)
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(.tertiary)
            }

            Text(item.post.summary)
                .font(PDS.TypeScale.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Text(item.relevanceReason)
                .font(PDS.TypeScale.label)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: PDS.Space.sm + 2) {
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
        .padding(.vertical, PDS.Space.md + 2)
        .navigationDestination(isPresented: $showingComments) {
            PostCommentsSheet(session: session, post: item.post)
        }
        .navigationDestination(isPresented: $showingReportSheet) {
            ReportContentSheet(session: session, post: item.post, comment: nil)
        }
    }
}
