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
                            Text("Best next path")
                                .font(AppTypography.label)
                                .foregroundStyle(AppPalette.navy)
                            Text(scenario.primaryRecommendation.label)
                                .font(AppTypography.heroTitle)
                            Text(scenario.primaryRecommendation.summary)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)

                            HStack(alignment: .top, spacing: 10) {
                                MetricPill(title: "Total score", value: "\(scenario.primaryRecommendation.scores.total)")
                                MetricPill(title: "Confidence", value: scenario.confidenceLabel)
                                if let backup = scenario.backupRecommendation {
                                    MetricPill(title: "Backup", value: backup.label)
                                }
                            }

                            VStack(alignment: .leading, spacing: 8) {
                                Text("Why this path")
                                    .font(AppTypography.sectionTitle)
                                ForEach(scenario.rationale.prefix(2), id: \.self) { item in
                                    BulletLine(text: item)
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
                                HStack(spacing: 10) {
                                    MetricPill(title: "Backup score", value: "\(backup.scores.total)")
                                    MetricPill(title: "Path type", value: backup.type.title)
                                }
                            }
                        }
                    }

                    AppSurface {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionEyebrow(text: "Key tradeoffs")
                            Text("What to watch")
                                .font(AppTypography.sectionTitle)
                            ForEach(scenario.tradeoffs, id: \.self) { tradeoff in
                                BulletLine(text: tradeoff)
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
                                SavedScenarioSummaryCard(scenario: scenario)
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

private struct SavedScenarioSummaryCard: View {
    let scenario: SavedPathScenario

    private var savedDate: String {
        Self.formatter.string(from: scenario.createdAt)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(scenario.title)
                .font(AppTypography.bodyStrong)
            Text("Primary: \(scenario.primaryPathLabel)")
                .foregroundStyle(.secondary)
            if let backup = scenario.backupPathLabel, !backup.isEmpty {
                Text("Backup: \(backup)")
                    .foregroundStyle(.secondary)
            }
            Text("Saved \(savedDate)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(AppPalette.surfaceRaised)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
}

private struct BulletLine: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(AppPalette.navy)
                .frame(width: 6, height: 6)
                .padding(.top, 7)

            Text(text)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
