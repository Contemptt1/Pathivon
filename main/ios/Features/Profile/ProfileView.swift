import SwiftUI

struct ProfileView: View {
    private enum ActiveSheet: String, Identifiable {
        case editProfile

        var id: String { rawValue }
    }

    @ObservedObject var session: AppSession
    @State private var activeSheet: ActiveSheet?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                AppSurface {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionEyebrow(text: "Student")
                        Text(session.profile.fullName)
                            .font(.system(size: 30, weight: .semibold, design: .serif))
                        Text(session.profile.school)
                        Text(session.profile.summaryLine)
                            .foregroundStyle(.secondary)

                        HStack {
                            Button("Edit profile") {
                                activeSheet = .editProfile
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(AppPalette.navy)

                            Button("Sign out") {
                                Task {
                                    await session.signOut()
                                }
                            }
                            .buttonStyle(.bordered)
                            .tint(AppPalette.navy)
                        }
                    }
                }

                AppSurface {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionEyebrow(text: "Supabase")
                        Text(session.supabaseStatusText)
                            .font(.subheadline)
                        Text("Signed in as \(session.profile.email.isEmpty ? "not set" : session.profile.email)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(session.profile.isSchoolVerified ? "School verification is active." : "School verification is pending.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if let syncStatusMessage = session.syncStatusMessage {
                            Text(syncStatusMessage)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }

                        Button("Resync from Supabase") {
                            Task {
                                await session.resyncFromSupabase()
                            }
                        }
                        .buttonStyle(.bordered)
                        .tint(AppPalette.navy)
                    }
                }

                AppSurface {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionEyebrow(text: "Career interests")
                        ForEach(session.profile.interestTags, id: \.self) { interest in
                            Text(interest)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(AppPalette.navy.opacity(0.08))
                                .clipShape(Capsule())
                        }
                    }
                }

                AppSurface {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionEyebrow(text: "Data sources")
                        ForEach(session.dataSources, id: \.self) { source in
                            Text("• \(source)")
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                AppSurface {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionEyebrow(text: "Storage")
                        Text("This app keeps a local cache on device and now syncs the profile to Supabase when you are signed in.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        Button("Reset local demo state") {
                            session.resetDemoState()
                        }
                        .buttonStyle(.bordered)
                        .tint(.red)
                    }
                }
            }
            .padding(20)
        }
        .navigationTitle("Profile")
        .screenBackground()
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .editProfile:
                ProfileEditorView(
                    profile: session.profile,
                    onSave: { updatedProfile in
                        session.updateProfile(updatedProfile)
                    }
                )
            }
        }
    }
}

private struct ProfileEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: StudentProfile
    let onSave: (StudentProfile) -> Void

    init(profile: StudentProfile, onSave: @escaping (StudentProfile) -> Void) {
        _draft = State(initialValue: profile)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Student") {
                    TextField("Full name", text: $draft.fullName)
                    TextField("Email", text: $draft.email)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.emailAddress)
                    TextField("School", text: $draft.school)
                    TextField("Academic standing", text: $draft.standing)
                }

                Section("Path") {
                    TextField("Current major", text: $draft.currentMajor)
                    TextField("Alternate major", text: $draft.alternateMajor)
                    TextField("Graduation year", text: $draft.graduationYear)
                        .keyboardType(.numberPad)
                    TextField("Career interests", text: $draft.careerInterests, axis: .vertical)
                        .lineLimit(3...6)
                }
            }
            .navigationTitle("Edit Profile")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(draft)
                        dismiss()
                    }
                }
            }
        }
    }
}
