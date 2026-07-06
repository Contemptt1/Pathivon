import SwiftUI

// Post detail, comments, and report flows, extracted verbatim from
// HomeView.swift (2026-07-02 structure pass); brought onto PDS type/spacing
// tokens in the 2026-07-05 consistency sweep (no flow changes).

struct FeedPostDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    let item: DashboardContentMatch

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: PDS.Space.xl) {
                VStack(alignment: .leading, spacing: PDS.Space.sm + 2) {
                    Text(item.post.contentFormat.title.uppercased())
                        .font(PDS.TypeScale.label)
                        .tracking(PDS.TypeScale.eyebrowTracking)
                        .foregroundStyle(AppPalette.navy)

                    Text(item.post.headline)
                        .font(PDS.TypeScale.screenTitle)
                        .foregroundStyle(AppPalette.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("\(item.post.sourceLabel) • \(item.post.timestampLabel)")
                        .font(PDS.TypeScale.label)
                        .foregroundStyle(.secondary)

                    Text(item.post.summary)
                        .font(PDS.TypeScale.body)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if item.post.hasMedia {
                    FeedMediaAttachmentStrip(attachments: item.post.mediaAttachments)
                }

                VStack(alignment: .leading, spacing: PDS.Space.sm) {
                    Text("WHY THIS IS HERE")
                        .font(PDS.TypeScale.label)
                        .tracking(PDS.TypeScale.eyebrowTracking)
                        .foregroundStyle(.secondary)

                    Text(item.relevanceReason)
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(AppPalette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !item.post.tags.isEmpty {
                    VStack(alignment: .leading, spacing: PDS.Space.sm) {
                        Text("HASHTAGS")
                            .font(PDS.TypeScale.label)
                            .tracking(PDS.TypeScale.eyebrowTracking)
                            .foregroundStyle(.secondary)

                        HashtagRowView(tags: item.post.hashtags)
                    }
                }

                if item.post.body != item.post.summary {
                    VStack(alignment: .leading, spacing: PDS.Space.sm) {
                        Text("FULL TEXT")
                            .font(PDS.TypeScale.label)
                            .tracking(PDS.TypeScale.eyebrowTracking)
                            .foregroundStyle(.secondary)

                        Text(item.post.body)
                            .font(PDS.TypeScale.body)
                            .foregroundStyle(AppPalette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if let sourceURL = item.post.sourceURL,
                   let url = URL(string: sourceURL) {
                    Link(destination: url) {
                        HStack(spacing: PDS.Space.xs) {
                            Text("Open source")
                                .font(PDS.TypeScale.bodyStrong)
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(AppPalette.navy)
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
            await session.logContentOpen(item.post)
        }
    }
}

struct PostCommentsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    let post: DashboardContentPost
    @State private var draft = ""
    @State private var reportingComment: PostComment?
    @State private var showingPostReportSheet = false
    @State private var selectedStudentProfileID: StudentProfileDestination?
    @State private var canLoadMoreComments = false
    @State private var isLoadingMoreComments = false

    private var comments: [PostComment] {
        session.comments(for: post.id)
    }

    private var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: PDS.Space.xl) {
                    VStack(alignment: .leading, spacing: PDS.Space.xs + 2) {
                        Text(post.title)
                            .font(PDS.TypeScale.bodyStrong)
                            .foregroundStyle(AppPalette.ink)
                            .fixedSize(horizontal: false, vertical: true)

                        Text("\(session.commentCount(for: post.id)) comments")
                            .font(PDS.TypeScale.label)
                            .foregroundStyle(.secondary)
                    }

                    creatorFormEditor(
                        "Add a comment",
                        text: $draft,
                        prompt: "Share a question or perspective on this post."
                    )

                    if comments.isEmpty {
                        PDSEmptyState(
                            title: "No comments yet",
                            message: "Students and creators can comment on trusted-voice posts here.",
                            systemImage: "bubble.left"
                        )
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(comments.enumerated()), id: \.element.id) { index, comment in
                                CommentRow(onReport: {
                                    reportingComment = comment
                                }, onOpenStudentProfile: {
                                    guard !comment.authorIsCreator,
                                          let authorID = UUID(uuidString: comment.authorUserID) else {
                                        return
                                    }
                                    selectedStudentProfileID = StudentProfileDestination(id: authorID)
                                }, comment: comment)

                                if index < comments.count - 1 {
                                    PDSDivider()
                                }
                            }
                        }

                        if canLoadMoreComments {
                            Button {
                                Task {
                                    guard !isLoadingMoreComments else { return }
                                    isLoadingMoreComments = true
                                    canLoadMoreComments = await session.fetchMoreComments(for: post)
                                    isLoadingMoreComments = false
                                }
                            } label: {
                                Text(isLoadingMoreComments ? "Loading…" : "Show more comments")
                                    .font(PDS.TypeScale.bodyStrong)
                                    .foregroundStyle(AppPalette.navy)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, PDS.Space.md)
                            }
                            .buttonStyle(.plain)
                            .disabled(isLoadingMoreComments)
                        }
                    }

                    if let syncStatusMessage = session.syncStatusMessage {
                        PDSInlineNote(text: syncStatusMessage, tone: .info)
                    }
                }
                .padding(.horizontal, PDS.Space.screenH)
                .padding(.top, PDS.Space.lg)
                .padding(.bottom, PDS.Space.xxxl)
            }
            .navigationBarBackButtonHidden()
            .enablesInteractivePopGesture()
            .directoryBackButton(color: AppPalette.ink) { dismiss() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
                        Button {
                            showingPostReportSheet = true
                        } label: {
                            Image(systemName: "flag")
                        }

                        Button("Send") {
                            Task {
                                let didSend = await session.submitComment(draft, for: post)
                                if didSend {
                                    draft = ""
                                }
                            }
                        }
                        .disabled(!canSend)
                    }
                }
            }
            .screenBackground()
            .task {
                await session.fetchComments(for: post)
                canLoadMoreComments = comments.count == AppSession.ContentPageSize.postActivity
            }
            .navigationDestination(isPresented: $showingPostReportSheet) {
                ReportContentSheet(session: session, post: post, comment: nil)
            }
            .navigationDestination(item: $reportingComment) { comment in
                ReportContentSheet(session: session, post: nil, comment: comment)
            }
            .navigationDestination(item: $selectedStudentProfileID) { destination in
                PublicStudentProfileView(session: session, authUserID: destination.id)
            }
        }
    }
}

private struct CommentRow: View {
    let onReport: () -> Void
    let onOpenStudentProfile: () -> Void
    let comment: PostComment

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.xs + 2) {
            HStack(spacing: PDS.Space.sm) {
                Button(action: onOpenStudentProfile) {
                    Text(comment.authorDisplayName)
                        .font(PDS.TypeScale.bodyStrong)
                        .foregroundStyle(AppPalette.ink)
                }
                .buttonStyle(.plain)
                .disabled(comment.authorIsCreator)

                if let handle = comment.authorHandle, !handle.isEmpty {
                    Text("@\(handle)")
                        .font(PDS.TypeScale.label)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(relativeCommentDate)
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(.tertiary)

                Button(action: onReport) {
                    Image(systemName: "flag")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Text(comment.body)
                .font(PDS.TypeScale.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, PDS.Space.md + 2)
    }

    private var relativeCommentDate: String {
        guard let createdAt = comment.createdAt else {
            return "Now"
        }

        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        let value = formatter.localizedString(for: createdAt, relativeTo: .now)
        return value.prefix(1).uppercased() + value.dropFirst()
    }
}

struct ReportContentSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    let post: DashboardContentPost?
    let comment: PostComment?
    @State private var selectedReason: ContentReportReason = .spam
    @State private var notes = ""

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: PDS.Space.xl) {
                    VStack(alignment: .leading, spacing: PDS.Space.xs + 2) {
                        Text(reportTitle)
                            .font(PDS.TypeScale.bodyStrong)
                            .foregroundStyle(AppPalette.ink)

                        Text(reportSubtitle)
                            .font(PDS.TypeScale.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(alignment: .leading, spacing: PDS.Space.sm) {
                        Text("REASON")
                            .font(PDS.TypeScale.label)
                            .tracking(PDS.TypeScale.eyebrowTracking)
                            .foregroundStyle(.secondary)

                        VStack(spacing: PDS.Space.sm) {
                            ForEach(ContentReportReason.allCases, id: \.self) { reason in
                                Button {
                                    selectedReason = reason
                                } label: {
                                    HStack {
                                        Text(reason.title)
                                            .font(PDS.TypeScale.body)
                                            .foregroundStyle(selectedReason == reason ? .white : AppPalette.ink)
                                        Spacer()
                                        if selectedReason == reason {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 12, weight: .bold))
                                                .foregroundStyle(.white)
                                        }
                                    }
                                    .padding(.horizontal, PDS.Space.lg)
                                    .padding(.vertical, 13)
                                    .background(selectedReason == reason ? AppPalette.navy : AppPalette.surfaceRaised)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous)
                                            .stroke(AppPalette.line, lineWidth: selectedReason == reason ? 0 : PDS.Border.hairline)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous))
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(selectedReason == reason ? [.isSelected] : [])
                            }
                        }
                    }

                    creatorFormEditor(
                        "Notes",
                        text: $notes,
                        prompt: "Add any context Pathivon should know while reviewing."
                    )

                    if let syncStatusMessage = session.syncStatusMessage {
                        PDSInlineNote(text: syncStatusMessage, tone: .info)
                    }
                }
                .padding(.horizontal, PDS.Space.screenH)
                .padding(.top, PDS.Space.lg)
                .padding(.bottom, PDS.Space.xxxl)
            }
            .navigationBarBackButtonHidden()
            .enablesInteractivePopGesture()
            .directoryBackButton(color: AppPalette.ink) { dismiss() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Send") {
                        Task {
                            let didSend = await session.submitReport(
                                reason: selectedReason,
                                notes: notes,
                                for: post,
                                comment: comment
                            )
                            if didSend {
                                dismiss()
                            }
                        }
                    }
                }
            }
            .screenBackground()
        }
    }

    private var reportTitle: String {
        if comment != nil {
            return "Report comment"
        }
        return "Report post"
    }

    private var reportSubtitle: String {
        if let comment {
            return "Report content from \(comment.authorDisplayName) if it violates Pathivon standards."
        }
        return "Report this trusted-voice post if it should be reviewed by Pathivon."
    }
}

struct StudentProfileDestination: Identifiable, Hashable {
    let id: UUID
}
