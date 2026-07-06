import AVFoundation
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
