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
                        .frame(height: chartHeight)
                    // S6-A (Dynamic Type): a hand-drawn polyline can't reflow —
                    // its in-plot labels live at fixed x-positions, so past a
                    // point they'd collide however large the canvas gets. Rather
                    // than let a low-vision user lose the numbers, the series is
                    // ALSO written out as ordinary, fully-scaling text once the
                    // reader is at an accessibility size. Same data, same honest
                    // framing, no chart required to read it.
                    if dynamicTypeSize.isAccessibilitySize {
                        Text(MyPathTrendLineModule.accessibilitySummary(for: points))
                            .font(PDS.TypeScale.callout)
                            .foregroundStyle(AppPalette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            // The chart above already carries this exact string
                            // as its VoiceOver value; don't say it twice.
                            .accessibilityHidden(true)
                    }
                    Text("Self-reported confidence, 0 (not sure) to 100 (very sure). Not the match % — this is only how you've said you feel.")
                        .font(PDS.TypeScale.label)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The plot canvas grows with Dynamic Type so the scaled in-plot labels have
    /// somewhere to go, clamped so the chart never eats a whole screen.
    @ScaledMetric(relativeTo: .caption) private var scaledChartHeight: CGFloat = 172
    private var chartHeight: CGFloat { min(max(scaledChartHeight, 172), 260) }

    /// The series in words (S6-A). Pure and `static` so it is unit-tested rather
    /// than trusted: this string IS the chart for a VoiceOver user, and it is
    /// also what a low-vision user reads at accessibility text sizes.
    ///
    /// Honest framing is baked in, not decoration: every number is named as
    /// self-reported confidence "out of 100", and the word "match" never appears
    /// — a check-in moves this line and nothing else. Abbreviated in-plot window
    /// labels ("Fall reg.") are expanded to their full names here, because a
    /// screen reader pronouncing "reg." is not a label.
    static func accessibilitySummary(for points: [MyPathCheckIn]) -> String {
        let values = points.map { max(0, min(100, $0.confidence ?? 0)) }
        guard let first = values.first, let last = values.last else {
            return "No check-ins recorded yet."
        }

        let count = points.count
        let plural = count == 1 ? "check-in" : "check-ins"
        var parts = ["\(count) \(plural), self-reported confidence out of 100."]

        parts.append(
            zip(points, values)
                .map { "\(longLabel(for: $0.0.windowID)): \($0.1)" }
                .joined(separator: ". ")
                + "."
        )

        let delta = last - first
        if delta > 0 {
            parts.append("Up \(delta) since the first check-in.")
        } else if delta < 0 {
            parts.append("Down \(-delta) since the first check-in.")
        } else {
            parts.append("Unchanged since the first check-in.")
        }

        return parts.joined(separator: " ")
    }

    /// Full milestone name for spoken/large-type output, falling back to the
    /// in-plot short label (and then to a generic term) so this can never
    /// produce an empty or misleading name.
    private static func longLabel(for windowID: String) -> String {
        MyPathMilestoneWindow.kind(forWindowID: windowID)?.displayName
            ?? MyPathMilestoneWindow.shortLabel(forWindowID: windowID)
    }}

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

    /// S6-A: the axis gutter and the label band have to grow with the type they
    /// contain, or the scaled "0 / 50 / 100" and window labels get clipped by
    /// the plot edges.
    @ScaledMetric(relativeTo: .caption) private var scaledLeftGutter: CGFloat = 26
    @ScaledMetric(relativeTo: .caption) private var scaledTopInset: CGFloat = 18
    @ScaledMetric(relativeTo: .caption) private var scaledLabelBand: CGFloat = 30
    @ScaledMetric(relativeTo: .caption) private var valueLabelLift: CGFloat = 14
    private let sideInset: CGFloat = 10

    /// The gutters grow with the type they hold, but are CAPPED: past these
    /// values they stop buying legibility and start stealing plot width, which
    /// squeezes the window labels into each other — trading one Dynamic Type
    /// problem for another. Caps are on chart chrome only; no text is capped.
    private var leftGutter: CGFloat { min(scaledLeftGutter, 40) }
    private var topInset: CGFloat { min(scaledTopInset, 28) }
    private var labelBand: CGFloat { min(scaledLabelBand, 48) }

    var body: some View {
        GeometryReader { geo in
            chart(in: geo.size)
        }
        // S6-A (honesty-critical). A `Path` polyline is literally invisible to
        // VoiceOver — without this the whole module would read as an unlabeled
        // blank. One element carrying the full series in words, framed exactly
        // the way the visible caption frames it: SELF-REPORTED confidence, never
        // the engine's match %. The two must never be conflated, in any modality.
        .accessibilityElement()
        .accessibilityLabel("Confidence trend chart. Self-reported, not the match percentage.")
        .accessibilityValue(MyPathTrendLineModule.accessibilitySummary(for: points))
    }

    /// All geometry math lives in this plain method (not a ViewBuilder closure),
    /// so it can use local bindings and `return` freely; it hands the ZStack the
    /// precomputed marker positions.
    private func chart(in size: CGSize) -> some View {
        let plotTop = topInset
        let plotBottom = size.height - labelBand
        let plotLeft = leftGutter
        let plotRight = size.width - sideInset
        // S6-A: the lane is derived from the ACTUAL spacing between markers, less
        // a gutter — the previous `span / count + 24` produced lanes exactly as
        // wide as the spacing, so neighbouring labels sat flush against each
        // other with no visible gap ("Spring reg.Summer").
        let markerSpacing = points.count > 1
            ? (plotRight - plotLeft) / CGFloat(points.count - 1)
            : max(plotRight - plotLeft, 1)
        let laneWidth = max(markerSpacing - PDS.Space.sm, 36)

        let xs: [CGFloat] = points.indices.map { index in
            guard points.count > 1 else { return (plotLeft + plotRight) / 2 }
            let t = CGFloat(index) / CGFloat(points.count - 1)
            return plotLeft + (plotRight - plotLeft) * t
        }
        // S6-A: a window label is centred on its point, so the FIRST and LAST
        // labels hung half a lane past the plot and were clipped by the card
        // edge ("Summer" lost its tail). Standard charting answer: anchor the
        // outer labels to the plot edge (leading / trailing) instead of centring
        // them, and centre only the interior ones. That keeps every label inside
        // the canvas without pulling it off its own marker into its neighbour —
        // which is what a naive centre-clamp does.
        func labelAlignment(_ index: Int) -> Alignment {
            if index == 0 { return .leading }
            if index == points.count - 1 { return .trailing }
            return .center
        }
        func labelX(_ index: Int) -> CGFloat {
            if index == 0 { return plotLeft + laneWidth / 2 }
            if index == points.count - 1 { return plotRight - laneWidth / 2 }
            return xs[index]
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
                    .lineLimit(1)
                    .fixedSize()
                    // S6-A: the lift above the marker scales with the type, so a
                    // large value label doesn't sit on top of its own point.
                    .position(x: xs[index], y: max(topInset * 0.4, ys[index] - valueLabelLift))

                Text(MyPathMilestoneWindow.shortLabel(forWindowID: point.windowID))
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    // S6-A: was `.fixedSize()`, which refuses to shrink — at
                    // accessibility sizes adjacent window labels overlapped into
                    // an unreadable smear. Shrink-to-fit inside the lane instead;
                    // the full names are spoken by the accessibility summary and
                    // written out in the accessibility-size text ledger below.
                    .minimumScaleFactor(0.6)
                    .frame(width: laneWidth, alignment: labelAlignment(index))
                    .position(x: labelX(index), y: plotBottom + labelBand / 2)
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
                    // S6-A (contrast): `.tertiary` is ~2.2:1 on the card in light
                    // mode — well under WCAG AA for text this size. These are
                    // real axis values, not decoration, so they get `.secondary`
                    // (~5.7:1). Decorative glyphs elsewhere keep `.tertiary`.
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .position(x: plotLeft / 2, y: ly)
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


}
