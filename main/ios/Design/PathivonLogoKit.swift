import SwiftUI

/// Single source of truth for the triangle mark geometry (animation plan §3).
/// All values are normalized to a unit square (origin top-left, apex up);
/// renderers scale into a centered square inside whatever rect they're given.
/// Every vertex, centroid, and ratio here is tunable against the reference
/// images — nothing below is an inline literal at any call site.
enum PathivonLogoGeometry {
    // Outer triangle (equilateral, apex up).
    static let outerApex = CGPoint(x: 0.500, y: 0.220)
    static let outerBottomLeft = CGPoint(x: 0.203, y: 0.735)
    static let outerBottomRight = CGPoint(x: 0.797, y: 0.735)
    static let outerCentroid = UnitPoint(x: 0.500, y: 0.563)

    // Inner triangle (equilateral, apex up, same vertical centerline).
    static let innerApex = CGPoint(x: 0.500, y: 0.423)
    static let innerBottomLeft = CGPoint(x: 0.369, y: 0.650)
    static let innerBottomRight = CGPoint(x: 0.631, y: 0.650)
    static let innerCentroid = UnitPoint(x: 0.500, y: 0.574)

    /// Inner/outer side ratio — informational; derivable from the vertices above.
    static let sideRatio: CGFloat = 0.44

    /// Stroke width = this ratio × the outer triangle's side length, same
    /// absolute width applied to both triangles.
    static let strokeRatio: CGFloat = 0.028
    static let minStrokeWidth: CGFloat = 1.5

    static let outerSideLength: CGFloat = hypot(
        outerBottomLeft.x - outerApex.x,
        outerBottomLeft.y - outerApex.y
    )

    /// Resolved stroke width for a mark rendered at `size` points square.
    static func strokeWidth(forMarkSize size: CGFloat) -> CGFloat {
        max(minStrokeWidth, strokeRatio * outerSideLength * size)
    }

    /// Maps a unit-square point into `rect`, fit to a centered square.
    static func point(_ unit: CGPoint, in rect: CGRect) -> CGPoint {
        let side = min(rect.width, rect.height)
        let originX = rect.midX - side / 2
        let originY = rect.midY - side / 2
        return CGPoint(x: originX + unit.x * side, y: originY + unit.y * side)
    }
}

enum PathivonTriangleKind {
    case outer
    case inner
}

/// Stroked (or fillable) triangle outline — fit to a centered square inside
/// whatever rect it's drawn into. Fixed vertices; never animate its path
/// parameters, only transforms (`scaleEffect`/`rotationEffect`/`offset`)
/// applied by the caller.
struct PathivonTriangleShape: Shape {
    let kind: PathivonTriangleKind

    func path(in rect: CGRect) -> Path {
        let apex: CGPoint
        let bottomLeft: CGPoint
        let bottomRight: CGPoint
        switch kind {
        case .outer:
            apex = PathivonLogoGeometry.outerApex
            bottomLeft = PathivonLogoGeometry.outerBottomLeft
            bottomRight = PathivonLogoGeometry.outerBottomRight
        case .inner:
            apex = PathivonLogoGeometry.innerApex
            bottomLeft = PathivonLogoGeometry.innerBottomLeft
            bottomRight = PathivonLogoGeometry.innerBottomRight
        }

        var path = Path()
        path.move(to: PathivonLogoGeometry.point(apex, in: rect))
        path.addLine(to: PathivonLogoGeometry.point(bottomLeft, in: rect))
        path.addLine(to: PathivonLogoGeometry.point(bottomRight, in: rect))
        path.closeSubpath()
        return path
    }
}

/// One straight edge of the mark, drawn at its final on-screen position.
/// The intro assembly slides these into view purely via `.offset` — the
/// path itself never changes.
struct PathivonLogoEdgeShape: Shape {
    let start: CGPoint
    let end: CGPoint

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: PathivonLogoGeometry.point(start, in: rect))
        path.addLine(to: PathivonLogoGeometry.point(end, in: rect))
        return path
    }
}

/// The six edges of the mark paired with the travel direction each slides in
/// along during the intro assembly (animation plan §4). Direction vectors
/// are unit vectors along each edge's own extended line — by construction no
/// two segments' travel paths cross.
struct PathivonIntroSegment: Identifiable {
    let id: Int
    let start: CGPoint
    let end: CGPoint
    let travelDirection: CGVector
    /// 1 = inner triangle (arrives first), 2 = outer triangle.
    let wave: Int
    /// Position within its wave's stagger order (0-based).
    let staggerIndex: Int

    static let all: [PathivonIntroSegment] = [
        // Wave 1 — inner triangle.
        PathivonIntroSegment(
            id: 0,
            start: PathivonLogoGeometry.innerApex,
            end: PathivonLogoGeometry.innerBottomLeft,
            travelDirection: CGVector(dx: -0.5, dy: 0.866),
            wave: 1,
            staggerIndex: 0
        ),
        PathivonIntroSegment(
            id: 1,
            start: PathivonLogoGeometry.innerApex,
            end: PathivonLogoGeometry.innerBottomRight,
            travelDirection: CGVector(dx: -0.5, dy: -0.866),
            wave: 1,
            staggerIndex: 1
        ),
        PathivonIntroSegment(
            id: 2,
            start: PathivonLogoGeometry.innerBottomLeft,
            end: PathivonLogoGeometry.innerBottomRight,
            travelDirection: CGVector(dx: 1, dy: 0),
            wave: 1,
            staggerIndex: 2
        ),
        // Wave 2 — outer triangle.
        PathivonIntroSegment(
            id: 3,
            start: PathivonLogoGeometry.outerApex,
            end: PathivonLogoGeometry.outerBottomRight,
            travelDirection: CGVector(dx: 0.5, dy: 0.866),
            wave: 2,
            staggerIndex: 0
        ),
        PathivonIntroSegment(
            id: 4,
            start: PathivonLogoGeometry.outerApex,
            end: PathivonLogoGeometry.outerBottomLeft,
            travelDirection: CGVector(dx: 0.5, dy: -0.866),
            wave: 2,
            staggerIndex: 1
        ),
        PathivonIntroSegment(
            id: 5,
            start: PathivonLogoGeometry.outerBottomLeft,
            end: PathivonLogoGeometry.outerBottomRight,
            travelDirection: CGVector(dx: -1, dy: 0),
            wave: 2,
            staggerIndex: 2
        ),
    ]
}

/// Timing constants for the intro assembly + reveal (animation plan §4/§9).
/// All adjustable; report final values back to Luke after any tuning pass.
enum PathivonIntroTiming {
    static let initialPause: Double = 0.30
    static let lineStagger: Double = 0.10
    static let lineTravel: Double = 0.55
    static let outerOverlap: Double = 0.15
    static let formedHold: Double = 0.30
    static let irisOpenDuration: Double = 0.18
    static let revealDuration: Double = 0.50
    static let strokeFadeDelay: Double = 0.22
    static let strokeFadeDuration: Double = 0.26
    static let hideDuration: Double = 0.15

    static var travelAnimation: Animation {
        .timingCurve(0.20, 0, 0.15, 1, duration: lineTravel)
    }

    static var revealAnimation: Animation {
        .timingCurve(0.32, 0, 0.12, 1, duration: revealDuration)
    }

    /// Time from a wave's start until its last segment lands.
    static var waveDuration: Double {
        Double(2) * lineStagger + lineTravel
    }
}

/// Timing constants for the onboarding-remodel arrival sequence (plan §2,
/// beats 3/5/6/7). Lives beside `PathivonIntroTiming` by the same convention;
/// report final values to Luke after any tuning pass. Every beat has a
/// reduced-motion variant (see `WelcomeInterstitialView`).
enum PathivonWelcomeTiming {
    // Beat 3 — checkmark-in-circle draws on, then holds.
    static let checkmarkCircleDraw: Double = 0.42
    static let checkmarkTickDraw: Double = 0.28
    static let checkmarkHold: Double = 0.45
    static let checkmarkFadeOut: Double = 0.30

    // Beats 5/6 — the two-triangle mark spins while the account loads, then
    // fades away once loading is done.
    static let spinnerMinimumHold: Double = 0.6
    static let spinnerFadeOut: Double = 0.45

    // Beat 7 — "Welcome" fades in slowly, holds, fades out slowly.
    static let welcomeFadeIn: Double = 0.9
    static let welcomeHold: Double = 0.7
    static let welcomeFadeOut: Double = 0.8

    // Reduced-motion: a single calm hold on a static "Welcome", no draw-on.
    static let reducedMotionHold: Double = 0.9
    static let reducedMotionCrossFade: Double = 0.25
}

/// Static formed mark — both triangles stroked, light/dark adaptive. Caller
/// supplies an explicit `size` (no internal GeometryReader) so the stroke
/// width is resolved once per render, not recomputed from live layout.
struct PathivonLogoMark: View {
    var size: CGFloat
    var colorOverride: Color? = nil
    @Environment(\.colorScheme) private var colorScheme

    private var strokeColor: Color {
        colorOverride ?? (colorScheme == .dark ? Color.white : AppPalette.navy)
    }

    var body: some View {
        let width = PathivonLogoGeometry.strokeWidth(forMarkSize: size)
        ZStack {
            PathivonTriangleShape(kind: .outer)
                .stroke(strokeColor, style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            PathivonTriangleShape(kind: .inner)
                .stroke(strokeColor, style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Spinning-triangles loader — replaces stock indeterminate `ProgressView()`
/// everywhere (animation plan §5). Outer rotates clockwise, inner
/// counterclockwise, each around its own centroid.
struct PathivonSpinner: View {
    enum Size {
        case small
        case regular
        case large

        var diameter: CGFloat {
            switch self {
            case .small: return 16
            case .regular: return 28
            case .large: return 44
            }
        }
    }

    enum Timing {
        static let outerPeriod: Double = 1.4
        static let innerPeriod: Double = 1.1
        static let reducedMotionOpacity: Double = 0.85
    }

    private let diameter: CGFloat
    var color: Color?
    /// Forces the reduced-motion variant regardless of the system setting —
    /// the animation lab's preview toggle uses this since the system
    /// `accessibilityReduceMotion` environment key isn't overridable.
    var reduceMotionOverride: Bool? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @State private var outerAngle: Double = 0
    @State private var innerAngle: Double = 0

    init(size: Size, color: Color? = nil, reduceMotionOverride: Bool? = nil) {
        self.diameter = size.diameter
        self.color = color
        self.reduceMotionOverride = reduceMotionOverride
    }

    /// Custom diameter for sites that don't fit the small/regular/large
    /// scale — e.g. the 96 pt mark on the full-screen loading views.
    init(diameter: CGFloat, color: Color? = nil, reduceMotionOverride: Bool? = nil) {
        self.diameter = diameter
        self.color = color
        self.reduceMotionOverride = reduceMotionOverride
    }

    private var strokeColor: Color {
        color ?? (colorScheme == .dark ? Color.white : AppPalette.navy)
    }

    private var reduceMotion: Bool {
        reduceMotionOverride ?? systemReduceMotion
    }

    var body: some View {
        Group {
            if reduceMotion {
                PathivonLogoMark(size: diameter, colorOverride: strokeColor)
                    .opacity(Timing.reducedMotionOpacity)
            } else {
                let width = PathivonLogoGeometry.strokeWidth(forMarkSize: diameter)
                ZStack {
                    PathivonTriangleShape(kind: .outer)
                        .stroke(strokeColor, style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
                        .rotationEffect(.degrees(outerAngle), anchor: PathivonLogoGeometry.outerCentroid)
                    PathivonTriangleShape(kind: .inner)
                        .stroke(strokeColor, style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
                        .rotationEffect(.degrees(innerAngle), anchor: PathivonLogoGeometry.innerCentroid)
                }
                .frame(width: diameter, height: diameter)
                .onAppear {
                    withAnimation(.linear(duration: Timing.outerPeriod).repeatForever(autoreverses: false)) {
                        outerAngle = 360
                    }
                    withAnimation(.linear(duration: Timing.innerPeriod).repeatForever(autoreverses: false)) {
                        innerAngle = -360
                    }
                }
            }
        }
        .accessibilityLabel("Loading")
    }
}

#Preview("Mark — Light") {
    PathivonLogoMark(size: 120)
        .padding(40)
        .background(AppPalette.pageBackground)
}

#Preview("Mark — Dark") {
    PathivonLogoMark(size: 120)
        .padding(40)
        .background(AppPalette.authHeroNavy)
        .preferredColorScheme(.dark)
}

#Preview("Spinner sizes") {
    HStack(spacing: 24) {
        PathivonSpinner(size: .small)
        PathivonSpinner(size: .regular)
        PathivonSpinner(size: .large)
        PathivonSpinner(diameter: 96)
    }
    .padding(40)
    .background(AppPalette.pageBackground)
}
