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
                        Text(session.profile.displayName.isEmpty ? "Student profile" : session.profile.displayName)
                            .font(AppTypography.screenTitle)
                        Text(session.profile.school)
                        Text(session.profile.summaryLine)
                            .foregroundStyle(.secondary)
                        Text(session.profile.identityLine)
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
                        Text("Signed in as \(session.profile.schoolEmail.isEmpty ? "not set" : session.profile.schoolEmail)")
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
                        SectionEyebrow(text: "Decision context")
                        ForEach(session.profile.decisionSummary, id: \.self) { item in
                            Text(item)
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
                Section("Identity") {
                    TextField("First name", text: $draft.firstName)
                    TextField("Last name", text: $draft.lastName)
                    TextField("Middle initial", text: Binding(
                        get: { draft.middleInitial },
                        set: { draft.middleInitial = String($0.prefix(1)).uppercased() }
                    ))
                    TextField("School email", text: $draft.schoolEmail)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.emailAddress)
                    TextField("Home city", text: $draft.homeCity)
                    TextField("Home state", text: $draft.homeState)
                }

                Section("Academic") {
                    TextField("School", text: $draft.school)
                    TextField("Current year in school", text: $draft.standing)
                    TextField("Expected graduation year", text: $draft.graduationYear)
                        .keyboardType(.numberPad)
                    TextField("Current major", text: $draft.currentMajor)
                    TextField("Alternate path", text: $draft.alternateMajor)
                }

                Section("Decision") {
                    TextField("Primary goal", text: $draft.primaryGoal)
                    TextField("Preferred state", text: $draft.preferredLocationState)
                    TextField("Preferred city", text: $draft.preferredLocationCity)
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
