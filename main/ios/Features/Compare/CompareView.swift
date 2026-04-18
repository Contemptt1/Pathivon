import SwiftUI

struct CompareView: View {
    @ObservedObject var session: AppSession

    private var hasRequiredPaths: Bool {
        !session.profile.currentMajor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !session.profile.alternateMajor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                AppSurface {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionEyebrow(text: "Compare")
                        Text(hasRequiredPaths
                             ? "\(session.profile.currentMajor) versus \(session.profile.alternateMajor)"
                             : "Comparison setup is not ready yet.")
                            .font(AppTypography.screenTitle)
                        Text("This screen should eventually show real side-by-side tradeoffs. The scoring model, outcome weights, and recommendation logic have not been implemented yet.")
                            .foregroundStyle(.secondary)
                    }
                }

                AppSurface {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionEyebrow(text: "What this page needs")
                        Text("Before Compare can be real, Pathivon needs:")
                            .font(AppTypography.sectionTitle)
                        Text("• an explicit decision framework")
                            .foregroundStyle(.secondary)
                        Text("• weighted factors for each student")
                            .foregroundStyle(.secondary)
                        Text("• source-backed data for each path being evaluated")
                            .foregroundStyle(.secondary)
                        Text("• a transparent reason for why one option outranks another")
                            .foregroundStyle(.secondary)
                    }
                }

                AppSurface {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionEyebrow(text: "Current status")
                        Text("Use this screen as a placeholder while the real comparison system is being designed.")
                            .font(AppTypography.sectionTitle)
                        Text(hasRequiredPaths
                             ? "The profile already contains two paths, so the data entry side is ready. What is missing is the actual evaluation logic."
                             : "The profile still needs both a current path and an alternate path before comparison can start.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(20)
        }
        .navigationTitle("Compare")
        .screenBackground()
    }
}
