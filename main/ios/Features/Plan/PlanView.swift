import SwiftUI

struct PlanView: View {
    @ObservedObject var session: AppSession

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                AppSurface {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionEyebrow(text: "Plan")
                        Text("Turn the comparison into one manageable semester.")
                            .font(AppTypography.screenTitle)
                        Text("The product should leave the student with actions, sequencing, and timing clarity.")
                            .foregroundStyle(.secondary)
                    }
                }

                ForEach(session.semesterPlan) { milestone in
                    AppSurface {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(milestone.phase.uppercased())
                                .font(AppTypography.label)
                                .foregroundStyle(AppPalette.navy)
                            Text(milestone.title)
                                .font(AppTypography.sectionTitle)
                            Text(milestone.detail)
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
