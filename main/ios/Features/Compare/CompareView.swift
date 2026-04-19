import SwiftUI

struct CompareView: View {
    @ObservedObject var session: AppSession

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let comparison = session.currentScenario?.comparison {
                    AppSurface {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionEyebrow(text: "Compare")
                            Text("\(comparison.currentLabel) versus \(comparison.alternateLabel)")
                                .font(AppTypography.screenTitle)
                            Text(comparison.summary)
                                .foregroundStyle(.secondary)
                            Text("Winner: \(comparison.winnerLabel)")
                                .font(AppTypography.bodyStrong)
                                .foregroundStyle(AppPalette.navy)
                        }
                    }

                    ForEach(comparison.rows) { row in
                        AppSurface {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(row.title)
                                    .font(.headline)

                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(comparison.currentLabel)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.secondary)
                                        Text("\(row.currentValue)")
                                            .font(AppTypography.sectionTitle)
                                    }

                                    Spacer()

                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(comparison.alternateLabel)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.secondary)
                                        Text("\(row.alternateValue)")
                                            .font(AppTypography.sectionTitle)
                                            .foregroundStyle(AppPalette.navy)
                                    }
                                }

                                Text(row.lowerIsBetter ? "Lower is better here. \(row.winner) currently has the cleaner path." : "\(row.winner) currently leads on this dimension.")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    AppSurface {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionEyebrow(text: "Why the engine decided this")
                            ForEach(comparison.rationale, id: \.self) { item in
                                Text("• \(item)")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } else {
                    AppSurface {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionEyebrow(text: "Compare")
                            Text("Complete onboarding to generate a real comparison.")
                                .font(AppTypography.screenTitle)
                            Text("This screen compares your current path against one alternate path or backup recommendation from the engine.")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(20)
        }
        .navigationTitle("Compare")
        .screenBackground()
    }
}
