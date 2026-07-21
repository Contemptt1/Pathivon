import SwiftUI

// MARK: - Trend line module (simulator remodel S4-D, plan §6·3)
//
// MODULE 3 of the living dashboard: the self-reported confidence trajectory
// across milestone check-ins. It draws the append-only trend the check-in card
// feeds (`AppSession.myPathTrendSeries`, already collapsed newest-wins-per-window
// by `MyPathCheckIn.trendSeries`). Honest-psychology invariant: there is NO fake
// or placeholder chart — the line only appears once there are ≥2 real points to
// connect. Below that, calm density rules:
//   • 0 points → the module is absent entirely (the dashboard omits it),
//   • 1 point  → an honest one-liner + the single value as text, never a chart,
//   • ≥2 points → the hand-drawn polyline.
//
// It is a *confidence* trajectory, so only confidence-bearing points are plotted
// (a check-in can skip confidence); the visibility threshold counts those same
// points. The axis is labeled honestly as self-reported confidence (0–100), NOT
// the engine match % — the two must never be conflated.
//
// Rendering follows the codebase idiom of hand-drawn vector visuals
// (`PathivonLogoKit`, `PDSLoadingRing`): a small `Path` polyline with point
// markers and window labels, not an imported charting dependency — it keeps the
// visual language and the calm density consistent, and stays fully deterministic.
struct MyPathTrendLineModule: View {
    /// The trend series, already collapsed to one point per window and ordered
    /// chronologically (`AppSession.myPathTrendSeries`).
    let series: [MyPathCheckIn]
    /// Draw-in animation gate. Off for debug screenshots (stable capture) and
    /// forced off under Reduce Motion (the line renders fully, frozen).
    var animateDrawIn: Bool = true

    /// What the module should show for a given series — a pure, testable
    /// projection of the honest-empty-state rules above.
    enum Presentation: Equatable {
        case hidden
        case single(MyPathCheckIn)
        case chart([MyPathCheckIn])
    }

    /// Deterministic visibility decision (plan §6·3). Only confidence-bearing
    /// points count — a confidence trend needs confidence values.
    static func presentation(for series: [MyPathCheckIn]) -> Presentation {
        let points = series.filter { $0.confidence != nil }
        switch points.count {
        case 0: return .hidden
        case 1: return .single(points[0])
        default: return .chart(points)
        }
    }

    var body: some View {
        switch Self.presentation(for: series) {
        case .hidden:
            EmptyView()
        case .single(let point):
            singleState(point)
        case .chart(let points):
            chartState(points)
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: PDS.Space.xs) {
            Text("Confidence trend")
                .font(PDS.TypeScale.sectionTitle)
                .foregroundStyle(AppPalette.ink)
            Text("How sure you've felt at each check-in — your words, not the match number.")
                .font(PDS.TypeScale.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 1-point honest state (no chart)

    private func singleState(_ point: MyPathCheckIn) -> some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            header
            HStack(spacing: PDS.Space.md) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.system(size: 15, weight: .regular))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your trend line starts after your next check-in.")
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let confidence = point.confidence {
                        Text("First point: \(confidence) / 100 self-reported confidence.")
                            .font(PDS.TypeScale.label)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, PDS.Space.lg)
            .padding(.vertical, PDS.Space.lg)
            .background(AppPalette.surfaceRaised)
            .overlay(
                RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous)
                    .stroke(AppPalette.line, lineWidth: PDS.Border.hairline)
            )
            .clipShape(RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous))
        }
    }

    // MARK: ≥2-point chart state

    private func chartState(_ points: [MyPathCheckIn]) -> some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            header
            PDSCard {
                VStack(alignment: .leading, spacing: PDS.Space.sm) {
                    MyPathTrendChart(points: points, animateDrawIn: animateDrawIn)
                        .frame(height: 172)
                    Text("Self-reported confidence, 0 (not sure) to 100 (very sure). Not the match % — this is only how you've said you feel.")
                        .font(PDS.TypeScale.label)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

// MARK: - Hand-drawn polyline (plan §6·3)
//
// A restrained PDS polyline: a faint 0/50/100 grid, a navy line connecting the
// confidence points, filled markers, each point's value above it, and short
// window labels below. Confidence maps 100 → top, 0 → bottom. The draw-in
// respects Reduce Motion: when it's on (or when `animateDrawIn` is false for a
// stable screenshot) the line renders fully, frozen — never a half-drawn frame
// the user is left with.
private struct MyPathTrendChart: View {
    let points: [MyPathCheckIn]
    var animateDrawIn: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawProgress: CGFloat = 0

    private let leftGutter: CGFloat = 26
    private let topInset: CGFloat = 18
    private let labelBand: CGFloat = 30
    private let sideInset: CGFloat = 10

    var body: some View {
        GeometryReader { geo in
            chart(in: geo.size)
        }
        .accessibilityElement()
        .accessibilityLabel("Self-reported confidence trend")
        .accessibilityValue(accessibilitySummary)
    }

    /// All geometry math lives in this plain method (not a ViewBuilder closure),
    /// so it can use local bindings and `return` freely; it hands the ZStack the
    /// precomputed marker positions.
    private func chart(in size: CGSize) -> some View {
        let plotTop = topInset
        let plotBottom = size.height - labelBand
        let plotLeft = leftGutter
        let plotRight = size.width - sideInset
        let laneWidth = (plotRight - plotLeft) / CGFloat(max(points.count, 1)) + 24

        let xs: [CGFloat] = points.indices.map { index in
            guard points.count > 1 else { return (plotLeft + plotRight) / 2 }
            let t = CGFloat(index) / CGFloat(points.count - 1)
            return plotLeft + (plotRight - plotLeft) * t
        }
        let ys: [CGFloat] = points.map { point in
            let clamped = min(100, max(0, CGFloat(point.confidence ?? 0)))
            return plotBottom - (plotBottom - plotTop) * (clamped / 100)
        }

        return ZStack(alignment: .topLeading) {
            gridlines(plotTop: plotTop, plotBottom: plotBottom, plotLeft: plotLeft, plotRight: plotRight)

            // The confidence polyline.
            linePath(xs: xs, ys: ys)
                .trim(from: 0, to: drawProgress)
                .stroke(AppPalette.navy, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))

            // Point markers, value labels, window labels.
            ForEach(Array(points.enumerated()), id: \.element.id) { index, point in
                Circle()
                    .fill(AppPalette.navy)
                    .frame(width: 7, height: 7)
                    .overlay(Circle().stroke(AppPalette.surfaceRaised, lineWidth: 1.5))
                    .position(x: xs[index], y: ys[index])
                    .opacity(drawProgress >= 0.999 ? 1 : 0.35)

                Text("\(point.confidence ?? 0)")
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(AppPalette.ink)
                    .fixedSize()
                    .position(x: xs[index], y: max(plotTop - 6, ys[index] - 14))

                Text(MyPathMilestoneWindow.shortLabel(forWindowID: point.windowID))
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(width: laneWidth)
                    .position(x: xs[index], y: plotBottom + labelBand / 2)
            }
        }
        .onAppear {
            if animateDrawIn && !reduceMotion {
                drawProgress = 0
                withAnimation(.easeOut(duration: 0.6)) { drawProgress = 1 }
            } else {
                drawProgress = 1
            }
        }
    }

    private func gridlines(plotTop: CGFloat, plotBottom: CGFloat, plotLeft: CGFloat, plotRight: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach([0, 50, 100], id: \.self) { level in
                let ly = plotBottom - (plotBottom - plotTop) * (CGFloat(level) / 100)
                Path { p in
                    p.move(to: CGPoint(x: plotLeft, y: ly))
                    p.addLine(to: CGPoint(x: plotRight, y: ly))
                }
                .stroke(AppPalette.line.opacity(level == 0 ? 1.0 : 0.6), lineWidth: PDS.Border.hairline)

                Text("\(level)")
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(.tertiary)
                    .position(x: plotLeft - 13, y: ly)
            }
        }
    }

    private func linePath(xs: [CGFloat], ys: [CGFloat]) -> Path {
        Path { path in
            for index in xs.indices {
                let point = CGPoint(x: xs[index], y: ys[index])
                if index == 0 {
                    path.move(to: point)
                } else {
                    path.addLine(to: point)
                }
            }
        }
    }

    private var accessibilitySummary: String {
        points
            .map { "\(MyPathMilestoneWindow.shortLabel(forWindowID: $0.windowID)): \($0.confidence ?? 0)" }
            .joined(separator: ", ")
    }
}
