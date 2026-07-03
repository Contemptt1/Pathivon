import SwiftUI

// Post detail, comments, and report flows, extracted verbatim from
// HomeView.swift (2026-07-02 structure pass).

struct FeedPostDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    let item: DashboardContentMatch

    var body: some View {
        ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 10) {
                    Text(item.post.contentFormat.title.uppercased())
                        .font(AppTypography.label)
                        .tracking(1.0)
                        .foregroundStyle(AppPalette.navy)

                    Text(item.post.headline)
                        .font(AppTypography.screenTitle)
                        .foregroundStyle(AppPalette.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("\(item.post.sourceLabel) • \(item.post.timestampLabel)")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Text(item.post.summary)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if item.post.hasMedia {
                    FeedMediaAttachmentStrip(attachments: item.post.mediaAttachments)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Why this is here")
                        .font(AppTypography.label)
                        .foregroundStyle(.secondary)

                    Text(item.relevanceReason)
                        .font(.subheadline)
                        .foregroundStyle(AppPalette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !item.post.tags.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Hashtags")
                            .font(AppTypography.label)
                            .foregroundStyle(.secondary)

                        HashtagRowView(tags: item.post.hashtags)
                    }
                }

                if item.post.body != item.post.summary {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Full text")
                            .font(AppTypography.label)
                            .foregroundStyle(.secondary)

                        Text(item.post.body)
                            .font(.body)
                            .foregroundStyle(AppPalette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if let sourceURL = item.post.sourceURL,
                   let url = URL(string: sourceURL) {
                    Link(destination: url) {
                        Text("Open source")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AppPalette.navy)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 32)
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

    private var comments: [PostComment] {
        session.comments(for: post.id)
    }

    private var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(post.title)
                            .font(AppTypography.bodyStrong)
                            .foregroundStyle(AppPalette.ink)
                            .fixedSize(horizontal: false, vertical: true)

                        Text("\(session.commentCount(for: post.id)) comments")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Add a comment")
                            .font(AppTypography.label)
                            .foregroundStyle(.secondary)

                        TextEditor(text: $draft)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 100)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(AppPalette.surfaceRaised)
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(AppPalette.line, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .foregroundStyle(AppPalette.ink)
                    }

                    if comments.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("No comments yet")
                                .font(AppTypography.bodyStrong)
                                .foregroundStyle(AppPalette.ink)

                            Text("Students and creators can comment on trusted-voice posts here.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 14)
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
                                    DashboardDivider()
                                }
                            }
                        }
                    }

                    if let syncStatusMessage = session.syncStatusMessage {
                        Text(syncStatusMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 32)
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
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button(action: onOpenStudentProfile) {
                    Text(comment.authorDisplayName)
                        .font(AppTypography.bodyStrong)
                        .foregroundStyle(AppPalette.ink)
                }
                .buttonStyle(.plain)
                .disabled(comment.authorIsCreator)

                if let handle = comment.authorHandle, !handle.isEmpty {
                    Text("@\(handle)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(relativeCommentDate)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button(action: onReport) {
                    Image(systemName: "flag")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Text(comment.body)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 14)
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
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(reportTitle)
                            .font(AppTypography.bodyStrong)
                            .foregroundStyle(AppPalette.ink)

                        Text(reportSubtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Reason")
                            .font(AppTypography.label)
                            .foregroundStyle(.secondary)

                        VStack(spacing: 10) {
                            ForEach(ContentReportReason.allCases, id: \.self) { reason in
                                Button {
                                    selectedReason = reason
                                } label: {
                                    HStack {
                                        Text(reason.title)
                                            .foregroundStyle(selectedReason == reason ? .white : AppPalette.ink)
                                        Spacer()
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 12)
                                    .background(selectedReason == reason ? AppPalette.navy : AppPalette.surfaceRaised)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Notes")
                            .font(AppTypography.label)
                            .foregroundStyle(.secondary)

                        TextEditor(text: $notes)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 100)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(AppPalette.surfaceRaised)
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(AppPalette.line, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .foregroundStyle(AppPalette.ink)
                    }

                    if let syncStatusMessage = session.syncStatusMessage {
                        Text(syncStatusMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 32)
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
