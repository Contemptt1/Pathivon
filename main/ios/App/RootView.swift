import PhotosUI
import SwiftUI

struct RootView: View {
    @ObservedObject var session: AppSession

    var body: some View {
        if !session.isAuthenticated {
            LoginView(session: session)
        } else if session.isResolvingRoute {
            RouteLoadingView()
        } else {
            ZStack {
                AppBackdrop()

                if !session.isOnboarded {
                    OnboardingView(session: session)
                } else if !session.profile.hasCompletedAccountSetup {
                    AccountSetupView(session: session)
                } else {
                    MainTabView(session: session)
                }
            }
        }
    }
}

private struct RouteLoadingView: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            (colorScheme == .dark ? AppPalette.navy : Color.white)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()
                    .frame(height: 72)

                AppLogoMark()
                    .frame(width: 120, height: 120)
                    .frame(maxWidth: .infinity, alignment: .center)

                Spacer()

                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(colorScheme == .dark ? .white : AppPalette.navy)
                    .scaleEffect(1.2)
                    .padding(.bottom, 72)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct RootView_Previews: PreviewProvider {
    static var previews: some View {
        RootView(session: AppSession())
    }
}

private struct AccountSetupView: View {
    private enum Field: Hashable {
        case username
        case preferredName
    }

    @ObservedObject var session: AppSession
    @State private var username: String
    @State private var preferredName: String
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var avatarImageData: Data?
    @State private var isGeneratingUsername = false
    @State private var isSubmitting = false
    @FocusState private var focusedField: Field?

    init(session: AppSession) {
        self.session = session
        _username = State(initialValue: session.profile.username)
        _preferredName = State(
            initialValue: session.profile.preferredName.isEmpty ? session.profile.firstName : session.profile.preferredName
        )
        _avatarImageData = State(initialValue: session.profile.avatarImageData)
    }

    private var canContinue: Bool {
        !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !preferredName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var usernamePreview: String {
        let trimmed = username.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "yourname" : trimmed
    }

    var body: some View {
        let avatarUIImage = avatarImageData.flatMap(UIImage.init(data:))
        let hasAvatarImage = avatarImageData != nil

        ScrollView {
            VStack(spacing: 18) {
                Spacer(minLength: 24)

                AppSurface {
                    VStack(alignment: .leading, spacing: 18) {
                        SectionEyebrow(text: "Account")
                        Text("Create your account")
                            .font(AppTypography.screenTitle)
                        Text("Set the basics other users and future recommendations will recognize.")
                            .foregroundStyle(.secondary)

                        HStack {
                            Spacer()
                            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                VStack(spacing: 10) {
                                    ZStack {
                                        if let avatarUIImage {
                                            Image(uiImage: avatarUIImage)
                                                .resizable()
                                                .scaledToFill()
                                        } else {
                                            Circle()
                                                .fill(AppPalette.surfaceRaised)
                                                .overlay(
                                                    Image(systemName: "camera.fill")
                                                        .font(.system(size: 22, weight: .medium))
                                                        .foregroundStyle(.secondary)
                                                )
                                        }
                                    }
                                    .frame(width: 108, height: 108)
                                    .clipShape(Circle())
                                    .overlay(
                                        Circle()
                                            .stroke(AppPalette.line, lineWidth: 1)
                                    )

                                    Text(hasAvatarImage ? "Change profile photo" : "Add profile photo")
                                        .font(AppTypography.label)
                                        .foregroundStyle(AppPalette.navy)
                                }
                            }
                            Spacer()
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            SectionEyebrow(text: "Username")
                            TextField("Username", text: Binding(
                                get: { username },
                                set: { username = AppSession.normalizedUsername(from: $0) }
                            ))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .appFieldStyle()
                            .focused($focusedField, equals: .username)

                            HStack {
                                Text("@\(usernamePreview)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)

                                Spacer()

                                if isGeneratingUsername {
                                    ProgressView()
                                        .scaleEffect(0.8)
                                        .tint(AppPalette.navy)
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            SectionEyebrow(text: "Preferred Name")
                            TextField("Preferred name", text: $preferredName)
                                .textInputAutocapitalization(.words)
                                .appFieldStyle()
                                .focused($focusedField, equals: .preferredName)

                            Text("This is the name Pathivon will show across the app.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Button(isSubmitting ? "Saving..." : "Continue to dashboard") {
                            focusedField = nil
                            isSubmitting = true
                            Task {
                                await session.completeAccountSetup(
                                    username: username,
                                    preferredName: preferredName,
                                    avatarImageData: avatarImageData
                                )
                                isSubmitting = false
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(AppPalette.navy)
                        .disabled(!canContinue || isSubmitting || session.isPersistingProfile)

                        if let syncStatusMessage = session.syncStatusMessage,
                           syncStatusMessage.localizedCaseInsensitiveContains("failed") {
                            Text(syncStatusMessage)
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                }

                Spacer(minLength: 20)
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .contentShape(Rectangle())
        .onTapGesture {
            focusedField = nil
        }
        .task(id: selectedPhotoItem) {
            guard let selectedPhotoItem else {
                return
            }

            if let data = try? await selectedPhotoItem.loadTransferable(type: Data.self) {
                avatarImageData = data
            }
        }
        .task {
            if preferredName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                preferredName = session.profile.firstName
            }

            if username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                await populateSuggestedUsername()
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    focusedField = nil
                }
            }
        }
    }

    private func populateSuggestedUsername() async {
        isGeneratingUsername = true
        defer { isGeneratingUsername = false }
        username = await session.suggestedUsernameForCurrentProfile()
    }
}
