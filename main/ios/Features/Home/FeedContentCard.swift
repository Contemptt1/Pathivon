import AVFoundation
import LinkPresentation
import SwiftUI

// Feed post card and its media/tag subviews, extracted verbatim from
// HomeView.swift (2026-07-02 structure pass). Rendered by Home and Explore.

// MARK: - Post card (founder architecture spec 2026-07-06)
//
// Header: avatar · name · grey @handle · Follow box — relative date · ⋯ menu
// (Info page / Not interested / Report / Block). Then title, information
// clamped to 10 lines with Show more, media, link embed, and the bottom row
// (like, dislike, repost, comments, save, share). Adaptive canvas — the
// whole app sits on the page background now.

struct FeedContentCard: View {
    @ObservedObject var session: AppSession
    let item: DashboardContentMatch
    var interactionLocked: Bool = false
    @State private var showingPostDetail = false
    @State private var showingComments = false
    @State private var showingReportSheet = false
    @State private var showingCreatorProfile = false
    @State private var showingPostInfo = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // Twitter-style anatomy (founder spec 2026-07-06): the avatar forms a
        // left rail and ALL wording/media indents into the content column.
        HStack(alignment: .top, spacing: PDS.Space.sm + 2) {
            avatarColumn

            VStack(alignment: .leading, spacing: PDS.Space.md) {
            header

            PreciseTapButton(interactionLocked: interactionLocked) {
                showingPostDetail = true
            } label: {
                Text(item.post.headline)
                    .font(item.post.isArticle ? PDS.TypeScale.sectionTitle : PDS.TypeScale.bodyStrong)
                    .foregroundStyle(AppPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            FeedExpandableText(text: postInformation)

            if item.post.hasMedia {
                FeedMediaAttachmentStrip(attachments: item.post.mediaAttachments)
            }

            if let sourceURL = item.post.sourceURL,
               let url = URL(string: sourceURL) {
                FeedLinkEmbedCard(url: url, fallbackTitle: item.post.sourceLabel)
            }

            bottomRow
            }
        }
        .padding(.horizontal, PDS.Space.xxs)
        .padding(.vertical, PDS.Space.xl)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(AppPalette.line)
                .frame(height: PDS.Border.hairline)
        }
        .sheet(isPresented: $showingPostInfo) {
            FeedPostInfoSheet(session: session, item: item)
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

    /// The card shows the full information text (clamped by the expandable
    /// view); summary is the fallback when a post has no long body.
    private var postInformation: String {
        let body = item.post.body.trimmingCharacters(in: .whitespacesAndNewlines)
        return body.isEmpty ? item.post.summary : body
    }

    private var avatarColumn: some View {
        Group {
            if let creator = item.creator {
                PreciseTapButton(interactionLocked: interactionLocked) {
                    showingCreatorProfile = true
                } label: {
                    PDSAvatar(initials: FeedPostDate.initials(from: creator.displayName), size: .medium)
                }
            } else {
                PDSAvatar(initials: FeedPostDate.initials(from: item.post.sourceLabel), size: .medium)
            }
        }
    }

    // Dynamic Type: name + Follow + timestamp + menu cannot share one row at
    // accessibility sizes — the name truncated to "Pa…" and the Follow pill
    // wrapped to three lines. There the row splits in two: identity and menu on
    // top, Follow and timestamp beneath. Below accessibility sizes this is the
    // original single row, unchanged.
    private var header: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: PDS.Space.sm) {
                    HStack(alignment: .top, spacing: PDS.Space.sm) {
                        identityBlock
                        Spacer(minLength: PDS.Space.sm)
                        postMenu
                    }

                    HStack(alignment: .firstTextBaseline, spacing: PDS.Space.sm) {
                        followButton
                        Spacer(minLength: PDS.Space.sm)
                        timestampLabel
                    }
                }
            } else {
                HStack(alignment: .top, spacing: PDS.Space.sm) {
                    identityBlock
                    followButton
                    Spacer(minLength: PDS.Space.sm)
                    timestampLabel
                    postMenu
                }
            }
        }
    }

    @ViewBuilder
    private var identityBlock: some View {
        if let creator = item.creator {
            PreciseTapButton(interactionLocked: interactionLocked) {
                showingCreatorProfile = true
            } label: {
                // Handle sits under the display name (founder spec).
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(creator.displayName)
                            .font(PDS.TypeScale.bodyStrong)
                            .foregroundStyle(AppPalette.ink)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)

                        if creator.isVerified {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AppPalette.navy)
                        }
                    }

                    Text("@\(creator.handle)")
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                }
            }
        } else {
            Text(item.post.sourceLabel)
                .font(PDS.TypeScale.bodyStrong)
                .foregroundStyle(AppPalette.ink)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
        }
    }

    @ViewBuilder
    private var followButton: some View {
        if let creator = item.creator {
            FollowBoxButton(
                isFollowing: session.isFollowingCreator(creator.id),
                interactionLocked: interactionLocked
            ) {
                Task { await session.toggleCreatorFollow(creatorID: creator.id) }
            }
        }
    }

    private var timestampLabel: some View {
        Text(FeedPostDate.relativeLabel(for: item.post.publishedAt, fallback: item.post.timestampLabel))
            .font(PDS.TypeScale.callout)
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }

    private var postMenu: some View {
        Menu {
            Button {
                showingPostInfo = true
            } label: {
                Label("Info", systemImage: "info.circle")
            }

            Button {
                Task { await session.blockContent(item.post) }
            } label: {
                Label("Not interested in this post", systemImage: "hand.raised")
            }

            if item.post.kind != .marketUpdate {
                Button {
                    showingReportSheet = true
                } label: {
                    Label("Report", systemImage: "flag")
                }
            }

            if let creator = item.creator, item.post.kind != .marketUpdate {
                Button(role: .destructive) {
                    Task { await session.blockCreator(creatorID: creator.id) }
                } label: {
                    Label("Block \(creator.displayName)", systemImage: "nosign")
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
        .disabled(interactionLocked)
    }

    private var bottomRow: some View {
        HStack(spacing: PDS.Space.sm + 2) {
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

                ReactionPillButton(
                    systemImage: "arrow.2.squarepath",
                    count: session.repostCount(for: item.post.id),
                    isSelected: session.currentUserRepostedPostIDs.contains(item.post.id),
                    interactionLocked: interactionLocked
                ) {
                    Task { await session.toggleRepost(for: item.post) }
                }

                CommentsPillButton(
                    count: session.commentCount(for: item.post.id),
                    interactionLocked: interactionLocked
                ) {
                    showingComments = true
                }
            }

            Spacer()

            SaveIconButton(
                isSaved: session.isSavedContent(item.post),
                interactionLocked: interactionLocked
            ) {
                Task { await session.toggleSavedContent(item.post) }
            }

            FeedShareButton(post: item.post, interactionLocked: interactionLocked)
        }
    }
}

struct HashtagRowView: View {
    let tags: [String]
    /// Adaptive treatment; used by the post detail surface.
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
                // Session-cached loader (PDS): media stays in memory across
                // tab switches and scrolling instead of re-downloading —
                // bare AsyncImage kept no cache at all.
                PDSRemoteImage(url: url) {
                    placeholder
                }
            } else if attachment.mediaType == .video {
                FeedVideoPlayerCard(urlString: attachment.url)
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

// MARK: - Feed video player (Instagram-style, founder spec 2026-07-06)
//
// In-feed: autoplays muted; buffering shows a spinner on black; a duration
// badge sits bottom-right and fades after ~3s of viewing. Tapping toggles
// controls: center play/pause, bottom scrubber, and a fullscreen button.
// Fullscreen presents the same player (sound on) with the same controls.

@MainActor
private final class FeedVideoPlayerModel: ObservableObject {
    // nonisolated(unsafe): deinit runs off the main actor and must remove
    // the periodic observer; AVPlayer's add/removeTimeObserver are
    // thread-safe, and nothing else touches these off-actor.
    nonisolated(unsafe) let player: AVPlayer
    @Published var isBuffering = true
    @Published var isPlaying = false
    @Published var didFail = false
    @Published var progress: Double = 0
    /// Fraction of the video buffered so far — drives the loading ring.
    @Published var bufferedProgress: Double?
    @Published private(set) var durationSeconds: Double?

    nonisolated(unsafe) private var timeObserver: Any?
    private var timeControlObservation: NSKeyValueObservation?
    private var itemStatusObservation: NSKeyValueObservation?
    private var bufferObservation: NSKeyValueObservation?

    init(urlString: String) {
        if let url = URL(string: urlString) {
            let item = AVPlayerItem(url: url)
            player = AVPlayer(playerItem: item)
            itemStatusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
                Task { @MainActor in
                    guard let self else { return }
                    if item.status == .failed {
                        self.didFail = true
                        self.isBuffering = false
                    }
                }
            }
            bufferObservation = item.observe(\.loadedTimeRanges, options: [.new]) { [weak self] item, _ in
                Task { @MainActor in
                    guard let self else { return }
                    let duration = item.duration.seconds
                    guard duration.isFinite, duration > 0,
                          let range = item.loadedTimeRanges.last?.timeRangeValue
                    else { return }
                    let bufferedEnd = range.start.seconds + range.duration.seconds
                    self.bufferedProgress = max(0, min(1, bufferedEnd / duration))
                }
            }
        } else {
            player = AVPlayer()
            didFail = true
            isBuffering = false
        }

        player.isMuted = true
        timeControlObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            Task { @MainActor in
                guard let self, !self.didFail else { return }
                self.isBuffering = player.timeControlStatus == .waitingToPlayAtSpecifiedRate
                self.isPlaying = player.timeControlStatus == .playing
            }
        }

        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            Task { @MainActor in
                guard let self,
                      let duration = self.player.currentItem?.duration.seconds,
                      duration.isFinite, duration > 0
                else { return }
                self.durationSeconds = duration
                self.progress = max(0, min(1, time.seconds / duration))
            }
        }
    }

    deinit {
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
        }
    }

    var durationLabel: String? {
        guard let durationSeconds, durationSeconds.isFinite else { return nil }
        let total = Int(durationSeconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    func togglePlayback() {
        isPlaying ? player.pause() : player.play()
    }

    func seek(toProgress target: Double) {
        guard let durationSeconds else { return }
        let clamped = max(0, min(1, target))
        player.seek(
            to: CMTime(seconds: clamped * durationSeconds, preferredTimescale: 600),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        )
        progress = clamped
    }
}

/// AVPlayerLayer host — black canvas, aspect-fit video.
private struct FeedVideoSurface: UIViewRepresentable {
    let player: AVPlayer

    final class PlayerLayerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }

    func makeUIView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        view.backgroundColor = .black
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ view: PlayerLayerView, context: Context) {
        view.playerLayer.player = player
    }
}

private struct FeedVideoPlayerCard: View {
    @StateObject private var model: FeedVideoPlayerModel
    @State private var showsControls = false
    @State private var showsDurationBadge = true
    @State private var isFullscreen = false
    @State private var controlsHideTask: Task<Void, Never>?

    init(urlString: String) {
        _model = StateObject(wrappedValue: FeedVideoPlayerModel(urlString: urlString))
    }

    var body: some View {
        ZStack {
            Color.black

            FeedVideoSurface(player: model.player)

            if model.isBuffering {
                PDSLoadingRing(progress: model.bufferedProgress)
            }

            if model.didFail {
                VStack(spacing: 6) {
                    Image(systemName: "play.slash")
                        .font(.system(size: 22, weight: .regular))
                    Text("Video unavailable")
                        .font(.caption)
                }
                .foregroundStyle(.white.opacity(0.7))
            }

            if showsControls, !model.didFail {
                FeedVideoControlsOverlay(
                    model: model,
                    onFullscreen: {
                        isFullscreen = true
                        setControls(visible: false)
                    }
                )
                .transition(.opacity)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard !model.didFail else { return }
            setControls(visible: !showsControls)
        }
        .overlay(alignment: .bottomTrailing) {
            if let label = model.durationLabel, showsDurationBadge, !showsControls {
                Text(label)
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.black.opacity(0.55))
                    .clipShape(Capsule())
                    .padding(8)
                    .transition(.opacity)
            }
        }
        .onAppear {
            model.player.isMuted = true
            model.player.play()
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(3))
                withAnimation(.easeOut(duration: 0.4)) {
                    showsDurationBadge = false
                }
            }
        }
        .onDisappear {
            if !isFullscreen {
                model.player.pause()
            }
        }
        .fullScreenCover(isPresented: $isFullscreen) {
            FeedVideoFullscreenView(model: model)
        }
    }

    private func setControls(visible: Bool) {
        withAnimation(.easeInOut(duration: 0.18)) {
            showsControls = visible
        }
        controlsHideTask?.cancel()
        guard visible else { return }
        controlsHideTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.25)) {
                showsControls = false
            }
        }
    }
}

private struct FeedVideoControlsOverlay: View {
    @ObservedObject var model: FeedVideoPlayerModel
    let onFullscreen: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.35)

            Button {
                model.togglePlayback()
            } label: {
                Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 54, height: 54)
                    .background(.black.opacity(0.5))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)

            VStack {
                Spacer()
                HStack(spacing: 10) {
                    Slider(
                        value: Binding(
                            get: { model.progress },
                            set: { model.seek(toProgress: $0) }
                        ),
                        in: 0...1
                    )
                    .tint(.white)

                    Button(action: onFullscreen) {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }
        }
    }
}

private struct FeedVideoFullscreenView: View {
    @ObservedObject var model: FeedVideoPlayerModel
    @Environment(\.dismiss) private var dismiss
    @State private var showsControls = true

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            FeedVideoSurface(player: model.player)
                .ignoresSafeArea()

            if model.isBuffering {
                PDSLoadingRing(progress: model.bufferedProgress)
            }

            if showsControls {
                FeedVideoControlsOverlay(model: model, onFullscreen: { dismiss() })
                    .transition(.opacity)

                VStack {
                    HStack {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 38, height: 38)
                                .background(.black.opacity(0.5))
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    Spacer()
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.18)) {
                showsControls.toggle()
            }
        }
        .onAppear {
            // Expanded view plays with sound (feed stays muted).
            model.player.isMuted = false
            model.player.play()
        }
        .onDisappear {
            model.player.isMuted = true
        }
    }
}

// MARK: - Post header/date helpers (founder spec 2026-07-06)

enum FeedPostDate {
    /// Relative label: seconds under a minute, minutes under an hour, hours
    /// under a day, days under a week, weeks under four weeks, then the
    /// actual date.
    static func relativeLabel(for date: Date?, fallback: String) -> String {
        guard let date else { return fallback }
        let seconds = max(0, Date().timeIntervalSince(date))

        if seconds < 60 { return "\(max(1, Int(seconds)))s" }
        let minutes = Int(seconds / 60)
        if minutes < 60 { return "\(minutes)m" }
        let hours = Int(seconds / 3600)
        if hours < 24 { return "\(hours)h" }
        let days = Int(seconds / 86_400)
        if days < 7 { return "\(days)d" }
        let weeks = days / 7
        if weeks < 4 { return "\(weeks)w" }
        return Self.dayFormatter.string(from: date)
    }

    static func exactLabel(for date: Date?, fallback: String) -> String {
        guard let date else { return fallback }
        return Self.exactFormatter.string(from: date)
    }

    static func initials(from name: String) -> String {
        let parts = name.split(whereSeparator: \.isWhitespace)
        let letters = parts.prefix(2).compactMap { $0.first.map(String.init) }
        return letters.isEmpty ? "P" : letters.joined().uppercased()
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()

    private static let exactFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .long
        formatter.timeStyle = .short
        return formatter
    }()
}

/// Boxed follow control in the post header: "Follow +" → "Following".
struct FollowBoxButton: View {
    let isFollowing: Bool
    var interactionLocked: Bool = false
    let action: () -> Void

    var body: some View {
        Button {
            guard !interactionLocked else { return }
            action()
        } label: {
            Text(isFollowing ? "Following" : "Follow +")
                .font(.caption.weight(.semibold))
                .foregroundStyle(isFollowing ? AnyShapeStyle(.secondary) : AnyShapeStyle(AppPalette.navy))
                // Dynamic Type: without this the pill is compressed by the
                // header row and breaks mid-word ("Fol-/low/+").
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .overlay(
                    RoundedRectangle(cornerRadius: PDS.Radius.sm, style: .continuous)
                        .stroke(isFollowing ? AppPalette.line : AppPalette.navy.opacity(0.55), lineWidth: PDS.Border.hairline)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isFollowing ? "Unfollow" : "Follow")
    }
}

// MARK: - Expandable information text (10-line clamp + Show more)

struct FeedExpandableText: View {
    let text: String
    var lineLimit: Int = 10
    @State private var expanded = false
    @State private var clampedHeight: CGFloat = 0
    @State private var fullHeight: CGFloat = 0

    private var isTruncated: Bool {
        fullHeight > clampedHeight + 2
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.xs + 2) {
            Text(text)
                .font(PDS.TypeScale.body)
                .foregroundStyle(.secondary)
                .lineLimit(expanded ? nil : lineLimit)
                .fixedSize(horizontal: false, vertical: true)
                .background {
                    GeometryReader { proxy in
                        // task(id:) re-fires when layout settles — a single
                        // onAppear read races the first layout pass and
                        // produced phantom "Show more" buttons.
                        Color.clear.task(id: proxy.size.height) { clampedHeight = proxy.size.height }
                    }
                }
                .background {
                    // Hidden unclamped copy measures the natural height so
                    // "Show more" appears only when the text is actually cut.
                    Text(text)
                        .font(PDS.TypeScale.body)
                        .fixedSize(horizontal: false, vertical: true)
                        .hidden()
                        .background {
                            GeometryReader { proxy in
                                Color.clear.task(id: proxy.size.height) { fullHeight = proxy.size.height }
                            }
                        }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

            if isTruncated, !expanded {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        expanded = true
                    }
                } label: {
                    Text("Show more")
                        .font(PDS.TypeScale.callout.weight(.semibold))
                        .foregroundStyle(AppPalette.navy)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Link embed (article/website attachment)

/// Session cache for link metadata so cards don't refetch on every rebuild.
@MainActor
private enum FeedLinkMetadataStore {
    struct Entry {
        var title: String?
        var image: UIImage?
    }

    static var entries: [URL: Entry] = [:]
    static var failed: Set<URL> = []
}

/// Embedded link card: image from the site, then title and host. Falls back
/// to an honest icon + host row when metadata can't be fetched.
private struct FeedLinkEmbedCard: View {
    let url: URL
    let fallbackTitle: String
    @Environment(\.openURL) private var openURL
    @State private var title: String?
    @State private var image: UIImage?
    @State private var isLoading = true

    var body: some View {
        Button {
            openURL(url)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 140)
                        .clipped()
                }

                VStack(alignment: .leading, spacing: PDS.Space.xs + 2) {
                    HStack(spacing: PDS.Space.xs + 2) {
                        if image == nil {
                            Image(systemName: "link")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        Text(url.host() ?? url.absoluteString)
                            .font(PDS.TypeScale.label)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        if isLoading {
                            PathivonSpinner(size: .small)
                        }
                    }

                    Text(title ?? fallbackTitle)
                        .font(PDS.TypeScale.bodyStrong)
                        .foregroundStyle(AppPalette.ink)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(PDS.Space.md)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(AppPalette.surfaceRaised)
            .overlay(
                RoundedRectangle(cornerRadius: PDS.Radius.lg, style: .continuous)
                    .stroke(AppPalette.line, lineWidth: PDS.Border.hairline)
            )
            .clipShape(RoundedRectangle(cornerRadius: PDS.Radius.lg, style: .continuous))
        }
        .buttonStyle(.plain)
        .task(id: url) {
            await loadMetadata()
        }
        .accessibilityLabel("Open link: \(title ?? fallbackTitle)")
    }

    private func loadMetadata() async {
        if let cached = FeedLinkMetadataStore.entries[url] {
            title = cached.title
            image = cached.image
            isLoading = false
            return
        }
        if FeedLinkMetadataStore.failed.contains(url) {
            isLoading = false
            return
        }

        defer { isLoading = false }
        let provider = LPMetadataProvider()
        guard let metadata = try? await provider.startFetchingMetadata(for: url) else {
            FeedLinkMetadataStore.failed.insert(url)
            return
        }

        let fetchedTitle = metadata.title
        var fetchedImage: UIImage?
        if let imageProvider = metadata.imageProvider {
            fetchedImage = await withCheckedContinuation { continuation in
                imageProvider.loadObject(ofClass: UIImage.self) { object, _ in
                    continuation.resume(returning: object as? UIImage)
                }
            }
        }

        title = fetchedTitle
        image = fetchedImage
        FeedLinkMetadataStore.entries[url] = .init(title: fetchedTitle, image: fetchedImage)
    }
}

// MARK: - Share button (bottom row)

struct FeedShareButton: View {
    let post: DashboardContentPost
    var interactionLocked: Bool = false

    var body: some View {
        ShareLink(item: shareText) {
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(interactionLocked)
        .accessibilityLabel("Share post")
    }

    private var shareText: String {
        if let sourceURL = post.sourceURL, !sourceURL.isEmpty {
            return "\(post.title) — \(sourceURL)"
        }
        return "\(post.title) — shared from Pathivon"
    }
}

// MARK: - Post info sheet (⋯ → Info)

/// Account, exact post date, and per-post analytics. Saves and views are not
/// tracked yet — shown honestly rather than faked.
private struct FeedPostInfoSheet: View {
    @ObservedObject var session: AppSession
    let item: DashboardContentMatch
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: PDS.Space.xl) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Post info")
                        .font(PDS.TypeScale.sectionTitle)
                        .foregroundStyle(AppPalette.ink)

                    Spacer()

                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 32, height: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close")
                }

                VStack(alignment: .leading, spacing: PDS.Space.md) {
                    PDSSectionHeader(title: "Account", eyebrow: "Posted by")
                    if let creator = item.creator {
                        PDSPersonRow(
                            displayName: creator.displayName,
                            handle: creator.handle,
                            subtitle: "\(creator.roleTitle) • \(creator.organization)",
                            isVerified: creator.isVerified
                        ) { EmptyView() }
                    } else {
                        Text(item.post.sourceLabel)
                            .font(PDS.TypeScale.bodyStrong)
                            .foregroundStyle(AppPalette.ink)
                    }
                }

                VStack(alignment: .leading, spacing: PDS.Space.md) {
                    PDSSectionHeader(title: "Posted", eyebrow: "Date")
                    Text(FeedPostDate.exactLabel(for: item.post.publishedAt, fallback: item.post.timestampLabel))
                        .font(PDS.TypeScale.body)
                        .foregroundStyle(AppPalette.ink)
                }

                VStack(alignment: .leading, spacing: PDS.Space.md) {
                    PDSSectionHeader(title: "Analytics", eyebrow: "This post")
                    VStack(spacing: 0) {
                        analyticsRow("Likes", value: "\(session.likeCount(for: item.post.id))")
                        PDSDivider()
                        analyticsRow("Dislikes", value: "\(session.dislikeCount(for: item.post.id))")
                        PDSDivider()
                        analyticsRow("Comments", value: "\(session.commentCount(for: item.post.id))")
                        PDSDivider()
                        analyticsRow("Reposts", value: "\(session.repostCount(for: item.post.id))")
                        PDSDivider()
                        analyticsRow("Saves", value: "Not tracked yet")
                        PDSDivider()
                        analyticsRow("Views", value: "Not tracked yet")
                    }
                }
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, PDS.Space.xxl)
            .padding(.bottom, PDS.Space.huge)
        }
        .screenBackground()
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    private func analyticsRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(PDS.TypeScale.body)
                .foregroundStyle(AppPalette.ink)
            Spacer()
            Text(value)
                .font(PDS.TypeScale.bodyStrong)
                .foregroundStyle(value.hasPrefix("Not") ? AnyShapeStyle(.secondary) : AnyShapeStyle(AppPalette.ink))
                .monospacedDigit()
        }
        .padding(.vertical, PDS.Space.md)
    }
}
