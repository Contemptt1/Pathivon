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
                        }
                    }

                    ForEach(plan.actions) { action in
                        AppSurface {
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
