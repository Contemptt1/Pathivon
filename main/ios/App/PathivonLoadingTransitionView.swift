import SwiftUI
import UIKit

private enum PathivonLoadingLayout {
    static let spinnerDiameter: CGFloat = 96
    static let verticalSpacing: CGFloat = 18
}

struct PathivonLoadingView: View {
    var message: String?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            // Founder decision 2026-07-06: light mode inverts — white
            // canvas, navy mark. Dark mode keeps the navy splash.
            (colorScheme == .dark ? AppPalette.authHeroNavy : AppPalette.pageBackground)

            VStack(spacing: PathivonLoadingLayout.verticalSpacing) {
                PathivonSpinner(diameter: PathivonLoadingLayout.spinnerDiameter)

                if let message, !message.isEmpty {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(colorScheme == .dark ? .white.opacity(0.72) : .secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
    }
}

// Six-segment assembly (2026-07-11): each edge of the mark is a fixed-length
// stroked segment already in its final position, offset offscreen along its
// own line and animated purely via `.offset` back to zero — inner triangle
// arrives first, then outer. Once assembled, a triangle-shaped iris opens
// through the splash and the whole mark scales past the corners with the
// destination. Key lesson carried over from the score-ring intro this
// replaces: fixed-size shapes animated only via transforms (`offset`,
// `scaleEffect`) composite on the GPU without per-frame layout/mask
// re-evaluation, which is what hitched on device the first time.
/// The splash sheet with the triangular iris punched through it: a single
/// even-odd fill (screen rect + the inner triangle scaled about its own
/// centroid). Replaces a mask/`destinationOut` compositing stack that
/// rendered the hole at the wrong scale on device — with one shape the hole
/// geometry comes from the same constants as the strokes, so the inner
/// stroke stays glued to the hole edge by construction. The path is seven
/// points; re-evaluating it per frame is negligible.
private struct PathivonIrisSheetShape: Shape {
    var holeScale: CGFloat
    let markBase: CGFloat

    var animatableData: CGFloat {
        get { holeScale }
        set { holeScale = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let square = CGRect(
            x: rect.midX - markBase / 2,
            y: rect.midY - markBase / 2,
            width: markBase,
            height: markBase
        )
        let anchor = CGPoint(
            x: square.minX + PathivonLogoGeometry.innerCentroid.x * markBase,
            y: square.minY + PathivonLogoGeometry.innerCentroid.y * markBase
        )
        func scaled(_ unit: CGPoint) -> CGPoint {
            let p = CGPoint(
                x: square.minX + unit.x * markBase,
                y: square.minY + unit.y * markBase
            )
            return CGPoint(
                x: anchor.x + (p.x - anchor.x) * holeScale,
                y: anchor.y + (p.y - anchor.y) * holeScale
            )
        }

        var path = Path()
        path.addRect(rect)
        path.move(to: scaled(PathivonLogoGeometry.innerApex))
        path.addLine(to: scaled(PathivonLogoGeometry.innerBottomLeft))
        path.addLine(to: scaled(PathivonLogoGeometry.innerBottomRight))
        path.closeSubpath()
        return path
    }
}

struct PathivonIntroTransitionView<Destination: View>: View {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.colorScheme) private var colorScheme

    let canStartAnimation: Bool
    let onFinished: (() -> Void)?
    private let destination: Destination
    /// Forces the reduced-motion variant regardless of the system setting —
    /// the animation lab's preview toggle uses this since the system
    /// `accessibilityReduceMotion` environment key isn't overridable.
    private let reduceMotionOverride: Bool?

    @State private var showSplash = true
    @State private var hasStartedAnimation = false
    @State private var segmentProgress: [CGFloat] = Array(repeating: 0, count: PathivonIntroSegment.all.count)
    @State private var holeScale: CGFloat = 0.001
    @State private var groupScale: CGFloat = 1
    @State private var strokeOpacity: CGFloat = 1
    @State private var animationTask: Task<Void, Never>?

    private var reduceMotion: Bool {
        reduceMotionOverride ?? systemReduceMotion
    }

    init(
        canStartAnimation: Bool,
        @ViewBuilder destination: () -> Destination,
        onFinished: (() -> Void)? = nil,
        reduceMotionOverride: Bool? = nil
    ) {
        self.canStartAnimation = canStartAnimation
        self.destination = destination()
        self.onFinished = onFinished
        self.reduceMotionOverride = reduceMotionOverride
    }

    var body: some View {
        ZStack {
            destination

            if showSplash {
                GeometryReader { geometry in
                    introOverlay(in: geometry.size)
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        }
        .task {
            startAnimationIfNeeded()
        }
        .onChange(of: canStartAnimation) { _, _ in
            startAnimationIfNeeded()
        }
        .onDisappear {
            animationTask?.cancel()
            animationTask = nil
        }
    }

    /// Square frame the mark assembles inside, comfortably clear of the edges.
    private func markBaseDiameter(in size: CGSize) -> CGFloat {
        min(size.width * 0.66, size.width - 96)
    }

    /// Scale at which the inner-triangle hole fully clears every screen
    /// corner. The hole is the mark's *inner* triangle — it fills only ~26%
    /// of the base frame, so circle-iris math (screen diagonal ÷ frame size)
    /// would leave most of the sheet on screen when the splash is removed.
    /// Cover test: scaling about the triangle's own centroid, the screen is
    /// fully inside the triangle once the incircle reaches past the farthest
    /// corner.
    private func revealTargetScale(in size: CGSize) -> CGFloat {
        let base = markBaseDiameter(in: size)
        let side = (PathivonLogoGeometry.innerBottomRight.x - PathivonLogoGeometry.innerBottomLeft.x) * base
        let inradius = side * sqrt(3) / 6
        let anchorOffsetY = (PathivonLogoGeometry.innerCentroid.y - 0.5) * base
        let farthestCorner = hypot(size.width / 2, size.height / 2 + abs(anchorOffsetY))
        return farthestCorner * 1.15 / inradius
    }

    /// Current on-screen offset for a segment: offscreen (by the screen
    /// diagonal, along the segment's own travel direction) at progress 0,
    /// `.zero` — its final position — at progress 1.
    private func segmentOffset(_ segment: PathivonIntroSegment, in size: CGSize) -> CGSize {
        let magnitude = hypot(size.width, size.height)
        let remaining = 1 - segmentProgress[segment.id]
        return CGSize(
            width: -segment.travelDirection.dx * magnitude * remaining,
            height: -segment.travelDirection.dy * magnitude * remaining
        )
    }

    private func introOverlay(in size: CGSize) -> some View {
        let base = markBaseDiameter(in: size)
        let strokeColor = colorScheme == .dark ? Color.white : AppPalette.navy
        let sheetColor = colorScheme == .dark ? AppPalette.authHeroNavy : AppPalette.pageBackground
        let strokeWidth = PathivonLogoGeometry.strokeWidth(forMarkSize: base)

        return ZStack {
            if reduceMotion {
                // No sliding, no iris — just the formed mark on a solid
                // sheet; the whole overlay fades via `showSplash`'s
                // `.transition(.opacity)` in `body`.
                sheetColor
                PathivonLogoMark(size: base, colorOverride: strokeColor)
            } else {
                // Splash sheet with a growing triangle-shaped hole punched
                // through it — the destination renders through the hole.
                PathivonIrisSheetShape(holeScale: holeScale, markBase: base)
                    .fill(sheetColor, style: FillStyle(eoFill: true))

                // The six edges: each slides in from offscreen; once landed,
                // the whole group scales past the corners with the hole and
                // fades — pure transforms, no animated path parameters.
                ZStack {
                    ForEach(PathivonIntroSegment.all) { segment in
                        PathivonLogoEdgeShape(start: segment.start, end: segment.end)
                            .stroke(strokeColor, style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round))
                            .frame(width: base, height: base)
                            .offset(segmentOffset(segment, in: size))
                    }
                }
                .compositingGroup()
                // Same anchor as the hole so the inner triangle's stroke
                // stays glued to the hole's edge as both ride outward.
                .scaleEffect(groupScale, anchor: PathivonLogoGeometry.innerCentroid)
                .opacity(strokeOpacity)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private func startAnimationIfNeeded() {
        guard canStartAnimation, !hasStartedAnimation else { return }
        hasStartedAnimation = true
        animationTask?.cancel()
        animationTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(PathivonIntroTiming.initialPause))
            guard !Task.isCancelled, showSplash else { return }

            if reduceMotion {
                try? await Task.sleep(for: .seconds(PathivonIntroTiming.formedHold))
                guard !Task.isCancelled, showSplash else { return }
                withAnimation(.easeOut(duration: PathivonIntroTiming.hideDuration)) {
                    showSplash = false
                }
                try? await Task.sleep(for: .seconds(PathivonIntroTiming.hideDuration))
                finishAnimation()
                return
            }

            // Wave 1 — inner triangle segments, staggered.
            for segment in PathivonIntroSegment.all where segment.wave == 1 {
                let delay = Double(segment.staggerIndex) * PathivonIntroTiming.lineStagger
                withAnimation(PathivonIntroTiming.travelAnimation.delay(delay)) {
                    segmentProgress[segment.id] = 1
                }
            }

            // Wave 2 starts `outerOverlap` before wave 1's last segment lands.
            let wave2StartDelay = max(0, PathivonIntroTiming.waveDuration - PathivonIntroTiming.outerOverlap)
            try? await Task.sleep(for: .seconds(wave2StartDelay))
            guard !Task.isCancelled, showSplash else { return }

            for segment in PathivonIntroSegment.all where segment.wave == 2 {
                let delay = Double(segment.staggerIndex) * PathivonIntroTiming.lineStagger
                withAnimation(PathivonIntroTiming.travelAnimation.delay(delay)) {
                    segmentProgress[segment.id] = 1
                }
            }

            try? await Task.sleep(for: .seconds(PathivonIntroTiming.waveDuration))
            guard !Task.isCancelled, showSplash else { return }

            try? await Task.sleep(for: .seconds(PathivonIntroTiming.formedHold))
            guard !Task.isCancelled, showSplash else { return }

            // Iris opens inside the inner triangle.
            withAnimation(.easeIn(duration: PathivonIntroTiming.irisOpenDuration)) {
                holeScale = 1
            }
            try? await Task.sleep(for: .seconds(PathivonIntroTiming.irisOpenDuration))
            guard !Task.isCancelled, showSplash else { return }

            // Hole and stroke group scale together past the corners while
            // the strokes fade — a pure scale transform, no layout touched.
            let targetScale = revealTargetScale(in: UIScreen.main.bounds.size)
            withAnimation(PathivonIntroTiming.revealAnimation) {
                holeScale = targetScale
                groupScale = targetScale
            }
            withAnimation(
                .easeOut(duration: PathivonIntroTiming.strokeFadeDuration)
                    .delay(PathivonIntroTiming.strokeFadeDelay)
            ) {
                strokeOpacity = 0
            }

            try? await Task.sleep(for: .seconds(PathivonIntroTiming.revealDuration))
            guard !Task.isCancelled, showSplash else { return }

            showSplash = false
            finishAnimation()
        }
    }

    private func finishAnimation() {
        animationTask?.cancel()
        animationTask = nil
        onFinished?()
    }
}

// MARK: - Arrival sequence (onboarding remodel P2)
//
// Beats 3/5/6/7 of the plan's §2 flow, as one continuous choreographed view:
// checkmark-in-circle → the two-triangle mark spins while the account loads →
// the triangles fade → "Welcome" fades in slowly, then out. Hands off (beat 8)
// to the existing PathivonIntroTransitionView. Reuses the locked
// PathivonLogoKit geometry, the app-cover palette (white light / navy dark),
// and PathivonWelcomeTiming. Every beat has a reduced-motion variant.

/// The checkmark stroke inside `CheckmarkCircleView`, drawn within a centered
/// square. Fixed path; only its `.trim` end is animated by the caller.
struct CheckmarkTickShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: w * 0.30, y: h * 0.52))
        path.addLine(to: CGPoint(x: w * 0.44, y: h * 0.66))
        path.addLine(to: CGPoint(x: w * 0.70, y: h * 0.36))
        return path
    }
}

/// Checkmark-in-a-circle that draws on when it appears (circle sweep, then the
/// tick). Reduced motion: the completed mark, no draw-on.
struct CheckmarkCircleView: View {
    var diameter: CGFloat = 96
    var color: Color?
    var reduceMotionOverride: Bool?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @State private var circleEnd: CGFloat = 0
    @State private var tickEnd: CGFloat = 0

    private var reduceMotion: Bool { reduceMotionOverride ?? systemReduceMotion }
    private var strokeColor: Color {
        color ?? (colorScheme == .dark ? Color.white : AppPalette.navy)
    }

    var body: some View {
        let lineWidth = max(3, diameter * 0.055)
        ZStack {
            Circle()
                .trim(from: 0, to: circleEnd)
                .stroke(strokeColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            CheckmarkTickShape()
                .trim(from: 0, to: tickEnd)
                .stroke(strokeColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
        }
        .frame(width: diameter, height: diameter)
        .accessibilityLabel("Account confirmed")
        .onAppear {
            if reduceMotion {
                circleEnd = 1
                tickEnd = 1
            } else {
                withAnimation(.easeOut(duration: PathivonWelcomeTiming.checkmarkCircleDraw)) {
                    circleEnd = 1
                }
                withAnimation(
                    .easeOut(duration: PathivonWelcomeTiming.checkmarkTickDraw)
                        .delay(PathivonWelcomeTiming.checkmarkCircleDraw * 0.7)
                ) {
                    tickEnd = 1
                }
            }
        }
    }
}

/// The full arrival interstitial (beats 3/5/6/7). `isAccountReady` gates the
/// hand-off from the spinning mark to "Welcome" — it should become true once
/// the dashboard feed has loaded, so the spinner never fades before there's a
/// feed to reveal. `onFinished` fires after "Welcome" fades out; the caller
/// then runs the existing intro (beat 8). Reduced motion collapses the whole
/// thing to a single calm "Welcome" hold so the user still lands on the feed
/// with no dead-air.
struct WelcomeInterstitialView: View {
    let isAccountReady: Bool
    var onFinished: (() -> Void)?
    var reduceMotionOverride: Bool?

    private enum Phase {
        case checkmark
        case loading
        case welcome
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @State private var phase: Phase = .checkmark
    @State private var checkmarkOpacity: CGFloat = 1
    @State private var spinnerOpacity: CGFloat = 0
    @State private var welcomeOpacity: CGFloat = 0
    @State private var accountReadyState = false
    @State private var hasStarted = false
    @State private var sequenceTask: Task<Void, Never>?

    private var reduceMotion: Bool { reduceMotionOverride ?? systemReduceMotion }
    private var coverColor: Color {
        colorScheme == .dark ? AppPalette.authHeroNavy : AppPalette.pageBackground
    }
    private var inkColor: Color {
        colorScheme == .dark ? Color.white : AppPalette.navy
    }

    var body: some View {
        ZStack {
            coverColor.ignoresSafeArea()

            if phase == .checkmark {
                CheckmarkCircleView(diameter: 96, reduceMotionOverride: reduceMotionOverride)
                    .opacity(checkmarkOpacity)
            }

            if phase == .loading {
                PathivonSpinner(diameter: 96, reduceMotionOverride: reduceMotionOverride)
                    .opacity(spinnerOpacity)
            }

            Text("Welcome")
                .font(.system(size: 40, weight: .semibold))
                .tracking(0.5)
                .foregroundStyle(inkColor)
                .opacity(welcomeOpacity)
                .accessibilityHidden(welcomeOpacity < 0.5)
        }
        .task {
            accountReadyState = isAccountReady
            startIfNeeded()
        }
        .onChange(of: isAccountReady) { _, newValue in
            accountReadyState = newValue
        }
        .onDisappear {
            sequenceTask?.cancel()
            sequenceTask = nil
        }
    }

    private func startIfNeeded() {
        guard !hasStarted else { return }
        hasStarted = true
        sequenceTask = Task { @MainActor in
            if reduceMotion {
                phase = .welcome
                withAnimation(.easeInOut(duration: PathivonWelcomeTiming.reducedMotionCrossFade)) {
                    welcomeOpacity = 1
                }
                // Still wait for the account so the feed exists behind the fade.
                await waitForAccountReady()
                try? await Task.sleep(for: .seconds(PathivonWelcomeTiming.reducedMotionHold))
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: PathivonWelcomeTiming.reducedMotionCrossFade)) {
                    welcomeOpacity = 0
                }
                try? await Task.sleep(for: .seconds(PathivonWelcomeTiming.reducedMotionCrossFade))
                onFinished?()
                return
            }

            // Beat 3 — checkmark draws on (in CheckmarkCircleView) and holds.
            try? await Task.sleep(for: .seconds(
                PathivonWelcomeTiming.checkmarkCircleDraw + PathivonWelcomeTiming.checkmarkHold
            ))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: PathivonWelcomeTiming.checkmarkFadeOut)) {
                checkmarkOpacity = 0
            }
            try? await Task.sleep(for: .seconds(PathivonWelcomeTiming.checkmarkFadeOut))
            guard !Task.isCancelled else { return }

            // Beat 5 — the mark spins while the account loads.
            phase = .loading
            withAnimation(.easeIn(duration: 0.25)) { spinnerOpacity = 1 }
            try? await Task.sleep(for: .seconds(PathivonWelcomeTiming.spinnerMinimumHold))
            await waitForAccountReady()
            guard !Task.isCancelled else { return }

            // Beat 6 — triangles fade away.
            withAnimation(.easeInOut(duration: PathivonWelcomeTiming.spinnerFadeOut)) {
                spinnerOpacity = 0
            }
            try? await Task.sleep(for: .seconds(PathivonWelcomeTiming.spinnerFadeOut))
            guard !Task.isCancelled else { return }

            // Beat 7 — "Welcome" fades in slowly, holds, fades out slowly.
            phase = .welcome
            withAnimation(.easeInOut(duration: PathivonWelcomeTiming.welcomeFadeIn)) {
                welcomeOpacity = 1
            }
            try? await Task.sleep(for: .seconds(
                PathivonWelcomeTiming.welcomeFadeIn + PathivonWelcomeTiming.welcomeHold
            ))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: PathivonWelcomeTiming.welcomeFadeOut)) {
                welcomeOpacity = 0
            }
            try? await Task.sleep(for: .seconds(PathivonWelcomeTiming.welcomeFadeOut))
            guard !Task.isCancelled else { return }

            onFinished?()
        }
    }

    /// Polls the mirrored ready flag, capped so a stalled feed load can never
    /// strand the user on the interstitial.
    private func waitForAccountReady() async {
        var waited: Double = 0
        while !accountReadyState && waited < 4.0 {
            try? await Task.sleep(for: .milliseconds(60))
            if Task.isCancelled { return }
            waited += 0.06
        }
    }
}

#Preview("Welcome interstitial") {
    WelcomeInterstitialView(isAccountReady: true)
}

#Preview("Checkmark") {
    CheckmarkCircleView()
        .padding(60)
        .background(AppPalette.pageBackground)
}

#Preview("Loading") {
    PathivonLoadingView(message: "Preparing your dashboard")
}

#Preview("Loading Dark") {
    PathivonLoadingView(message: "Preparing your dashboard")
        .preferredColorScheme(.dark)
}

#Preview("Intro") {
    PathivonIntroTransitionView(canStartAnimation: true) {
        AppBackdrop()
    }
}
