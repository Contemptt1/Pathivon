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

    private var profileReadinessItems: [String] {
        [
            session.profile.school.isEmpty ? nil : "School: \(session.profile.school)",
            session.profile.currentMajorValue.isEmpty ? nil : "Current path: \(session.profile.currentMajorValue)",
            session.profile.academicStartingPoint == nil ? nil : "Starting point: \(session.profile.academicStartingPoint?.title ?? "")",
            session.profile.alternateMajor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "Alternate path still needs to be added."
                : "Alternate path: \(session.profile.alternateMajor)",
            session.profile.primaryGoal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "Primary goal still needs to be added."
                : "Goal: \(session.profile.primaryGoal)"
        ]
        .compactMap { $0 }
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
                        Text("Your saved profile is ready. The decision engine is not.")
                            .font(AppTypography.screenTitle)
                        Text("Pathivon is now collecting the real user inputs it needs. The product logic for comparisons, ranking, and recommendations still needs to be designed and built.")
                            .foregroundStyle(.secondary)

                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(profileReadinessItems, id: \.self) { item in
                                Text("• \(item)")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                AppSurface {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionEyebrow(text: "What comes next")
                        Text("The next real product milestone is defining how Pathivon should evaluate tradeoffs for one student at a time.")
                            .font(AppTypography.sectionTitle)
                            .foregroundStyle(.secondary)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("• Define the inputs that should actually drive recommendations.")
                                .foregroundStyle(.secondary)
                            Text("• Decide how outcomes should be compared across majors, schools, and locations.")
                                .foregroundStyle(.secondary)
                            Text("• Build real scoring logic before any insight cards are shown to users.")
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                AppSurface {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionEyebrow(text: "Product status")
                        Text("Home is now a truthful shell instead of a fake dashboard.")
                            .font(AppTypography.sectionTitle)
                        Text("Keep using onboarding and account setup for real profile capture. Treat comparison and planning as the next build phase, not as finished product surfaces.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(20)
        }
        .navigationTitle("Home")
        .screenBackground()
    }
}
