import SwiftUI

// Creator application + creator studio submission flows, extracted
// verbatim from Features/Profile/ProfileView.swift (2026-07-02 structure
// pass, blueprint §3.14). Reached from the Settings hub.

struct CreatorApplicationView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    @State private var draft: CreatorApplicationDraft
    @State private var localMessage: String?
    @State private var acceptedCreatorStandards = false
    @State private var acceptedTerms = false
    @State private var activePolicy: PolicyDocumentKind?

    init(session: AppSession) {
        self.session = session
        if let application = session.creatorApplication {
            _draft = State(initialValue: CreatorApplicationDraft(
                requestedHandle: application.requestedHandle,
                displayName: application.displayName,
                roleTitle: application.roleTitle,
                organization: application.organization,
                applicationBio: application.applicationBio,
                websiteURL: application.websiteURL,
                credentialSummary: application.credentialSummary,
                evidenceLinksText: application.evidenceLinks.joined(separator: "\n")
            ))
        } else {
            let defaultDisplayName = [session.profile.firstName, session.profile.lastName]
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")

            _draft = State(initialValue: CreatorApplicationDraft(
                requestedHandle: session.profile.username,
                displayName: defaultDisplayName,
                roleTitle: "",
                organization: "",
                applicationBio: "",
                websiteURL: "",
                credentialSummary: "",
                evidenceLinksText: ""
            ))
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    if let application = session.creatorApplication {
                        creatorStatusBanner(for: application)
                    }

                    if let localMessage {
                        Text(localMessage)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }

                    creatorSection(
                        eyebrow: "Trusted voices",
                        title: "Application",
                        fields: {
                            creatorField("Requested handle", text: $draft.requestedHandle, capitalization: .never)
                            creatorField("Display name", text: $draft.displayName)
                            creatorField("Role title", text: $draft.roleTitle)
                            creatorField("Organization / publication", text: $draft.organization)
                            creatorField("Website or profile link", text: $draft.websiteURL, capitalization: .never, keyboard: .URL)
                        }
                    )

                    creatorSection(
                        eyebrow: "Credibility",
                        title: "Why users should trust you",
                        fields: {
                            creatorTextEditor(
                                "Application bio",
                                text: $draft.applicationBio,
                                prompt: "Explain what you cover, who you help, and why your voice belongs on Pathivon."
                            )
                            creatorTextEditor(
                                "Credential summary",
                                text: $draft.credentialSummary,
                                prompt: "List your relevant experience, role, credentials, or research background."
                            )
                            creatorTextEditor(
                                "Evidence links",
                                text: $draft.evidenceLinksText,
                                prompt: "One URL per line for a faculty page, LinkedIn, publications, portfolio, or other proof."
                            )
                        }
                    )

                    creatorSection(
                        eyebrow: "Policies",
                        title: "Publishing acknowledgments",
                        fields: {
                            PolicyAcknowledgmentToggle(
                                isOn: $acceptedCreatorStandards,
                                text: "I have read the Creator Standards and understand that verified creators are held to stricter publishing and disclosure expectations."
                            )

                            PolicyAcknowledgmentToggle(
                                isOn: $acceptedTerms,
                                text: "I agree to the Terms of Service and understand that creator access and verification can be restricted or revoked."
                            )

                            PolicyInlineLinks(links: [
                                (.creatorStandards, { activePolicy = .creatorStandards }),
                                (.communityGuidelines, { activePolicy = .communityGuidelines }),
                                (.termsOfService, { activePolicy = .termsOfService })
                            ])
                        }
                    )
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 36)
            }
            .navigationBarBackButtonHidden()
            .enablesInteractivePopGesture()
            .directoryBackButton(color: AppPalette.ink) { dismiss() }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(submitButtonTitle) {
                        submit()
                    }
                    .disabled(!canSubmit)
                    .foregroundStyle(AppPalette.navy)
                }
            }
            .screenBackground()
        }
        .navigationDestination(item: $activePolicy) { policy in
            PolicyDocumentView(document: policy)
        }
    }

    private var canSubmit: Bool {
        !session.isSubmittingCreatorApplication &&
            !normalizedHandle.isEmpty &&
            !draft.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.roleTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.organization.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.applicationBio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.credentialSummary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            acceptedCreatorStandards &&
            acceptedTerms
    }

    private var normalizedHandle: String {
        AppSession.normalizedUsername(from: draft.requestedHandle.replacingOccurrences(of: "@", with: ""))
    }

    private var submitButtonTitle: String {
        session.isSubmittingCreatorApplication ? "Submitting..." : "Submit"
    }

    @ViewBuilder
    private func creatorStatusBanner(for application: CreatorApplicationSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(application.isVerifiedCreator && application.canPublish ? "Trusted voice approved" : "Application status: \(application.status.title)")
                .font(AppTypography.bodyStrong)
                .foregroundStyle(AppPalette.ink)

            if !application.reviewerNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(application.reviewerNotes)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if application.isVerifiedCreator && application.canPublish {
                Text("Your account can publish verified posts into the Trusted voices feed.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 14)
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(application.isVerifiedCreator && application.canPublish ? AppPalette.navy : Color.orange)
                .frame(width: 3)
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(AppPalette.line)
                .frame(height: 1)
        }
    }

    @ViewBuilder
    private func creatorSection<Fields: View>(
        eyebrow: String,
        title: String,
        @ViewBuilder fields: () -> Fields
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionEyebrow(text: eyebrow)
            Text(title)
                .font(AppTypography.sectionTitle)
                .foregroundStyle(AppPalette.ink)
            VStack(spacing: 12) {
                fields()
            }
        }
        .padding(16)
        .background(AppPalette.surfaceRaised)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    @ViewBuilder
    private func creatorField(
        _ title: String,
        text: Binding<String>,
        capitalization: TextInputAutocapitalization = .words,
        keyboard: UIKeyboardType = .default
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(AppTypography.label)
                .foregroundStyle(.secondary)

            TextField(title, text: text)
                .textInputAutocapitalization(capitalization)
                .keyboardType(keyboard)
                .autocorrectionDisabled()
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(AppPalette.surfaceRaised)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(AppPalette.line, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .foregroundStyle(AppPalette.ink)
        }
    }

    @ViewBuilder
    private func creatorTextEditor(
        _ title: String,
        text: Binding<String>,
        prompt: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(AppTypography.label)
                .foregroundStyle(.secondary)

            ZStack(alignment: .topLeading) {
                if text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(prompt)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 16)
                }

                TextEditor(text: text)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 128)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .foregroundStyle(AppPalette.ink)
                    .background(Color.clear)
            }
            .background(AppPalette.surfaceRaised)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(AppPalette.line, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private func submit() {
        localMessage = nil
        guard canSubmit else {
            localMessage = "Complete every required field and accept the creator standards and terms before submitting."
            return
        }

        draft.requestedHandle = normalizedHandle

        Task {
            await session.submitCreatorApplication(draft)
            dismiss()
        }
    }
}

struct CreatorStudioView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    @State private var draft = CreatorPostDraft()
    @State private var localMessage: String?
    @State private var activePolicy: PolicyDocumentKind?

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    creatorSection(
                        eyebrow: "Trusted voices",
                        title: "Post details",
                        fields: {
                            creatorField("Title", text: $draft.title)
                            creatorMenuField("Format", currentValue: draft.contentFormat.title) {
                                ForEach(FeedContentFormat.allCases, id: \.self) { format in
                                    Button(format.title) {
                                        draft.contentFormat = format
                                    }
                                }
                            }
                            creatorMenuField("Post type", currentValue: draft.postType.title) {
                                ForEach(CreatorPostType.allCases, id: \.self) { type in
                                    Button(type.title) {
                                        draft.postType = type
                                    }
                                }
                            }
                            creatorField("Source link (optional)", text: $draft.sourceURL, capitalization: .never, keyboard: .URL)
                            creatorField("Linked study title (optional)", text: $draft.linkedStudyTitle)
                            creatorField("Linked study URL (optional)", text: $draft.linkedStudyURL, capitalization: .never, keyboard: .URL)
                        }
                    )

                    creatorSection(
                        eyebrow: "Content",
                        title: "What users will read",
                        fields: {
                            creatorTextEditor(
                                "Excerpt",
                                text: $draft.excerpt,
                                prompt: "Write the short summary that should appear in the Trusted voices feed."
                            )
                            creatorTextEditor(
                                "Body",
                                text: $draft.body,
                                prompt: "Write the full post body or structured insight you want Pathivon to review."
                            )
                            creatorTextEditor(
                                "Topic tags",
                                text: $draft.tagsText,
                                prompt: "Comma-separated tags such as planning, job-market, engineering, graduate-school."
                            )
                            creatorTextEditor(
                                "Media attachments",
                                text: $draft.mediaAttachmentsText,
                                prompt: "One per line: image|https://..., gif|https://..., or video|https://...|thumbnail-url"
                            )
                        }
                    )

                    if let localMessage {
                        Text(localMessage)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }

                    creatorSection(
                        eyebrow: "Policy reminder",
                        title: "Before you publish",
                        fields: {
                            Text("By submitting, you confirm this post follows Pathivon Creator Standards and Community Guidelines.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)

                            PolicyInlineLinks(links: [
                                (.creatorStandards, { activePolicy = .creatorStandards }),
                                (.communityGuidelines, { activePolicy = .communityGuidelines })
                            ])
                        }
                    )
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 36)
            }
            .navigationBarBackButtonHidden()
            .enablesInteractivePopGesture()
            .directoryBackButton(color: AppPalette.ink) { dismiss() }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(session.isSubmittingCreatorPost ? "Submitting..." : "Submit") {
                        submit()
                    }
                    .disabled(!canSubmit)
                    .foregroundStyle(AppPalette.navy)
                }
            }
            .screenBackground()
        }
        .navigationDestination(item: $activePolicy) { policy in
            PolicyDocumentView(document: policy)
        }
    }

    private var canSubmit: Bool {
        !session.isSubmittingCreatorPost &&
            !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.excerpt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.tags.isEmpty
    }

    private func submit() {
        localMessage = nil
        guard canSubmit else {
            localMessage = "Complete title, excerpt, body, and at least one tag before submitting."
            return
        }

        Task {
            await session.submitCreatorPost(draft)
            dismiss()
        }
    }

    @ViewBuilder
    private func creatorSection<Fields: View>(
        eyebrow: String,
        title: String,
        @ViewBuilder fields: () -> Fields
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionEyebrow(text: eyebrow)
            Text(title)
                .font(AppTypography.sectionTitle)
                .foregroundStyle(AppPalette.ink)
            VStack(spacing: 12) {
                fields()
            }
        }
        .padding(16)
        .background(AppPalette.surfaceRaised)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    @ViewBuilder
    private func creatorField(
        _ title: String,
        text: Binding<String>,
        capitalization: TextInputAutocapitalization = .words,
        keyboard: UIKeyboardType = .default
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(AppTypography.label)
                .foregroundStyle(.secondary)

            TextField(title, text: text)
                .textInputAutocapitalization(capitalization)
                .keyboardType(keyboard)
                .autocorrectionDisabled()
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(AppPalette.surfaceRaised)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(AppPalette.line, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .foregroundStyle(AppPalette.ink)
        }
    }

    @ViewBuilder
    private func creatorMenuField<MenuContent: View>(
        _ title: String,
        currentValue: String,
        @ViewBuilder content: () -> MenuContent
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(AppTypography.label)
                .foregroundStyle(.secondary)

            Menu {
                content()
            } label: {
                HStack {
                    Text(currentValue.isEmpty ? title : currentValue)
                        .foregroundStyle(currentValue.isEmpty ? .secondary : AppPalette.ink)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(AppPalette.surfaceRaised)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(AppPalette.line, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .contentShape(Rectangle())
            }
        }
    }

    @ViewBuilder
    private func creatorTextEditor(
        _ title: String,
        text: Binding<String>,
        prompt: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(AppTypography.label)
                .foregroundStyle(.secondary)

            ZStack(alignment: .topLeading) {
                if text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(prompt)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 16)
                }

                TextEditor(text: text)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 128)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .foregroundStyle(AppPalette.ink)
                    .background(Color.clear)
            }
            .background(AppPalette.surfaceRaised)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(AppPalette.line, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}
