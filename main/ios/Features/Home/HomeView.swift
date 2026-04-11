import SwiftUI

struct HomeView: View {
    @ObservedObject var session: AppSession

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                AppSurface {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionEyebrow(text: "Current profile")
                        Text("\(session.profile.fullName) is on a controlled decision path between \(session.profile.currentMajor) and \(session.profile.alternateMajor).")
                            .font(.system(size: 30, weight: .semibold, design: .serif))
                        Text(session.snapshot.detail)
                            .foregroundStyle(.secondary)

                        HStack(spacing: 10) {
                            MetricPill(title: "Tradeoff", value: session.snapshot.tradeoff)
                            MetricPill(title: "Upside", value: session.snapshot.upside)
                        }

                        Text(session.snapshot.confidence)
                            .font(.subheadline.weight(.semibold))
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
                                .font(.title3.weight(.semibold))
                            Text(metric.note)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                AppSurface {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionEyebrow(text: "Best next move")
                        Text(session.snapshot.headline)
                            .font(.title3.weight(.semibold))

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
