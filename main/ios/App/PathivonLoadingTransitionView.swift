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
