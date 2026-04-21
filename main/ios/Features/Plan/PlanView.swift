import SwiftUI

struct PlanView: View {
    @ObservedObject var session: AppSession

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let plan = session.currentScenario?.plan {
                    AppSurface {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionEyebrow(text: "Plan")
                            Text(plan.title)
                                .font(AppTypography.screenTitle)
                            Text(plan.summary)
                                .foregroundStyle(.secondary)
                            MetricPill(title: "Action count", value: "\(plan.actions.count)")
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(Array(plan.actions.enumerated()), id: \.element.id) { index, action in
                            TimelineActionCard(
                                index: index + 1,
                                action: action
                            )
                        }
                    }
                } else {
                    AppSurface {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionEyebrow(text: "Plan")
                            Text("Complete onboarding to generate a first-semester action plan.")
                                .font(AppTypography.screenTitle)
                            Text("The plan takes the top-ranked recommendation and turns it into a short, manageable sequence of next moves.")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(20)
        }
        .navigationTitle("Plan")
        .screenBackground()
    }
}

private struct TimelineActionCard: View {
    let index: Int
    let action: PlanAction

    var body: some View {
        AppSurface {
            HStack(alignment: .top, spacing: 14) {
                VStack(spacing: 0) {
                    Text("\(index)")
                        .font(AppTypography.bodyStrong)
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 28)
                        .background(AppPalette.navy)
                        .clipShape(Circle())

                    Rectangle()
                        .fill(AppPalette.line)
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                        .padding(.top, 6)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(action.timing.uppercased())
                        .font(AppTypography.label)
                        .foregroundStyle(AppPalette.navy)
                    Text(action.title)
                        .font(AppTypography.sectionTitle)
                    Text(action.detail)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
