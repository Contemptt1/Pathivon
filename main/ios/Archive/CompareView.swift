import SwiftUI

struct CompareView: View {
    @ObservedObject var session: AppSession
    var showsDashboardBackButton = false
    @Environment(\.dismiss) private var dismiss
    @State private var debugShowWorkbench = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    CompareHubHeader(hasScenario: session.currentScenario != nil)

                    CompareHubSection(title: "Tools", eyebrow: "Start here") {
                        VStack(spacing: 0) {
                            NavigationLink {
                                SimulatorOverviewView(
                                    session: session,
                                    onOpenProfile: {},
                                    showsDashboardBackButton: true
                                )
                            } label: {
                                CompareHubActionRow(
                                    systemImage: "point.3.connected.trianglepath.dotted",
                                    title: "Open Pathivon Simulator",
                                    subtitle: "Review the active recommendation, evidence strength, and saved scenario history."
                                )
                            }
                            .buttonStyle(.plain)

                            CompareHubDivider()

                            NavigationLink {
                                ComparisonWorkbenchView(
                                    session: session,
                                    showsDashboardBackButton: true
                                )
                            } label: {
                                CompareHubActionRow(
                                    systemImage: "arrow.left.arrow.right",
                                    title: "Open comparison workbench",
                                    subtitle: "See the active path-versus-path tradeoffs and what is driving the edge."
                                )
                            }
                            .buttonStyle(.plain)

                            CompareHubDivider()

                            NavigationLink {
                                PlanView(session: session, showsDashboardBackButton: true)
                            } label: {
                                CompareHubActionRow(
                                    systemImage: "list.bullet.rectangle",
                                    title: "Move into planning",
                                    subtitle: "Carry the current recommendation into a short validation and action sequence."
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    CompareHubSection(title: "Current state", eyebrow: "Now") {
                        CompareHubSnapshotPanel(
                            scenario: session.currentScenario,
                            savedScenarioCount: session.savedScenarios.count,
                            runCount: session.recommendationRuns.count
                        )
                    }

                    CompareHubSection(title: "How Compare works", eyebrow: "Tools") {
                        VStack(spacing: 0) {
                            CompareHubFeedRow(
                                title: "Simulator",
                                detail: "Best for reading the current recommendation, score drivers, confidence level, and recent recommendation history."
                            )
                            CompareHubDivider()
                            CompareHubFeedRow(
                                title: "Workbench",
                                detail: "Best for seeing the direct gap between the current path and an alternate path across each decision dimension."
                            )
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, showsDashboardBackButton ? 52 : 16)
                .padding(.bottom, 108)
            }

            if showsDashboardBackButton {
                AppBackButton(color: AppPalette.ink) {
                    dismiss()
                }
                .padding(.leading, 12)
                .padding(.top, 10)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .screenBackground()
        .navigationDestination(isPresented: $debugShowWorkbench) {
            ComparisonWorkbenchView(session: session, showsDashboardBackButton: true)
        }
        .onAppear {
            #if DEBUG
            // Screenshot hook (same convention as -PathivonDebugInitialTab):
            // jumps straight to the workbench. Never ships: DEBUG-only.
            if ProcessInfo.processInfo.arguments.contains("-PathivonDebugOpenWorkbench") {
                debugShowWorkbench = true
            }
            #endif
        }
    }
}

private struct ComparisonWorkbenchView: View {
    @ObservedObject var session: AppSession
    var showsDashboardBackButton = false
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var subscriptions = SubscriptionService.shared
    @State private var showsPaywall = false

    private var compareDepthUnlocked: Bool {
        PlusGate.compareDepthUnlocked(hasPlus: subscriptions.hasPlus)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    if let historicalComparison = historicalComparison {
                        HistoricalRecommendationComparePanel(comparison: historicalComparison)
                    }

                    if case .saved(let savedID) = session.scenarioDisplayMode,
                       let savedScenario = session.savedScenarios.first(where: { $0.id == savedID }) {
                        SavedScenarioModeBanner(
                            scenario: savedScenario,
                            onReturnToLive: {
                                session.returnToLiveScenario()
                            }
                        )
                    }

                    if let comparison = session.currentScenario?.comparison {
                        if let scenario = session.currentScenario {
                            CompareSection(title: "How reliable this comparison is", eyebrow: "Confidence") {
                                PDSMeter(value: scenario.confidenceValue)
                                    .accessibilityLabel("Confidence")
                                    .accessibilityValue("\(scenario.confidenceLabel), \(scenario.confidenceValue) out of 100")
                                Text(scenario.confidenceSummary)
                                    .foregroundStyle(.secondary)
                                HStack(spacing: 10) {
                                    MetricPill(title: "Confidence", value: scenario.confidenceLabel)
                                    MetricPill(title: "Signal", value: "\(scenario.confidenceValue)")
                                }
                                ForEach(scenario.confidenceReasons, id: \.self) { item in
                                    CompareBullet(text: item, accent: AppPalette.success)
                                }
                            }
                        }

                        CompareSection(title: "Decision gap", eyebrow: "Tradeoffs") {
                            Text(comparison.summary)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 10) {
                                MetricPill(title: "Leaning toward", value: comparison.winnerLabel)
                                MetricPill(title: "Frame", value: "Path vs path")
                            }
                        }

                        CompareSection(title: "What is doing the work", eyebrow: "Why the edge exists") {
                            ForEach(comparison.rationale.prefix(2), id: \.self) { item in
                                CompareBullet(text: item, accent: AppPalette.navy)
                            }
                            if let sources = session.currentScenario?.primaryRecommendation.sources, !sources.isEmpty {
                                SourceCitationFooter(sources: sources)
                            }
                        }

                        CompareSection(title: "What improves and what gets weaker", eyebrow: "Gain vs give-up") {
                            if !winningRows(comparison).isEmpty {
                                CompareSummaryGroup(
                                    title: "What gets better",
                                    items: winningRows(comparison).map { gainText(for: $0, comparison: comparison) },
                                    accent: AppPalette.success
                                )
                            }

                            if !losingRows(comparison).isEmpty {
                                CompareSummaryGroup(
                                    title: "What gets weaker",
                                    items: losingRows(comparison).map { giveUpText(for: $0, comparison: comparison) },
                                    accent: AppPalette.navy
                                )
                            }
                        }

                        CompareSection(title: "Dimension by dimension", eyebrow: "Breakdown") {
                            // Free/paid seam (blueprint §3.9/§3.16): full depth
                            // is Plus once limits go live; inert until the
                            // PaywallConfig flag flip.
                            if compareDepthUnlocked {
                                VStack(spacing: 0) {
                                    ForEach(Array(comparison.rows.enumerated()), id: \.element.id) { index, row in
                                        PDSCompareRow(
                                            title: row.title,
                                            leftLabel: comparison.currentLabel,
                                            leftValue: row.currentValue,
                                            rightLabel: comparison.alternateLabel,
                                            rightValue: row.alternateValue,
                                            leadingSide: row.winner == comparison.currentLabel ? .left : .right,
                                            leadingBadgeLabel: row.winner,
                                            readout: dimensionReadout(for: row, comparison: comparison)
                                        )

                                        if index < comparison.rows.count - 1 {
                                            PDSDivider()
                                        }
                                    }
                                }
                            } else {
                                PDSLimitPromptRow(
                                    title: "The full breakdown is part of Plus",
                                    detail: "Free compare keeps the summary, the decision gap, and what improves or gets weaker. Plus adds the dimension-by-dimension readout behind the call.",
                                    onAction: { showsPaywall = true }
                                )
                            }
                        }

                        if let scenario = session.currentScenario {
                            CompareSection(title: "What could change the call", eyebrow: "Pressure points") {
                                ForEach(scenario.tradeoffs.prefix(3), id: \.self) { item in
                                    CompareBullet(text: item, accent: AppPalette.success)
                                }
                            }
                        }

                        // Honest seam note (blueprint §3.9): copy tracks the
                        // actual gate state so it never claims a lock that
                        // isn't there — or hides one that is.
                        Text(seamFootnote)
                            .font(.footnote)
                            .foregroundStyle(.tertiary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 4)
                    } else {
                        PDSEmptyState(
                            title: "Complete onboarding to generate tradeoff analysis.",
                            message: "This is where Pathivon explains what gets better, what gets weaker, and why one path currently leads.",
                            systemImage: "arrow.left.arrow.right"
                        )
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, showsDashboardBackButton ? 52 : 20)
                .padding(.bottom, 108)
            }

            if showsDashboardBackButton {
                AppBackButton(color: AppPalette.ink) {
                    dismiss()
                }
                .padding(.leading, 12)
                .padding(.top, 10)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .screenBackground()
        .sheet(isPresented: $showsPaywall) {
            NavigationStack {
                PaywallView()
            }
        }
    }

    private var seamFootnote: String {
        if !PlusGate.limitsActive {
            return "You're seeing the full comparison. Deeper tradeoff breakdowns are planned for Pathivon Plus — the recommendation itself always stays free."
        }
        if compareDepthUnlocked {
            return "You're seeing the full comparison as part of Pathivon Plus. The recommendation itself always stays free."
        }
        return "The recommendation and this comparison summary always stay free. Plus adds the dimension-by-dimension depth."
    }

    private var historicalComparison: HistoricalRecommendationComparison? {
        guard !session.recommendationRuns.isEmpty else {
            return nil
        }

        let currentRun = session.recommendationRuns[0]
        let selectedRun = session.selectedRecommendationRunID.flatMap { selectedID in
            session.recommendationRuns.first(where: { $0.id == selectedID })
        }
        let baselineRun = selectedRun?.id == currentRun.id
            ? session.recommendationRuns.dropFirst().first
            : selectedRun ?? session.recommendationRuns.dropFirst().first

        guard let baselineRun else {
            return nil
        }

        return HistoricalRecommendationComparison(current: currentRun, baseline: baselineRun)
    }
}

private struct HistoricalRecommendationComparison {
    let current: RecommendationRun
    let baseline: RecommendationRun

    var title: String {
        "Recommendation drift"
    }

    var summary: String {
        if current.primaryPathLabel != baseline.primaryPathLabel {
            return "The engine changed its top call from \(baseline.primaryPathLabel) to \(current.primaryPathLabel)."
        }

        if current.confidenceValue != baseline.confidenceValue || current.confidenceLabel != baseline.confidenceLabel {
            return "The top call held, but the confidence behind it moved."
        }

        if current.backupPathLabel != baseline.backupPathLabel {
            return "The top call held, but the fallback option changed."
        }

        return "The engine stayed on the same recommendation across both runs."
    }

    var bullets: [String] {
        var items: [String] = []

        if current.primaryPathLabel != baseline.primaryPathLabel {
            items.append("Primary path changed from \(baseline.primaryPathLabel) to \(current.primaryPathLabel).")
        } else {
            items.append("Primary path stayed at \(current.primaryPathLabel).")
        }

        if current.confidenceValue != baseline.confidenceValue || current.confidenceLabel != baseline.confidenceLabel {
            items.append("Confidence moved from \(baseline.confidenceLabel) \(baseline.confidenceValue) to \(current.confidenceLabel) \(current.confidenceValue).")
        } else {
            items.append("Confidence held at \(current.confidenceLabel) \(current.confidenceValue).")
        }

        let baselineBackup = baseline.backupPathLabel ?? "none"
        let currentBackup = current.backupPathLabel ?? "none"
        if baselineBackup != currentBackup {
            items.append("Backup path changed from \(baselineBackup) to \(currentBackup).")
        } else {
            items.append("Backup path held at \(currentBackup).")
        }

        return items
    }

    var shiftedDimensions: [DimensionShift] {
        guard
            let currentScores = current.scenario?.primaryRecommendation.scores,
            let baselineScores = baseline.scenario?.primaryRecommendation.scores
        else {
            return []
        }

        let candidates: [DimensionShift] = [
            DimensionShift(
                title: "Fit",
                baselineValue: baselineScores.fit,
                currentValue: currentScores.fit,
                higherIsBetter: true
            ),
            DimensionShift(
                title: "Efficiency",
                baselineValue: baselineScores.efficiency,
                currentValue: currentScores.efficiency,
                higherIsBetter: true
            ),
            DimensionShift(
                title: "Outcome",
                baselineValue: baselineScores.outcome,
                currentValue: currentScores.outcome,
                higherIsBetter: true
            ),
            DimensionShift(
                title: "Flexibility",
                baselineValue: baselineScores.flexibility,
                currentValue: currentScores.flexibility,
                higherIsBetter: true
            ),
            DimensionShift(
                title: "Switch friction",
                baselineValue: baselineScores.switchingFriction,
                currentValue: currentScores.switchingFriction,
                higherIsBetter: false
            )
        ]

        return candidates
            .filter { $0.delta != 0 }
            .sorted { abs($0.delta) > abs($1.delta) }
    }

    var driverBullets: [String] {
        guard let currentScenario = current.scenario else {
            return []
        }

        let baselineRationale = Set(baseline.scenario?.rationale ?? [])
        let newRationale = currentScenario.rationale.filter { !baselineRationale.contains($0) }
        if !newRationale.isEmpty {
            return Array(newRationale.prefix(3))
        }

        let baselineTradeoffs = Set(baseline.scenario?.tradeoffs ?? [])
        let newTradeoffs = currentScenario.tradeoffs.filter { !baselineTradeoffs.contains($0) }
        if !newTradeoffs.isEmpty {
            return Array(newTradeoffs.prefix(3))
        }

        return Array(currentScenario.rationale.prefix(2))
    }

    var comparisonRowShifts: [ComparisonRowShift] {
        guard
            let currentRows = current.scenario?.comparison.rows,
            let baselineRows = baseline.scenario?.comparison.rows
        else {
            return []
        }

        let baselineByTitle = Dictionary(uniqueKeysWithValues: baselineRows.map { ($0.title, $0) })
        return currentRows.compactMap { currentRow in
            guard let baselineRow = baselineByTitle[currentRow.title] else {
                return nil
            }

            let baselineGap = abs(baselineRow.alternateValue - baselineRow.currentValue)
            let currentGap = abs(currentRow.alternateValue - currentRow.currentValue)
            guard baselineGap != currentGap || baselineRow.winner != currentRow.winner else {
                return nil
            }

            return ComparisonRowShift(
                title: currentRow.title,
                baselineWinner: baselineRow.winner,
                currentWinner: currentRow.winner,
                baselineGap: baselineGap,
                currentGap: currentGap
            )
        }
        .sorted { abs($0.currentGap - $0.baselineGap) > abs($1.currentGap - $1.baselineGap) }
    }
}

private struct DimensionShift: Identifiable {
    let id = UUID()
    let title: String
    let baselineValue: Int
    let currentValue: Int
    let higherIsBetter: Bool

    var delta: Int {
        currentValue - baselineValue
    }

    var directionSummary: String {
        if higherIsBetter {
            return delta > 0
                ? "\(title) improved from \(baselineValue) to \(currentValue)."
                : "\(title) weakened from \(baselineValue) to \(currentValue)."
        }

        return delta < 0
            ? "\(title) improved from \(baselineValue) to \(currentValue) because lower is better."
            : "\(title) worsened from \(baselineValue) to \(currentValue) because lower is better."
    }
}

private struct ComparisonRowShift: Identifiable {
    let id = UUID()
    let title: String
    let baselineWinner: String
    let currentWinner: String
    let baselineGap: Int
    let currentGap: Int

    var summary: String {
        if baselineWinner != currentWinner {
            return "\(title) flipped from favoring \(baselineWinner) to favoring \(currentWinner)."
        }

        if currentGap > baselineGap {
            return "\(title) still favors \(currentWinner), and the edge widened from \(baselineGap) to \(currentGap)."
        }

        return "\(title) still favors \(currentWinner), but the edge narrowed from \(baselineGap) to \(currentGap)."
    }
}

/// Section shell for both Compare screens: PDSSectionHeader + content.
/// Mirrors the Simulator's HomeSection so the decision surfaces read as one
/// system — sections over cards.
private struct CompareSection<Content: View>: View {
    let title: String
    let eyebrow: String
    private let content: Content

    init(title: String, eyebrow: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.eyebrow = eyebrow
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            PDSSectionHeader(title: title, eyebrow: eyebrow)
            content
        }
        .padding(.top, 6)
    }
}

private struct CompareHubHeader: View {
    let hasScenario: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.sm) {
            Text("Compare")
                .font(PDS.TypeScale.display)
                .foregroundStyle(AppPalette.ink)

            Text(summaryLine)
                .font(PDS.TypeScale.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var summaryLine: String {
        hasScenario
            ? "Use this space to open the simulator, inspect the active comparison, and move from analysis into action."
            : "Once a recommendation exists, Compare becomes the place to pressure-test it before acting."
    }
}

private struct CompareHubSection<Content: View>: View {
    let title: String
    let eyebrow: String
    private let content: Content

    init(title: String, eyebrow: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.eyebrow = eyebrow
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            PDSSectionHeader(title: title, eyebrow: eyebrow)
            content
        }
    }
}

private struct CompareHubActionRow: View {
    let systemImage: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(AppPalette.navy)
                .frame(width: 24, height: 24)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(PDS.TypeScale.bodyStrong)
                    .foregroundStyle(AppPalette.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.top, 4)
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}

private struct CompareHubDivider: View {
    var body: some View {
        PDSDivider(inset: 36)
    }
}

private struct CompareHubSnapshotPanel: View {
    let scenario: PathScenario?
    let savedScenarioCount: Int
    let runCount: Int

    var body: some View {
        VStack(spacing: 0) {
            CompareHubSnapshotRow(
                label: "Current direction",
                value: scenario?.primaryRecommendation.label ?? "No active recommendation yet"
            )
            CompareHubDivider()
            CompareHubSnapshotRow(
                label: "Confidence",
                value: scenario.map { "\($0.confidenceLabel) \($0.confidenceValue)" } ?? "Waiting for simulator run"
            )
            CompareHubDivider()
            CompareHubSnapshotRow(
                label: "Saved scenarios",
                value: "\(savedScenarioCount)"
            )
            CompareHubDivider()
            CompareHubSnapshotRow(
                label: "Recorded runs",
                value: "\(runCount)"
            )
        }
    }
}

private struct CompareHubSnapshotRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .font(PDS.TypeScale.label)
                .foregroundStyle(.secondary)

            Spacer()

            Text(value)
                .font(PDS.TypeScale.bodyStrong)
                .foregroundStyle(AppPalette.ink)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 14)
    }
}

private struct CompareHubFeedRow: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(PDS.TypeScale.bodyStrong)
                .foregroundStyle(AppPalette.ink)

            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 14)
    }
}

private struct HistoricalRecommendationComparePanel: View {
    let comparison: HistoricalRecommendationComparison

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            PDSSectionHeader(title: comparison.title, eyebrow: "Run history")
            Text(comparison.summary)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                MetricPill(title: "Current", value: comparison.current.primaryPathLabel)
                MetricPill(title: "Earlier", value: comparison.baseline.primaryPathLabel)
            }

            HStack(spacing: 10) {
                MetricPill(title: "Now", value: "\(comparison.current.confidenceLabel) \(comparison.current.confidenceValue)")
                MetricPill(title: "Before", value: "\(comparison.baseline.confidenceLabel) \(comparison.baseline.confidenceValue)")
            }

            ForEach(comparison.bullets, id: \.self) { item in
                CompareBullet(text: item, accent: AppPalette.navy)
            }

            if !comparison.shiftedDimensions.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Which scoring dimensions moved")
                        .font(PDS.TypeScale.label)
                        .foregroundStyle(.secondary)

                    ForEach(comparison.shiftedDimensions.prefix(3)) { shift in
                        CompareBullet(text: shift.directionSummary, accent: AppPalette.success)
                    }
                }
            }

            if !comparison.comparisonRowShifts.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Which tradeoff edges changed")
                        .font(PDS.TypeScale.label)
                        .foregroundStyle(.secondary)

                    ForEach(comparison.comparisonRowShifts.prefix(3)) { shift in
                        CompareBullet(text: shift.summary, accent: AppPalette.navy)
                    }
                }
            }

            if !comparison.driverBullets.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Why the engine likely moved")
                        .font(PDS.TypeScale.label)
                        .foregroundStyle(.secondary)

                    ForEach(comparison.driverBullets, id: \.self) { item in
                        CompareBullet(text: item, accent: AppPalette.success)
                    }
                }
            }
        }
    }
}

private struct SavedScenarioModeBanner: View {
    let scenario: SavedPathScenario
    let onReturnToLive: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.sm + 2) {
            PDSSectionHeader(title: "You are comparing a saved snapshot.", eyebrow: "Saved scenario mode")
            Text("This view is showing the saved recommendation for \(scenario.primaryPathLabel), not your current live recommendation.")
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                MetricPill(title: "Saved", value: savedDate)
                MetricPill(title: "Primary", value: scenario.primaryPathLabel)
            }

            Button("Return to live recommendation") {
                onReturnToLive()
            }
            .pdsButton(.secondary, fullWidth: false)
        }
    }

    private var savedDate: String {
        Self.formatter.string(from: scenario.createdAt)
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
}

private struct TradeoffCallout: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Rectangle()
                .fill(AppPalette.navy)
                .frame(width: 2)

            Text(text)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct CompareBullet: View {
    let text: String
    let accent: Color

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(accent)
                .frame(width: 6, height: 16)
                .padding(.top, 2)

            Text(text)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct CompareSummaryGroup: View {
    let title: String
    let items: [String]
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(PDS.TypeScale.label)
                .foregroundStyle(.secondary)

            ForEach(items, id: \.self) { item in
                CompareBullet(text: item, accent: accent)
            }
        }
    }
}

private extension ComparisonWorkbenchView {
    func winningRows(_ comparison: PathComparison) -> [ComparisonRow] {
        comparison.rows.filter { $0.winner == comparison.winnerLabel }
    }

    func losingRows(_ comparison: PathComparison) -> [ComparisonRow] {
        comparison.rows.filter { $0.winner != comparison.winnerLabel }
    }

    func gainText(for row: ComparisonRow, comparison: PathComparison) -> String {
        let loser = losingLabel(for: row, comparison: comparison)
        if row.lowerIsBetter {
            return "\(comparison.winnerLabel) carries less \(row.title.lowercased()) than \(loser), which lowers the disruption cost if you act on it."
        }

        return "\(comparison.winnerLabel) is stronger on \(row.title.lowercased()) than \(loser), and that is part of why the overall call leans this way."
    }

    func giveUpText(for row: ComparisonRow, comparison: PathComparison) -> String {
        if row.lowerIsBetter {
            return "\(comparison.winnerLabel) gives up ground on \(row.title.lowercased()) because \(row.winner) is cleaner there, so this is one of the real costs of taking the recommendation."
        }

        return "\(comparison.winnerLabel) gives up some ground on \(row.title.lowercased()) relative to \(row.winner), so this is one area the recommendation is not trying to maximize."
    }

    func losingLabel(for row: ComparisonRow, comparison: PathComparison) -> String {
        row.winner == comparison.currentLabel ? comparison.alternateLabel : comparison.currentLabel
    }

    func dimensionReadout(for row: ComparisonRow, comparison: PathComparison) -> String {
        if row.lowerIsBetter {
            return "\(row.winner) is cleaner on \(row.title.lowercased()). Lower friction here means less disruption, fewer moving parts, and less execution drag."
        }

        return "\(row.winner) leads on \(row.title.lowercased()). This dimension is one of the reasons the overall recommendation currently leans in that direction."
    }
}
