import SwiftUI

// Policy documents, acknowledgment toggle, and inline links, extracted
// verbatim from ProfileView.swift (2026-07-02 structure pass). Shared by
// Login, the sidebar drawer, and the creator flows.

enum PolicyDocumentKind: String, Identifiable, Hashable {
    case communityGuidelines
    case creatorStandards
    case termsOfService
    case privacyOverview
    case moderationPolicy

    var id: String { rawValue }

    var title: String {
        switch self {
        case .communityGuidelines: return "Community Guidelines"
        case .creatorStandards: return "Creator Standards"
        case .termsOfService: return "Terms of Service"
        case .privacyOverview: return "Privacy Overview"
        case .moderationPolicy: return "Moderation and Enforcement"
        }
    }

    var eyebrow: String {
        switch self {
        case .communityGuidelines: return "SAFETY"
        case .creatorStandards: return "PUBLISHING"
        case .termsOfService: return "TERMS"
        case .privacyOverview: return "PRIVACY"
        case .moderationPolicy: return "ENFORCEMENT"
        }
    }

    var summary: String {
        switch self {
        case .communityGuidelines:
            return "These rules define acceptable behavior for comments, creator posts, reposts, profile content, and reports across Pathivon."
        case .creatorStandards:
            return "Verified creators are held to stronger standards around identity, sourcing, disclosure, and student trust."
        case .termsOfService:
            return "These terms govern account eligibility, platform use, moderation rights, and creator access conditions."
        case .privacyOverview:
            return "This overview explains the kinds of account, participation, and moderation data Pathivon handles."
        case .moderationPolicy:
            return "This policy explains how reports, automated signals, human review, enforcement levels, and appeals are expected to work."
        }
    }

    var sections: [(String, [String])] {
        switch self {
        case .communityGuidelines:
            return [
                ("Core expectations", [
                    "Communicate honestly and respectfully.",
                    "Keep content relevant to education, careers, and student decision-making.",
                    "Respect privacy, consent, and intellectual property."
                ]),
                ("Not allowed", [
                    "Harassment, hate, threats, or targeted abuse.",
                    "Impersonation, fake credentials, fabricated evidence, or deceptive claims.",
                    "Spam, manipulation, and harmful misinformation."
                ]),
                ("How it affects the app", [
                    "Comment moderation and report reasons map directly to these categories.",
                    "Violations can lead to warnings, removals, restrictions, or bans."
                ])
            ]
        case .creatorStandards:
            return [
                ("Creator obligations", [
                    "Represent identity, role, and organization accurately.",
                    "Disclose material conflicts of interest when relevant.",
                    "Avoid overstating certainty or guarantees to students."
                ]),
                ("Evidence and sourcing", [
                    "Use source-backed claims for admissions, earnings, labor-market, licensure, and policy statements.",
                    "Do not fabricate studies or distort evidence."
                ]),
                ("How it affects the app", [
                    "Creator applications, verification, publishing review, and trust decisions use these standards.",
                    "Violations can remove publishing rights or verification."
                ])
            ]
        case .termsOfService:
            return [
                ("Account and eligibility", [
                    "Users must provide accurate account information.",
                    "Pathivon may set minimum age and access eligibility rules."
                ]),
                ("Platform rights", [
                    "Pathivon may moderate, remove, restrict, suspend, or terminate accounts and content.",
                    "Creator access is conditional and can be revoked."
                ]),
                ("How it affects the app", [
                    "Signup, creator application, and admin enforcement all rely on these terms."
                ])
            ]
        case .privacyOverview:
            return [
                ("What Pathivon may handle", [
                    "Account data such as email, profile details, and school information.",
                    "Participation data such as follows, saves, comments, reports, and creator submissions.",
                    "Moderation and review data related to safety and enforcement."
                ]),
                ("How it affects the app", [
                    "This informs signup disclosures, moderation records, and creator verification handling."
                ])
            ]
        case .moderationPolicy:
            return [
                ("Moderation inputs", [
                    "User reports, automated detection, human review, and proactive trust review may all contribute."
                ]),
                ("Enforcement ladder", [
                    "No action, warning, content restriction, feature restriction, suspension, and permanent removal.",
                    "Creator penalties can also include verification removal or publishing lock."
                ]),
                ("How it affects the app", [
                    "Admin actions, report queues, and future appeals should map to these enforcement levels."
                ])
            ]
        }
    }
}

struct PolicyDocumentView: View {
    let document: PolicyDocumentKind
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    SectionEyebrow(text: document.eyebrow)
                    Text(document.title)
                        .font(AppTypography.screenTitle)
                        .foregroundStyle(AppPalette.ink)
                    Text(document.summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                ForEach(Array(document.sections.enumerated()), id: \.offset) { _, section in
                    VStack(alignment: .leading, spacing: 12) {
                        Text(section.0)
                            .font(AppTypography.sectionTitle)
                            .foregroundStyle(AppPalette.ink)

                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(section.1, id: \.self) { line in
                                HStack(alignment: .top, spacing: 10) {
                                    Circle()
                                        .fill(AppPalette.navy)
                                        .frame(width: 6, height: 6)
                                        .padding(.top, 7)
                                    Text(line)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                    .padding(16)
                    .background(AppPalette.surfaceRaised)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 36)
        }
        .navigationBarBackButtonHidden()
        .enablesInteractivePopGesture()
        .directoryBackButton(color: AppPalette.ink) { dismiss() }
        .screenBackground()
    }
}

struct PolicyAcknowledgmentToggle: View {
    @Binding var isOn: Bool
    let text: String
    var markdownText: String? = nil
    var links: [(String, () -> Void)] = []
    var onOpenLink: ((URL) -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button {
                isOn.toggle()
            } label: {
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(isOn ? AppPalette.navy : .secondary)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: links.isEmpty ? 0 : 6) {
                if let markdownText {
                    Text(.init(markdownText))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .tint(AppPalette.navy)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .environment(\.openURL, OpenURLAction { url in
                            onOpenLink?(url)
                            return .handled
                        })
                        .onTapGesture {
                            isOn.toggle()
                        }
                } else {
                    Text(text)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .onTapGesture {
                            isOn.toggle()
                        }
                }

                if !links.isEmpty {
                    HStack(spacing: 10) {
                        ForEach(Array(links.enumerated()), id: \.offset) { _, link in
                            Button(link.0) {
                                link.1()
                            }
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppPalette.navy)
                        }
                    }
                }
            }

            Spacer(minLength: 0)
        }
    }
}

struct PolicyInlineLinks: View {
    let links: [(PolicyDocumentKind, () -> Void)]

    var body: some View {
        HStack(spacing: 10) {
            ForEach(Array(links.enumerated()), id: \.offset) { _, link in
                Button(link.0.title) {
                    link.1()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppPalette.navy)
            }
        }
    }
}
