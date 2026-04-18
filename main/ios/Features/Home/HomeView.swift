import SwiftUI

struct HomeView: View {
    @ObservedObject var session: AppSession
    let onOpenCompare: () -> Void
    let onOpenPlan: () -> Void
    let onOpenProfile: () -> Void

    private var primaryActionTitle: String {
        session.profile.alternateMajor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Review your profile"
            : "Compare your paths"
    }

    private var primaryAction: () -> Void {
        session.profile.alternateMajor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? onOpenProfile
            : onOpenCompare
    }

    private var firstActionSummary: String {
        if session.profile.alternateMajor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Start by checking your account and academic details before Pathivon compares anything."
        }

        return "You already have enough profile context to start a first comparison."
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                AppSurface {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionEyebrow(text: "Start here")
                        Text("Welcome, \(session.profile.displayName.isEmpty ? "student" : session.profile.displayName).")
                            .font(AppTypography.screenTitle)
                        Text(firstActionSummary)
                            .foregroundStyle(.secondary)

                        VStack(alignment: .leading, spacing: 10) {
                            Button(primaryActionTitle) {
                                primaryAction()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(AppPalette.navy)

                            HStack(spacing: 10) {
                                Button("Open plan") {
                                    onOpenPlan()
                                }
                                .buttonStyle(.bordered)
                                .tint(AppPalette.navy)

                                Button("View profile") {
                                    onOpenProfile()
                                }
                                .buttonStyle(.bordered)
                                .tint(AppPalette.navy)
                            }
                        }
                    }
                }

                AppSurface {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionEyebrow(text: "Current profile")
                        Text("\(session.profile.displayName.isEmpty ? "This student" : session.profile.displayName) is on a controlled decision path between \(session.profile.currentMajor) and \(session.profile.alternateMajor.isEmpty ? "an alternate option" : session.profile.alternateMajor).")
                            .font(AppTypography.screenTitle)
                        Text(session.snapshot.detail)
                            .foregroundStyle(.secondary)

                        HStack(spacing: 10) {
                            MetricPill(title: "Tradeoff", value: session.snapshot.tradeoff)
                            MetricPill(title: "Upside", value: session.snapshot.upside)
                        }

                        Text(session.snapshot.confidence)
                            .font(AppTypography.bodyStrong)
                            .foregroundStyle(AppPalette.navy)
                    }
                }

                AppSurface {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionEyebrow(text: "Saved scenarios")
                        Text("Return to the strongest what-if paths without rebuilding them.")
                            .foregroundStyle(.secondary)

                        ForEach(session.savedScenarios, id: \.self) { scenario in
                            HStack(alignment: .top) {
                                Circle()
                                    .fill(AppPalette.navy)
                                    .frame(width: 7, height: 7)
                                    .padding(.top, 7)

                                Text(scenario)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                ForEach(session.metrics) { metric in
                    AppSurface {
                        VStack(alignment: .leading, spacing: 8) {
                            SectionEyebrow(text: metric.label)
                            Text(metric.value)
                                .font(AppTypography.sectionTitle)
                            Text(metric.note)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                AppSurface {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionEyebrow(text: "Best next move")
                        Text(session.snapshot.headline)
                            .font(AppTypography.sectionTitle)

                        ForEach(session.nextMoves, id: \.self) { move in
                            Text("• \(move)")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(20)
        }
        .navigationTitle("Home")
        .screenBackground()
    }
}
