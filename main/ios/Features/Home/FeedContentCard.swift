import SwiftUI

// Feed post card and its media/tag subviews, extracted verbatim from
// HomeView.swift (2026-07-02 structure pass). Rendered by Home and Explore.

/// Which canvas the card sits on. Home's canvas is fixed navy in both system
/// schemes, so it needs hardcoded white text; Explore hosts the same card on
/// an adaptive background, where white text disappears in light mode.
enum FeedCardCanvas {
    case navy
    case adaptive
}

struct FeedContentCard: View {
    @ObservedObject var session: AppSession
    let item: DashboardContentMatch
    var interactionLocked: Bool = false
    var canvasStyle: FeedCardCanvas = .navy
    @State private var showingPostDetail = false
    @State private var showingComments = false
    @State private var showingReportSheet = false
    @State private var showingCreatorProfile = false

    private var primaryText: Color {
        canvasStyle == .navy ? .white : AppPalette.ink
    }

    private func muted(_ opacity: Double) -> Color {
        canvasStyle == .navy ? .white.opacity(opacity) : .secondary
    }

    private var sealColor: Color {
        canvasStyle == .navy ? .white.opacity(0.9) : AppPalette.navy
    }

    private var separatorColor: Color {
        canvasStyle == .navy ? Color.white.opacity(0.08) : AppPalette.line
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            HStack(spacing: PDS.Space.sm) {
                Text(item.post.contentFormat.title.uppercased())
                    .font(PDS.TypeScale.label)
                    .tracking(PDS.TypeScale.eyebrowTracking)
                    .foregroundStyle(muted(0.62))

                if let creator = item.creator, creator.isVerified {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(sealColor)
                }

                Spacer()

                Text(item.post.timestampLabel)
                    .font(PDS.TypeScale.callout)
                    .foregroundStyle(muted(0.56))
            }

            if let creator = item.creator {
                PreciseTapButton(interactionLocked: interactionLocked) {
                    showingCreatorProfile = true
                } label: {
                    VStack(alignment: .leading, spacing: PDS.Space.xxs) {
                        Text(creator.displayName)
                            .font(PDS.TypeScale.bodyStrong)
                            .foregroundStyle(primaryText)
                        Text("\(creator.roleTitle) • \(creator.organization)")
                            .font(PDS.TypeScale.callout)
                            .foregroundStyle(muted(0.64))
                    }
                }
            } else {
                Text(item.post.sourceLabel)
                    .font(PDS.TypeScale.callout.weight(.semibold))
                    .foregroundStyle(muted(0.64))
            }

            PreciseTapButton(interactionLocked: interactionLocked) {
                showingPostDetail = true
            } label: {
                VStack(alignment: .leading, spacing: PDS.Space.sm + 2) {
                    Text(item.post.headline)
                        .font(item.post.isArticle ? PDS.TypeScale.sectionTitle : PDS.TypeScale.bodyStrong)
                        .foregroundStyle(primaryText)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(item.post.summary)
                        .font(PDS.TypeScale.body)
                        .foregroundStyle(muted(0.72))
                        .fixedSize(horizontal: false, vertical: true)

                    if item.post.hasMedia {
                        FeedMediaAttachmentStrip(attachments: item.post.mediaAttachments)
                    }

                    if !item.post.hashtags.isEmpty {
                        HashtagRowView(
                            tags: item.post.hashtags,
                            foreground: canvasStyle == .navy ? .white.opacity(0.85) : AppPalette.navy,
                            background: canvasStyle == .navy ? .white.opacity(0.08) : AppPalette.navy.opacity(0.10)
                        )
                    }

                    Text(item.relevanceReason)
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(muted(0.58))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: PDS.Space.sm + 2) {
                if let creator = item.creator {
                    FollowPillButton(
                        isFollowing: session.isFollowingCreator(creator.id),
                        count: session.followerCount(for: creator.id),
                        interactionLocked: interactionLocked
                    ) {
                        Task { await session.toggleCreatorFollow(creatorID: creator.id) }
                    }
                }

                Spacer()

                if item.post.kind != .marketUpdate {
                    ReactionPillButton(
                        systemImage: "hand.thumbsup",
                        count: session.likeCount(for: item.post.id),
                        isSelected: session.currentReaction(for: item.post.id) == .like,
                        interactionLocked: interactionLocked
                    ) {
                        Task { await session.toggleReaction(.like, for: item.post) }
                    }

                    ReactionPillButton(
                        systemImage: "hand.thumbsdown",
                        count: session.dislikeCount(for: item.post.id),
                        isSelected: session.currentReaction(for: item.post.id) == .dislike,
                        interactionLocked: interactionLocked
                    ) {
                        Task { await session.toggleReaction(.dislike, for: item.post) }
                    }

                    CommentsPillButton(
                        count: session.commentCount(for: item.post.id),
                        interactionLocked: interactionLocked
                    ) {
                        showingComments = true
                    }

                    ReportIconButton(interactionLocked: interactionLocked) {
                        showingReportSheet = true
                    }
                }

                BlockIconButton(interactionLocked: interactionLocked) {
                    if let creatorID = item.creator?.id, item.post.kind != .marketUpdate {
                        Task { await session.blockCreator(creatorID: creatorID) }
                    } else {
                        Task { await session.blockContent(item.post) }
                    }
                }

                SaveIconButton(
                    isSaved: session.isSavedContent(item.post),
                    interactionLocked: interactionLocked
                ) {
                    Task { await session.toggleSavedContent(item.post) }
                }
            }
        }
        .padding(.horizontal, PDS.Space.xxs)
        .padding(.vertical, PDS.Space.xl)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(separatorColor)
                .frame(height: PDS.Border.hairline)
        }
        .navigationDestination(isPresented: $showingPostDetail) {
            FeedPostDetailView(session: session, item: item)
        }
        .navigationDestination(isPresented: $showingComments) {
            PostCommentsSheet(session: session, post: item.post)
        }
        .navigationDestination(isPresented: $showingReportSheet) {
            ReportContentSheet(session: session, post: item.post, comment: nil)
        }
        .navigationDestination(isPresented: $showingCreatorProfile) {
            if let creator = item.creator {
                PublicCreatorProfileView(session: session, creator: creator)
            }
        }
    }
}

struct HashtagRowView: View {
    let tags: [String]
    /// Defaults are the adaptive treatment for standard surfaces (post
    /// detail). The Home card overrides with fixed white styling because its
    /// canvas is always navy — adaptive navy vanishes there in light mode.
    var foreground: Color = AppPalette.navy
    var background: Color = AppPalette.navy.opacity(0.10)

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: PDS.Space.sm) {
                ForEach(tags, id: \.self) { tag in
                    Text("#\(normalizedHashtag(tag))")
                        .font(PDS.TypeScale.label)
                        .foregroundStyle(foreground)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(background)
                        .clipShape(Capsule())
                }
            }
        }
    }

    private func normalizedHashtag(_ value: String) -> String {
        value
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "#", with: "")
    }
}

struct FeedMediaAttachmentStrip: View {
    let attachments: [FeedMediaAttachment]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(attachments) { attachment in
                    FeedMediaAttachmentCard(attachment: attachment)
                }
            }
        }
    }
}

private struct FeedMediaAttachmentCard: View {
    let attachment: FeedMediaAttachment

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if attachment.mediaType == .image || attachment.mediaType == .gif,
               let url = URL(string: attachment.url) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .empty:
                        placeholder
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    case .failure:
                        placeholder
                    @unknown default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }

            Text(attachment.mediaType.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.black.opacity(0.55))
                .clipShape(Capsule())
                .padding(10)
        }
        .frame(width: 220, height: 150)
        .background(AppPalette.surfaceRaised)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var placeholder: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(AppPalette.navy.opacity(0.15))

            Image(systemName: attachment.mediaType == .video ? "play.rectangle.fill" : "photo")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(AppPalette.navy)
        }
    }
}

struct FlexibleTagList: View {
    let tags: [String]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(tags, id: \.self) { tag in
                    Text(DashboardContentStudio.topicDisplayLabel(for: tag))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppPalette.navy)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(AppPalette.navy.opacity(0.12))
                        .clipShape(Capsule())
                }
            }
        }
    }
}
