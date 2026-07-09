import PhotosUI
import SwiftUI

// Account setup — username, preferred name, avatar before entering the
// shell. Extracted from App/RootView.swift and restyled onto PDS
// (blueprint §3.4, 2026-07-05): adaptive canvas, pdsField chrome,
// PDSAvatar-sized photo picker, pdsButton primary action, PDSInlineNote
// for moderation/sync errors. Username normalization, the moderation
// gate, suggested-username generation, PhotosPicker data path, and
// completeAccountSetup are behavior-identical.

struct AccountSetupView: View {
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
    @State private var usernameWasAutoSuggested = false
    @State private var isSubmitting = false
    @State private var moderationMessage: String?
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
        let hasAvatarImage = avatarImageData != nil

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                PDSStageProgressRow(
                    stages: [
                        PDSStageChip(label: "Account", state: .done),
                        PDSStageChip(label: "Identity", state: .done),
                        PDSStageChip(label: "Academic", state: .done),
                        PDSStageChip(label: "Decision", state: .done),
                        PDSStageChip(label: "Profile", state: .current)
                    ],
                    compactPadding: true
                )

                VStack(alignment: .leading, spacing: PDS.Space.sm) {
                    Text("ACCOUNT")
                        .font(PDS.TypeScale.label)
                        .tracking(PDS.TypeScale.eyebrowTracking)
                        .foregroundStyle(.secondary)

                    Text("Create your account")
                        .font(PDS.TypeScale.screenTitle)
                        .foregroundStyle(AppPalette.ink)

                    Text("Set the basics other users and future recommendations will recognize.")
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack {
                    Spacer()
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        VStack(spacing: PDS.Space.sm + 2) {
                            PDSAvatar(
                                imageData: avatarImageData,
                                initials: PDSAvatar.initials(from: "\(session.profile.firstName) \(session.profile.lastName)"),
                                size: .huge,
                                showsBorder: true
                            )

                            Text(hasAvatarImage ? "Change profile photo" : "Add profile photo")
                                .font(PDS.TypeScale.label)
                                .foregroundStyle(AppPalette.navy)
                        }
                    }
                    Spacer()
                }

                VStack(alignment: .leading, spacing: PDS.Space.sm) {
                    Text("USERNAME")
                        .font(PDS.TypeScale.label)
                        .tracking(PDS.TypeScale.eyebrowTracking)
                        .foregroundStyle(.secondary)

                    TextField("Username", text: Binding(
                        get: { username },
                        set: { value in
                            username = AppSession.normalizedUsername(from: value)
                            usernameWasAutoSuggested = false
                        }
                    ))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .foregroundStyle(AppPalette.ink)
                    .pdsField(focus: $focusedField, equals: .username)

                    HStack {
                        Text("@\(usernamePreview)")
                            .font(PDS.TypeScale.label)
                            .foregroundStyle(.secondary)

                        Spacer()

                        if isGeneratingUsername {
                            ProgressView()
                                .scaleEffect(0.8)
                                .tint(AppPalette.navy)
                        }
                    }

                    if usernameWasAutoSuggested {
                        PDSInlineNote(text: "Suggested from your name — change it anytime.", tone: .info)
                    }
                }

                VStack(alignment: .leading, spacing: PDS.Space.sm) {
                    Text("PREFERRED NAME")
                        .font(PDS.TypeScale.label)
                        .tracking(PDS.TypeScale.eyebrowTracking)
                        .foregroundStyle(.secondary)

                    TextField("Preferred name", text: $preferredName)
                        .textInputAutocapitalization(.words)
                        .foregroundStyle(AppPalette.ink)
                        .pdsField(focus: $focusedField, equals: .preferredName)

                    Text("This is the name Pathivon will show across the app.")
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: PDS.Space.md) {
                    Button(isSubmitting ? "Saving..." : "Continue to dashboard") {
                        focusedField = nil
                        moderationMessage = nil
                        if let blockedField = AccountModeration.firstBlockedField(
                            username: username,
                            preferredName: preferredName,
                            firstName: session.profile.firstName,
                            lastName: session.profile.lastName,
                            middleInitial: session.profile.middleInitial
                        ) {
                            moderationMessage = "Remove inappropriate language from the \(blockedField) before continuing."
                            return
                        }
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
                    .pdsButton(.primary)
                    .disabled(!canContinue || isSubmitting || session.isPersistingProfile)

                    if let syncStatusMessage = session.syncStatusMessage,
                       syncStatusMessage.localizedCaseInsensitiveContains("failed") {
                        PDSInlineNote(text: syncStatusMessage, tone: .warning)
                    }

                    if let moderationMessage {
                        PDSInlineNote(text: moderationMessage, tone: .warning)
                    }
                }
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, PDS.Space.huge)
            .padding(.bottom, PDS.Space.xxxl)
        }
        .screenBackground()
        .scrollDismissesKeyboard(.interactively)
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
        usernameWasAutoSuggested = !username.isEmpty
    }
}
