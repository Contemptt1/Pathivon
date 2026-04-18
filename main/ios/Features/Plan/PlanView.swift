import SwiftUI

struct PlanView: View {
    @ObservedObject var session: AppSession

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                AppSurface {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionEyebrow(text: "Plan")
                        Text("Turn a real recommendation into next steps.")
                            .font(AppTypography.screenTitle)
                        Text("This page should eventually convert the chosen direction into concrete actions, sequencing, deadlines, and follow-through. That workflow has not been built yet.")
                            .foregroundStyle(.secondary)
                    }
                }

                AppSurface {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionEyebrow(text: "What planning depends on")
                        Text("Planning should happen after Pathivon can actually compare options.")
                            .font(AppTypography.sectionTitle)
                        Text("• choose a direction")
                            .foregroundStyle(.secondary)
                        Text("• identify missing coursework, applications, or credentials")
                            .foregroundStyle(.secondary)
                        Text("• sequence actions by timing and effort")
                            .foregroundStyle(.secondary)
                        Text("• track progress over time")
                            .foregroundStyle(.secondary)
                    }
                }

                AppSurface {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionEyebrow(text: "Current status")
                        Text("Plan is intentionally blank until Compare becomes real.")
                            .font(AppTypography.sectionTitle)
                        Text("That keeps the product honest and avoids giving users fake guidance.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(20)
        }
        .navigationTitle("Plan")
        .screenBackground()
    }
}
