import SwiftUI

struct PlanView: View {
    @ObservedObject var session: AppSession
    var showsDashboardBackButton = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .topLeading) {
            ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                if case .saved(let savedID) = session.scenarioDisplayMode,
                   let savedScenario = session.savedScenarios.first(where: { $0.id == savedID }) {
                    SavedPlanScenarioModeBanner(
                        scenario: savedScenario,
                        onReturnToLive: {
                            session.returnToLiveScenario()
                        }
                    )
                }

                if let plan = session.currentScenario?.plan {
                    PlanSection(title: "Validation before commitment", eyebrow: "Next steps") {
                        Group {
                            Text(plan.summary)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 10) {
                                MetricPill(title: "Action count", value: "\(plan.actions.count)")
                                MetricPill(title: "Mode", value: "Validate then act")
                            }
                        }
                    }

                    PlanSection(title: "Treat this like a proof sequence", eyebrow: "How to use this") {
                        Group {
                            PlanSummaryBullet(text: "Do not treat the recommendation as final just because it is leading right now.")
                            PlanSummaryBullet(text: "Use advising, sequencing, and one real-world signal to test whether the path still holds up.")
                            PlanSummaryBullet(text: "Only commit harder after the first validation moves still point in the same direction.")
                        }
                    }

                    PlanSection(title: "The real job of this plan", eyebrow: "What you are proving") {
                        Group {
                            PlanSummaryBullet(text: provingStatement(for: session))
                            PlanSummaryBullet(text: "The goal is not to do everything now. The goal is to remove the biggest uncertainty first.")
                            PlanSummaryBullet(text: "If the early signals break against the recommendation, change course early instead of defending a weak path.")
                        }
                    }

                    if !validationActions(plan).isEmpty {
                        PlanSection(title: "Validate first", eyebrow: "Stage 1") {
                            Group {
                                Text("These steps are meant to reduce the biggest risk before you commit more time, credits, or identity to the path.")
                                    .foregroundStyle(.secondary)

                                ForEach(Array(validationActions(plan).enumerated()), id: \.element.id) { index, action in
                                    TimelineActionCard(
                                        index: index + 1,
                                        action: action
                                    )
                                }
                            }
                        }
                    }

                    if !commitmentActions(plan).isEmpty {
                        PlanSection(title: "Commit next", eyebrow: "Stage 2") {
                            Group {
                                Text("These steps turn the recommendation into traction once the early signals still hold and the path is worth backing harder.")
                                    .foregroundStyle(.secondary)

                                ForEach(Array(commitmentActions(plan).enumerated()), id: \.element.id) { index, action in
                                    TimelineActionCard(
                                        index: validationActions(plan).count + index + 1,
                                        action: action
                                    )
                                }
                            }
                        }
                    }
                } else {
                    PDSEmptyState(
                        title: "Complete onboarding to generate an action plan.",
                        message: "The plan turns the recommendation into a short sequence of validation steps and follow-through.",
                        systemImage: "list.bullet.rectangle"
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
    }
}

/// Section shell matching the Simulator/Compare treatment — sections over cards.
private struct PlanSection<Content: View>: View {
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

private struct SavedPlanScenarioModeBanner: View {
    let scenario: SavedPathScenario
    let onReturnToLive: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.sm + 2) {
            PDSSectionHeader(title: "You are viewing a saved action plan.", eyebrow: "Saved scenario mode")
            Text("This plan is tied to the saved recommendation for \(scenario.primaryPathLabel), not the current live recommendation.")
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

private struct PlanSummaryBullet: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(AppPalette.navy)
                .frame(width: 8, height: 8)
                .padding(.top, 6)

            Text(text)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct TimelineActionCard: View {
    let index: Int
    let action: PlanAction

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 14) {
                VStack(spacing: 0) {
                    Text("\(index)")
                        .font(PDS.TypeScale.bodyStrong)
                        .foregroundStyle(AppPalette.navy)
                        .frame(width: 28, height: 28)

                    Rectangle()
                        .fill(AppPalette.line)
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                        .padding(.top, 6)
                }

                VStack(alignment: .leading, spacing: PDS.Space.sm) {
                    PDSStatusBadge(label: timingLabel, tone: timingTone)

                    Text(action.title)
                        .font(PDS.TypeScale.sectionTitle)
                    Text(action.detail)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private var timingLabel: String {
        normalizedTiming.uppercased()
    }

    private var timingTone: PDSStatusBadge.Tone {
        switch normalizedTiming {
        case "this week", "before registration":
            return .neutral
        case "this semester", "next":
            return .positive
        default:
            return .neutral
        }
    }

    private var normalizedTiming: String {
        let lowered = action.timing.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lowered.contains("before registration") {
            return "before registration"
        }
        if lowered.contains("week") {
            return "this week"
        }
        if lowered.contains("semester") {
            return "this semester"
        }
        if lowered.contains("next") {
            return "next"
        }
        if lowered.isEmpty {
            return "soon"
        }
        return lowered
    }
}

private extension PlanView {
    func provingStatement(for session: AppSession) -> String {
        guard let startingPoint = session.profile.academicStartingPoint else {
            return "You are proving that the current recommendation is worth acting on before it starts to shape the rest of the semester."
        }

        switch startingPoint {
        case .switchingMajor:
            return "You are proving that the upside of switching is actually worth the disruption, credit risk, and added effort."
        case .addingSecondaryPath:
            return "You are proving that the added path expands your option set enough to justify the time and workload it adds."
        case .undecided:
            return "You are proving that this is the strongest path to test first, not guessing that it is your permanent answer."
        case .declaredMajor:
            return "You are proving that staying with the current recommendation still makes more sense than changing course right now."
        }
    }

    func validationActions(_ plan: PathPlan) -> [PlanAction] {
        plan.actions.filter { action in
            let timing = action.timing.lowercased()
            return timing.contains("week") || timing.contains("before registration")
        }
    }

    func commitmentActions(_ plan: PathPlan) -> [PlanAction] {
        let validationIDs = Set(validationActions(plan).map(\.id))
        return plan.actions.filter { !validationIDs.contains($0.id) }
    }
}
