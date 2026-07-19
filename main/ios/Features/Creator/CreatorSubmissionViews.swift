import SwiftUI

// Creator application + creator studio submission flows, extracted
// verbatim from Features/Profile/ProfileView.swift (2026-07-02 structure
// pass, blueprint §3.14) and restyled onto PDS (2026-07-03). Reached from
// the Settings hub. Validation, submission calls, and the source-link
// fields are behavior-identical; this file also hosts the PDS form helpers
// shared with CreatorRootView.swift.

extension CreatorApplicationStatus {
    /// PDSStatusBadge tone for each review state — approval is the only
    /// positive state; "Needs revision" warns; the rest stay neutral.
    var pdsBadgeTone: PDSStatusBadge.Tone {
        switch self {
        case .approved:
            return .positive
        case .rejected:
            return .warning
        case .submitted, .inReview, .withdrawn:
            return .neutral
        }
    }
}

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
                VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                    if let application = session.creatorApplication {
                        CreatorApplicationStatusBanner(application: application)
                    }

                    if let localMessage {
                        PDSInlineNote(text: localMessage, tone: .warning)
                    }

                    creatorFormSection(title: "Application", eyebrow: "Trusted voices") {
                        creatorFormField("Requested handle", text: $draft.requestedHandle, capitalization: .never, disableAutocorrection: true)
                        creatorFormField("Display name", text: $draft.displayName, capitalization: .words, disableAutocorrection: true)
                        creatorFormField("Role title", text: $draft.roleTitle, capitalization: .words, disableAutocorrection: true)
                        creatorFormField("Organization / publication", text: $draft.organization, capitalization: .words, disableAutocorrection: true)
                        creatorFormField("Website or profile link", text: $draft.websiteURL, capitalization: .never, keyboard: .URL, disableAutocorrection: true)
                    }

                    creatorFormSection(title: "Why users should trust you", eyebrow: "Credibility") {
                        creatorFormEditor(
                            "Application bio",
                            text: $draft.applicationBio,
                            prompt: "Explain what you cover, who you help, and why your voice belongs on Pathivon."
                        )
                        creatorFormEditor(
                            "Credential summary",
                            text: $draft.credentialSummary,
                            prompt: "List your relevant experience, role, credentials, or research background."
                        )
                        creatorFormEditor(
                            "Evidence links",
                            text: $draft.evidenceLinksText,
                            prompt: "One URL per line for a faculty page, LinkedIn, publications, portfolio, or other proof."
                        )
                    }

                    creatorFormSection(title: "Publishing acknowledgments", eyebrow: "Policies") {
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
                }
                .padding(.horizontal, PDS.Space.screenH)
                .padding(.top, PDS.Space.lg)
                .padding(.bottom, PDS.Space.xxxl + PDS.Space.xs)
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

/// Review-state banner for the creator application: quiet left rule, status
/// badge, and reviewer notes when present.
struct CreatorApplicationStatusBanner: View {
    let application: CreatorApplicationSummary

    private var isApprovedPublisher: Bool {
        application.isVerifiedCreator && application.canPublish
    }

    private var reviewerNotes: String {
        application.reviewerNotes.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text(isApprovedPublisher ? "Trusted voice approved" : "Application status")
                    .font(PDS.TypeScale.bodyStrong)
                    .foregroundStyle(AppPalette.ink)

                Spacer(minLength: PDS.Space.sm)

                PDSStatusBadge(label: application.status.title, tone: application.status.pdsBadgeTone)
            }

            if !reviewerNotes.isEmpty {
                Text(reviewerNotes)
                    .font(PDS.TypeScale.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if isApprovedPublisher {
                Text("Your account can publish verified posts into the Trusted voices feed.")
                    .font(PDS.TypeScale.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.leading, 14)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(isApprovedPublisher ? AppPalette.navy : PDS.Semantic.warning)
                .frame(width: 2)
        }
        .accessibilityElement(children: .combine)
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
                VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                    creatorFormSection(title: "Post details", eyebrow: "Trusted voices") {
                        creatorFormField("Title", text: $draft.title, capitalization: .words, disableAutocorrection: true)

                        creatorFormMenu("Format", currentValue: draft.contentFormat.title) {
                            ForEach(FeedContentFormat.allCases, id: \.self) { format in
                                Button(format.title) {
                                    draft.contentFormat = format
                                }
                            }
                        }

                        creatorFormMenu("Post type", currentValue: draft.postType.title) {
                            ForEach(CreatorPostType.allCases, id: \.self) { type in
                                Button(type.title) {
                                    draft.postType = type
                                }
                            }
                        }
                    }

                    creatorFormSection(title: "Sources", eyebrow: "Show your work") {
                        PDSInlineNote(
                            text: "Pathivon is trust-first: link the source behind any figure or claim so review and students can check it.",
                            tone: .info
                        )

                        creatorFormField("Source link (optional)", text: $draft.sourceURL, capitalization: .never, keyboard: .URL, disableAutocorrection: true)
                        creatorFormField("Linked study title (optional)", text: $draft.linkedStudyTitle, capitalization: .words, disableAutocorrection: true)
                        creatorFormField("Linked study URL (optional)", text: $draft.linkedStudyURL, capitalization: .never, keyboard: .URL, disableAutocorrection: true)
                    }

                    creatorFormSection(title: "What users will read", eyebrow: "Content") {
                        creatorFormEditor(
                            "Excerpt",
                            text: $draft.excerpt,
                            prompt: "Write the short summary that should appear in the Trusted voices feed."
                        )
                        creatorFormEditor(
                            "Body",
                            text: $draft.body,
                            prompt: "Write the full post body or structured insight you want Pathivon to review."
                        )
                        creatorFormEditor(
                            "Topic tags",
                            text: $draft.tagsText,
                            prompt: "Comma-separated tags such as planning, job-market, engineering, graduate-school."
                        )
                        creatorFormEditor(
                            "Media attachments",
                            text: $draft.mediaAttachmentsText,
                            prompt: "One per line: image|https://..., gif|https://..., or video|https://...|thumbnail-url"
                        )
                    }

                    if let localMessage {
                        PDSInlineNote(text: localMessage, tone: .warning)
                    }

                    if session.isPostingRestricted {
                        PDSInlineNote(
                            text: "This account cannot submit posts until the current restriction ends.",
                            tone: .warning
                        )
                    }

                    creatorFormSection(title: "Before you publish", eyebrow: "Policy reminder") {
                        Text("By submitting, you confirm this post follows Pathivon Creator Standards and Community Guidelines.")
                            .font(PDS.TypeScale.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)

                        PolicyInlineLinks(links: [
                            (.creatorStandards, { activePolicy = .creatorStandards }),
                            (.communityGuidelines, { activePolicy = .communityGuidelines })
                        ])
                    }
                }
                .padding(.horizontal, PDS.Space.screenH)
                .padding(.top, PDS.Space.lg)
                .padding(.bottom, PDS.Space.xxxl + PDS.Space.xs)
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
            !session.isPostingRestricted &&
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
}

// MARK: - Shared PDS form helpers (creator forms only)
//
// One field/editor/menu treatment for every creator form, built on the PDS
// input chrome so the creator surfaces stop carrying per-file variants.

@MainActor
@ViewBuilder
func creatorFormSection<Fields: View>(
    title: String,
    eyebrow: String? = nil,
    @ViewBuilder fields: () -> Fields
) -> some View {
    VStack(alignment: .leading, spacing: PDS.Space.lg) {
        PDSSectionHeader(title: title, eyebrow: eyebrow)

        VStack(alignment: .leading, spacing: PDS.Space.md) {
            fields()
        }
    }
}

@MainActor
@ViewBuilder
func creatorFormField(
    _ title: String,
    text: Binding<String>,
    capitalization: TextInputAutocapitalization = .sentences,
    keyboard: UIKeyboardType = .default,
    disableAutocorrection: Bool = false
) -> some View {
    VStack(alignment: .leading, spacing: PDS.Space.sm) {
        Text(title)
            .font(PDS.TypeScale.label)
            .foregroundStyle(.secondary)

        TextField(title, text: text)
            .textInputAutocapitalization(capitalization)
            .keyboardType(keyboard)
            .autocorrectionDisabled(disableAutocorrection)
            .foregroundStyle(AppPalette.ink)
            .pdsField()
    }
}

@MainActor
@ViewBuilder
func creatorFormMenu<MenuContent: View>(
    _ title: String,
    currentValue: String,
    @ViewBuilder content: () -> MenuContent
) -> some View {
    VStack(alignment: .leading, spacing: PDS.Space.sm) {
        Text(title)
            .font(PDS.TypeScale.label)
            .foregroundStyle(.secondary)

        Menu {
            content()
        } label: {
            HStack {
                Text(currentValue.isEmpty ? title : currentValue)
                    .foregroundStyle(currentValue.isEmpty ? Color.secondary : AppPalette.ink)
                Spacer()
                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
            .pdsField()
        }
    }
}

@MainActor
@ViewBuilder
func creatorFormEditor(
    _ title: String,
    text: Binding<String>,
    prompt: String
) -> some View {
    VStack(alignment: .leading, spacing: PDS.Space.sm) {
        Text(title)
            .font(PDS.TypeScale.label)
            .foregroundStyle(.secondary)

        ZStack(alignment: .topLeading) {
            if text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(prompt)
                    .font(PDS.TypeScale.callout)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, PDS.Space.lg + 2)
                    .padding(.vertical, PDS.Space.lg)
            }

            TextEditor(text: text)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 124)
                .padding(.horizontal, PDS.Space.md)
                .padding(.vertical, PDS.Space.sm + 2)
                .font(PDS.TypeScale.body)
                .foregroundStyle(AppPalette.ink)
                .background(Color.clear)
        }
        .background(AppPalette.surfaceRaised)
        .overlay(
            RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous)
                .stroke(AppPalette.line, lineWidth: PDS.Border.hairline)
        )
        .clipShape(RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous))
    }
}
