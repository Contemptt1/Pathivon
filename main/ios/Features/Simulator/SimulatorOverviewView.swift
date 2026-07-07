import SwiftUI

// Simulator overview surface and its panels, extracted verbatim from
// Features/Home/HomeView.swift (2026-07-02 structure pass, blueprint §3.8).

private enum SimulatorSaveState { case idle, saving, saved, failed }

struct SimulatorOverviewView: View {
    @ObservedObject var session: AppSession
    var topContentInset: CGFloat = 56
    let onOpenProfile: () -> Void
    let showsDashboardBackButton: Bool
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var subscriptions = SubscriptionService.shared
    @State private var showsPlusOffer = true
    @State private var scenarioSaveState: SimulatorSaveState = .idle
    @State private var showsSaveLimitPrompt = false
    @State private var showsPaywall = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    if case .saved(let savedID) = session.scenarioDisplayMode,
                       let savedScenario = session.savedScenarios.first(where: { $0.id == savedID }) {
                        HomeSection(title: "Saved scenario mode", eyebrow: "Status") {
                            SavedScenarioStatusPanel(
                                scenario: savedScenario,
                                onReturnToLive: {
                                    session.returnToLiveScenario()
                                }
                            )
                        }
                    }

                    if let scenario = session.currentScenario {
                        HomeHeroDashboard(
                            scenario: scenario,
                            topInset: showsDashboardBackButton ? 56 : topContentInset
                        )
                        .padding(.horizontal, -20)

                        SimulatorSaveActionRow(
                            saveState: scenarioSaveState,
                            onSave: saveScenario
                        )

                        // Blueprint §3.8 order: recommendation → why → proof →
                        // confidence → signal breakdown.
                        HomeSection(title: "Why it wins", eyebrow: "Readout") {
                            DecisionReasonPanel(
                                rationale: Array(scenario.rationale.prefix(2))
                                    + scenario.primaryRecommendation.rationale.filter { $0.hasPrefix("Sourced") },
                                watchout: scenario.tradeoffs.first
                            )
                            if !scenario.primaryRecommendation.sources.isEmpty {
                                SourceCitationFooter(sources: scenario.primaryRecommendation.sources)
                            }
                        }

                        HomeSection(title: "Evidence strength", eyebrow: "Confidence") {
                            ConfidenceEvidencePanel(
                                confidenceLabel: scenario.confidenceLabel,
                                confidenceSummary: scenario.confidenceSummary,
                                confidenceValue: scenario.confidenceValue,
                                reasons: scenario.confidenceReasons
                            )
                        }

                        HomeSection(title: "Score drivers", eyebrow: "Signals") {
                            ScoreSignalPanel(scores: scenario.primaryRecommendation.scores)
                        }

                        if let backup = scenario.backupRecommendation, backup.label != scenario.primaryRecommendation.label {
                            HomeSection(title: "Backup path", eyebrow: "Fallback") {
                                BackupPathPanel(backup: backup)
                            }
                        }

                        HomeSection(title: "Next moves", eyebrow: "Actions") {
                            NextMoveRail(nextSteps: Array(scenario.primaryRecommendation.nextSteps.prefix(3)))
                        }

                        if showsPlusOffer {
                            PathivonPlusOffer {
                                withAnimation(.easeInOut(duration: 0.22)) {
                                    showsPlusOffer = false
                                }
                            }
                            .transition(.opacity)
                        }
                    } else {
                        EmptyHomePanel(onOpenProfile: onOpenProfile)
                    }

                    HomeSection(title: "Saved scenarios", eyebrow: "Library") {
                        SavedScenarioRail(
                            scenarios: Array(session.savedScenarios.prefix(AppSession.ContentPageSize.savedScenariosDisplay)),
                            activeScenarioID: activeSavedScenarioID,
                            onOpenScenario: { savedScenario in
                                session.openSavedScenario(savedScenario)
                            }
                        )
                    }

                    HomeSection(title: "Recommendation history", eyebrow: "Versions") {
                        RecommendationHistoryRail(
                            runs: Array(session.recommendationRuns.prefix(3)),
                            selectedRunID: session.selectedRecommendationRunID,
                            onSelectRun: { run in
                                session.selectRecommendationRunForComparison(run)
                            }
                        )
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 0)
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
        .navigationBarBackButtonHidden()
        .enablesInteractivePopGesture()
        .screenBackground()
        .onAppear {
            #if DEBUG
            // Screenshot hook (same convention as -PathivonDebugOpenWorkbench):
            // presents the save-limit sheet directly. The short delay lets the
            // hierarchy finish attaching first. Never ships: DEBUG-only.
            if ProcessInfo.processInfo.arguments.contains("-PathivonDebugShowSaveLimitSheet") {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(700))
                    showsSaveLimitPrompt = true
                }
            }
            #endif
        }
        .sheet(isPresented: $showsSaveLimitPrompt) {
            PDSLimitPromptSheet(
                title: "Saved scenarios are full",
                message: "Free accounts keep \(PlusEntitlements.freeSavedScenarioLimit) saved scenarios. Pathivon Plus lifts the limit — everything you've already saved stays yours either way.",
                onSeePlus: {
                    showsSaveLimitPrompt = false
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(450))
                        showsPaywall = true
                    }
                },
                onClose: { showsSaveLimitPrompt = false }
            )
        }
        .sheet(isPresented: $showsPaywall) {
            NavigationStack {
                PaywallView()
            }
        }
    }

    private var activeSavedScenarioID: UUID? {
        guard case .saved(let id) = session.scenarioDisplayMode else {
            return nil
        }
        return id
    }

    private func saveScenario() {
        guard scenarioSaveState != .saving else { return }
        // Free/paid seam (blueprint §3.16): inert while purchases are
        // disabled — PlusGate.limitsActive stays false until the flag flip.
        guard PlusGate.canSaveNewScenario(
            currentCount: session.savedScenarios.count,
            hasPlus: subscriptions.hasPlus
        ) else {
            showsSaveLimitPrompt = true
            return
        }
        scenarioSaveState = .saving
        Task {
            await session.saveCurrentScenario()
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.18)) {
                    let succeeded = session.syncStatusMessage?.contains("Scenario saved") == true
                    scenarioSaveState = succeeded ? .saved : .failed
                }
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(3))
                    withAnimation(.easeInOut(duration: 0.18)) {
                        scenarioSaveState = .idle
                    }
                }
            }
        }
    }
}

private struct SimulatorSaveActionRow: View {
    let saveState: SimulatorSaveState
    let onSave: () -> Void

    var body: some View {
        rowContent
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 10)
            .padding(.horizontal, 2)
    }

    @ViewBuilder private var rowContent: some View {
        switch saveState {
        case .idle:
            Button(action: onSave) {
                Label("Save this scenario", systemImage: "bookmark")
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(AppPalette.navy)
            }
            .buttonStyle(.plain)
        case .saving:
            HStack(spacing: 8) {
                ProgressView()
                    .tint(AppPalette.navy)
                    .scaleEffect(0.8)
                Text("Saving...")
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(.secondary)
            }
        case .saved:
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(AppPalette.success)
                Text("Scenario saved")
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(.secondary)
            }
        case .failed:
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.circle")
                    .foregroundStyle(.secondary)
                Text("Could not save — sign in to use this feature.")
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct PathivonPlusOffer: View {
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Pathivon Plus")
                    .font(PDS.TypeScale.bodyStrong)
                    .foregroundStyle(AppPalette.ink)

                Text("Unlock deeper evidence, more saved scenarios, and richer path comparisons.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 10)

            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss Pathivon Plus offer")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(AppPalette.navy)
                .frame(width: 3)
        }
        .overlay(alignment: .top) {
            Rectangle()
                .fill(AppPalette.line)
                .frame(height: 1)
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(AppPalette.line)
                .frame(height: 1)
        }
    }
}

private struct EmptyHomePanel: View {
    let onOpenProfile: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionEyebrow(text: "Recommendation engine")
            Text("Finish onboarding to generate your first ranked path recommendation.")
                .font(PDS.TypeScale.sectionTitle)
            Text("Home activates once Pathivon has enough context to score a path.")
                .foregroundStyle(.secondary)

            Button("Review profile") {
                onOpenProfile()
            }
            .pdsButton(.primary, fullWidth: false)
        }
    }
}

private struct HomeSection<Content: View>: View {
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

private struct HomeHeroDashboard: View {
    let scenario: PathScenario
    var topInset: CGFloat = 56
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .center, spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                HeroEyebrow(text: "Current best move")

                Spacer()

                Text("Pathivon score")
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(HeroInk.muted(colorScheme, 0.62))
            }

            CompositeScoreRing(
                score: scenario.primaryRecommendation.scores.total,
                confidence: scenario.confidenceLabel
            )
            .padding(.top, 4)

            headline
                .frame(maxWidth: .infinity)

            HStack(spacing: 10) {
                HeroStripLabel(text: scenario.primaryRecommendation.type.title)
                HeroStripDivider()
                HeroStripLabel(text: "Overall \(scenario.primaryRecommendation.scores.total)")
                HeroStripDivider()
                HeroStripLabel(text: scenario.confidenceLabel)
                HeroStripDivider()
                HeroStripLabel(text: "Data-weighted")
            }
            .lineLimit(1)
            .minimumScaleFactor(0.82)
        }
        .padding(.horizontal, 22)
        .padding(.top, topInset)
        .padding(.bottom, 22)
        .background {
            HeroBackground()
                .ignoresSafeArea(edges: .top)
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(colorScheme == .dark ? Color.white.opacity(0.12) : AppPalette.line)
                .frame(height: 1)
        }
    }

    private var headline: some View {
        VStack(alignment: .center, spacing: 12) {
            Text(scenario.primaryRecommendation.label)
                .font(heroTitleFont)
                .foregroundStyle(HeroInk.primary(colorScheme))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.72)
                .allowsTightening(true)
                .fixedSize(horizontal: false, vertical: true)

            Text(scenario.primaryRecommendation.summary)
                .font(.subheadline)
                .foregroundStyle(HeroInk.muted(colorScheme, 0.84))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)

            Text("This is the strongest current direction once fit, timing, upside, flexibility, and switching friction are blended together.")
                .font(.caption)
                .foregroundStyle(HeroInk.muted(colorScheme, 0.76))
                .multilineTextAlignment(.center)
                .lineLimit(3)
        }
    }

    private var heroTitleFont: Font {
        let count = scenario.primaryRecommendation.label.count

        switch count {
        case 0...22:
            return .system(size: 36, weight: .bold)
        case 23...38:
            return .system(size: 31, weight: .bold)
        case 39...58:
            return .system(size: 26, weight: .bold)
        default:
            return .system(size: 22, weight: .bold)
        }
    }
}

// Founder decision 2026-07-06: white canvas app-wide in light mode — the
// hero inverts (white band, navy ink/ring); dark mode keeps the brand navy.
private struct HeroBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        colorScheme == .dark ? AppPalette.homeHeroNavy : AppPalette.pageBackground
    }
}

/// Adaptive foreground colors for the hero band.
private enum HeroInk {
    static func primary(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? .white : AppPalette.ink
    }

    static func muted(_ scheme: ColorScheme, _ opacity: Double) -> Color {
        scheme == .dark ? .white.opacity(opacity) : AppPalette.ink.opacity(opacity * 0.82)
    }

    static func accent(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? .white : AppPalette.navy
    }
}

private struct HeroEyebrow: View {
    let text: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text(text.uppercased())
            .font(PDS.TypeScale.label)
            .tracking(1.4)
            .foregroundStyle(HeroInk.muted(colorScheme, 0.68))
    }
}

private struct CompositeScoreRing: View {
    let score: Int
    let confidence: String
    @State private var animatedScore: CGFloat = 0
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            Circle()
                .stroke(HeroInk.accent(colorScheme).opacity(0.14), lineWidth: 12)

            Circle()
                .trim(from: 0, to: animatedScore)
                .stroke(
                    HeroInk.accent(colorScheme),
                    style: StrokeStyle(lineWidth: 12, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            Text("\(score)")
                .font(.system(size: 38, weight: .bold))
                .foregroundStyle(HeroInk.primary(colorScheme))
                .monospacedDigit()
        }
        .frame(width: 134, height: 134)
        .onAppear {
            animateScore()
        }
        .onChange(of: score) { _, _ in
            animateScore()
        }
    }

    private func animateScore() {
        let target = CGFloat(max(0, min(score, 100))) / 100.0
        animatedScore = 0

        withAnimation(.timingCurve(0.08, 0.86, 0.14, 1.0, duration: 1.05)) {
            animatedScore = target
        }
    }
}

private struct HeroStripLabel: View {
    let text: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text(text)
            .font(PDS.TypeScale.label)
            .foregroundStyle(HeroInk.muted(colorScheme, 0.86))
    }
}

private struct HeroStripDivider: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Rectangle()
            .fill(colorScheme == .dark ? Color.white.opacity(0.22) : AppPalette.line)
            .frame(width: 1, height: 14)
    }
}

private struct ScoreSignalPanel: View {
    let scores: RecommendationScores

    var body: some View {
        VStack(spacing: PDS.Space.lg) {
            SignalRow(label: "Fit", value: scores.fit)
            SignalRow(label: "Efficiency", value: scores.efficiency)
            SignalRow(label: "Outcome", value: scores.outcome)
            SignalRow(label: "Flexibility", value: scores.flexibility)
            SignalRow(label: "Low switching friction", value: 100 - scores.switchingFriction)
        }
    }
}

private struct SignalRow: View {
    let label: String
    let value: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(label)
                    .font(PDS.TypeScale.callout.weight(.semibold))
                    .foregroundStyle(AppPalette.ink)
                Spacer()
                Text("\(value)")
                    .font(PDS.TypeScale.bodyStrong)
                    .foregroundStyle(AppPalette.ink)
                    .monospacedDigit()
            }
            PDSMeter(value: value)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label)
        .accessibilityValue("\(value) out of 100")
    }
}

private struct DecisionReasonPanel: View {
    let rationale: [String]
    let watchout: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(rationale, id: \.self) { item in
                CompactBullet(text: item, accent: AppPalette.navy, textColor: AppPalette.ink)
            }

            if let watchout, !watchout.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Main watchout")
                        .font(PDS.TypeScale.label)
                        .foregroundStyle(.secondary)
                    Text(watchout)
                        .foregroundStyle(.secondary)
                }
                .padding(.leading, 12)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(AppPalette.navy)
                        .frame(width: 2)
                }
            }
        }
    }
}

/// "Show your work" footer — lists the sources behind any cited figures.
/// Renders only when citations exist; the engine never invents one.
/// Rendered through PDSProofBlock (blueprint §3.8): monospace evidence lines,
/// same dedupe/sort and caveat selection as before.
struct SourceCitationFooter: View {
    let sources: [SourceCitation]

    var body: some View {
        PDSProofBlock(
            lines: Array(Set(sources))
                .sorted(by: { $0.label < $1.label })
                .map { source in
                    PDSProofLine(text: source.label, url: URL(string: source.url))
                },
            caveat: sources.compactMap(\.caveat).first
        )
        .padding(.top, 4)
        .accessibilityLabel("Data sources: \(sources.map(\.label).joined(separator: ", "))")
    }
}

private struct BackupPathPanel: View {
    let backup: PathRecommendation

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(backup.label)
                    .font(PDS.TypeScale.sectionTitle)

                Spacer()

                Text("\(backup.scores.total)")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(AppPalette.navy)
            }

            Text(backup.summary)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                MiniStat(title: "Type", value: backup.type.title)
                MiniStat(title: "Use case", value: "Fallback")
            }
        }
    }
}

private struct ConfidenceEvidencePanel: View {
    let confidenceLabel: String
    let confidenceSummary: String
    let confidenceValue: Int
    let reasons: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(confidenceLabel)
                    .font(PDS.TypeScale.sectionTitle)
                    .foregroundStyle(AppPalette.ink)

                Spacer()

                Text("\(confidenceValue)")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(AppPalette.navy)
                    .monospacedDigit()
            }

            PDSMeter(value: confidenceValue)
                .accessibilityLabel("Confidence")
                .accessibilityValue("\(confidenceLabel), \(confidenceValue) out of 100")

            Text(confidenceSummary)
                .foregroundStyle(.secondary)

            ForEach(reasons, id: \.self) { reason in
                CompactBullet(text: reason, accent: AppPalette.navy, textColor: AppPalette.ink)
            }
        }
    }
}

private struct NextMoveRail: View {
    let nextSteps: [String]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(Array(nextSteps.enumerated()), id: \.offset) { index, step in
                    NextStepCard(index: index + 1, text: step)
                }
            }
        }
    }
}

private struct NextStepCard: View {
    let index: Int
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(format: "%02d", index))
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(AppPalette.navy)

            Text(text)
                .font(.subheadline)
                .foregroundStyle(AppPalette.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(18)
        .frame(width: 220)
        .frame(minHeight: 130, alignment: .topLeading)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(AppPalette.line)
                .frame(width: 1)
        }
    }
}

private struct SavedScenarioStatusPanel: View {
    let scenario: SavedPathScenario
    let onReturnToLive: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("You are viewing a saved snapshot of \(scenario.primaryPathLabel).")
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                MiniStat(title: "Saved", value: savedDate)
                MiniStat(title: "Primary", value: scenario.primaryPathLabel)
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

private struct SavedScenarioRail: View {
    let scenarios: [SavedPathScenario]
    let activeScenarioID: UUID?
    let onOpenScenario: (SavedPathScenario) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if scenarios.isEmpty {
                Text("No saved scenarios yet.")
                    .font(PDS.TypeScale.sectionTitle)
                Text("Saved decisions will appear here for reuse and comparison.")
                    .foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(scenarios) { scenario in
                            SavedScenarioSummaryCard(
                                scenario: scenario,
                                isActive: scenario.id == activeScenarioID,
                                onOpen: {
                                    onOpenScenario(scenario)
                                }
                            )
                        }
                    }
                }
            }
        }
    }
}

private struct SavedScenarioSummaryCard: View {
    let scenario: SavedPathScenario
    let isActive: Bool
    let onOpen: () -> Void

    private var savedDate: String {
        Self.formatter.string(from: scenario.createdAt)
    }

    var body: some View {
        Button {
            onOpen()
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Circle()
                        .fill(AppPalette.navy.opacity(0.12))
                        .frame(width: 34, height: 34)
                        .overlay(
                            Image(systemName: isActive ? "bookmark.fill" : "bookmark")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(AppPalette.navy)
                        )

                    Spacer()

                    Text(savedDate)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Text(scenario.title)
                    .font(PDS.TypeScale.bodyStrong)
                    .lineLimit(2)
                    .foregroundStyle(AppPalette.ink)

                Text("Primary: \(scenario.primaryPathLabel)")
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                if let backup = scenario.backupPathLabel, !backup.isEmpty {
                    Text("Backup: \(backup)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Text(isActive ? "Currently open" : "Open snapshot")
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(AppPalette.navy)
            }
            .padding(16)
            .frame(width: 220, alignment: .leading)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(isActive ? AppPalette.navy : AppPalette.line)
                    .frame(width: 2)
            }
        }
        .buttonStyle(.plain)
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .none
        return formatter
    }()
}

private struct RecommendationHistoryRail: View {
    let runs: [RecommendationRun]
    let selectedRunID: UUID?
    let onSelectRun: (RecommendationRun) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if runs.isEmpty {
                Text("No recommendation history yet.")
                    .font(PDS.TypeScale.sectionTitle)
                Text("Recent engine runs will appear here after onboarding or profile changes.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(runs.enumerated()), id: \.element.id) { index, run in
                    RecommendationHistoryRow(
                        run: run,
                        previousRun: nextOlderRun(after: index),
                        isLatest: index == 0,
                        isSelected: run.id == selectedRunID,
                        onSelect: {
                            onSelectRun(run)
                        }
                    )
                }
            }
        }
    }

    private func nextOlderRun(after index: Int) -> RecommendationRun? {
        let olderIndex = index + 1
        guard runs.indices.contains(olderIndex) else {
            return nil
        }
        return runs[olderIndex]
    }
}

private struct RecommendationHistoryRow: View {
    let run: RecommendationRun
    let previousRun: RecommendationRun?
    let isLatest: Bool
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button {
            onSelect()
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(run.primaryPathLabel)
                        .font(PDS.TypeScale.bodyStrong)
                        .foregroundStyle(AppPalette.ink)

                    Spacer()

                    Text(runDate)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 10) {
                    MiniStat(title: "Confidence", value: "\(run.confidenceLabel) \(run.confidenceValue)")
                    MiniStat(title: "Source", value: sourceLabel)
                }

                if let changeSummary {
                    Text(changeSummary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Text(isLatest ? "Current latest recommendation run." : "Earlier recorded recommendation snapshot.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Text(isSelected ? "Selected for compare" : "Compare against current")
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(AppPalette.navy)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
        .padding(.vertical, 4)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(isSelected || isLatest ? AppPalette.navy : AppPalette.line)
                .frame(width: isSelected ? 3 : 2)
        }
        .padding(.leading, 14)
    }

    private var sourceLabel: String {
        switch run.source {
        case .onboarding:
            return "Onboarding"
        case .profileUpdate:
            return "Profile update"
        case .accountSetup:
            return "Account setup"
        case .resync:
            return "Resync"
        }
    }

    private var changeSummary: String? {
        guard let previousRun else {
            return nil
        }

        if previousRun.primaryPathLabel != run.primaryPathLabel {
            return "Primary path changed from \(previousRun.primaryPathLabel) to \(run.primaryPathLabel)."
        }

        if previousRun.confidenceLabel != run.confidenceLabel || previousRun.confidenceValue != run.confidenceValue {
            return "Primary path held, but confidence moved from \(previousRun.confidenceLabel) \(previousRun.confidenceValue) to \(run.confidenceLabel) \(run.confidenceValue)."
        }

        if previousRun.backupPathLabel != run.backupPathLabel {
            let previousBackup = previousRun.backupPathLabel ?? "none"
            let currentBackup = run.backupPathLabel ?? "none"
            return "Primary path held, but backup changed from \(previousBackup) to \(currentBackup)."
        }

        return "Recommendation remained stable across this run."
    }

    private var runDate: String {
        Self.formatter.string(from: run.createdAt)
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()
}

private struct MiniStat: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(PDS.TypeScale.label)
                .foregroundStyle(.secondary)
            Text(value)
                .font(PDS.TypeScale.bodyStrong)
                .foregroundStyle(AppPalette.ink)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(AppPalette.line)
                .frame(width: 1)
        }
    }
}

private struct CompactBullet: View {
    let text: String
    let accent: Color
    let textColor: Color

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Capsule()
                .fill(accent)
                .frame(width: 5, height: 18)
                .padding(.top, 2)

            Text(text)
                .foregroundStyle(textColor)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

