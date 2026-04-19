import SwiftUI

struct HomeView: View {
    @ObservedObject var session: AppSession
    let onOpenCompare: () -> Void
    let onOpenPlan: () -> Void
    let onOpenProfile: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let scenario = session.currentScenario {
                    AppSurface {
                        VStack(alignment: .leading, spacing: 14) {
                            SectionEyebrow(text: "Top recommendation")
                            Text(scenario.primaryRecommendation.label)
                                .font(AppTypography.screenTitle)
                            Text(scenario.primaryRecommendation.summary)
                                .foregroundStyle(.secondary)

                            HStack(spacing: 10) {
                                MetricPill(title: "Total score", value: "\(scenario.primaryRecommendation.scores.total)")
                                MetricPill(title: "Confidence", value: scenario.confidenceLabel)
                            }

                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(scenario.rationale, id: \.self) { item in
                                    Text("• \(item)")
                                        .foregroundStyle(.secondary)
                                }
                            }

                            HStack(spacing: 10) {
                                Button("Compare paths") {
                                    onOpenCompare()
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(AppPalette.navy)

                                Button("Open plan") {
                                    onOpenPlan()
                                }
                                .buttonStyle(.bordered)
                                .tint(AppPalette.navy)

                                Button("Save scenario") {
                                    Task {
                                        await session.saveCurrentScenario()
                                    }
                                }
                                .buttonStyle(.bordered)
                                .tint(AppPalette.navy)
                            }
                        }
                    }

                    if let backup = scenario.backupRecommendation {
                        AppSurface {
                            VStack(alignment: .leading, spacing: 12) {
                                SectionEyebrow(text: "Backup path")
                                Text(backup.label)
                                    .font(AppTypography.sectionTitle)
                                Text(backup.summary)
                                    .foregroundStyle(.secondary)
                                Text("Backup score: \(backup.scores.total)")
                                    .font(AppTypography.bodyStrong)
                                    .foregroundStyle(AppPalette.navy)
                            }
                        }
                    }

                    AppSurface {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionEyebrow(text: "Key tradeoffs")
                            ForEach(scenario.tradeoffs, id: \.self) { tradeoff in
                                Text("• \(tradeoff)")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } else {
                    AppSurface {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionEyebrow(text: "Recommendation engine")
                            Text("Finish onboarding to generate your first ranked path recommendation.")
                                .font(AppTypography.screenTitle)
                            Text("Home, Compare, and Plan only become useful once the profile is complete enough to score paths.")
                                .foregroundStyle(.secondary)

                            Button("Review profile") {
                                onOpenProfile()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(AppPalette.navy)
                        }
                    }
                }

                AppSurface {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionEyebrow(text: "Saved scenarios")
                        if session.savedScenarios.isEmpty {
                            Text("No saved scenarios yet.")
                                .font(AppTypography.sectionTitle)
                            Text("Once you save a recommendation, it will appear here so the comparison can be revisited later.")
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(session.savedScenarios.prefix(5)) { scenario in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(scenario.title)
                                        .font(AppTypography.bodyStrong)
                                    Text("Primary: \(scenario.primaryPathLabel)")
                                        .foregroundStyle(.secondary)
                                    if let backup = scenario.backupPathLabel, !backup.isEmpty {
                                        Text("Backup: \(backup)")
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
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
