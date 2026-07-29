import SwiftUI

// MARK: - Base account completion (onboarding remodel P1)
//
// Safety-net surface for an authenticated session whose base account is
// incomplete (username + birthday). The primary collection happens on the
// signup form (LoginView); this view exists so RootView never dead-ends and
// never falls back into the retired OnboardingView/AccountSetupView funnel.
// Birthday is compliance-only (age gate 13+, founder decision D1); under-13
// gets a neutral, non-shaming ineligibility screen.
//
// Simulator remodel (S2): extracted verbatim out of the now-archived
// `OnboardingView.swift` — this view stays live (RootView depends on it) while
// the run-based onboarding funnel it shipped alongside was archived.
struct BaseAccountCompletionView: View {
    private enum Field: Hashable {
        case username
    }

    @ObservedObject var session: AppSession
    @State private var username: String
    @State private var dateOfBirth: Date
    @State private var hasChosenBirthday: Bool
    @State private var isSubmitting = false
    @State private var moderationMessage: String?
    @FocusState private var focusedField: Field?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(session: AppSession) {
        self.session = session
        _username = State(initialValue: session.profile.username)
        _dateOfBirth = State(initialValue: session.profile.dateOfBirth ?? Self.defaultBirthDate)
        _hasChosenBirthday = State(initialValue: session.profile.dateOfBirth != nil)
    }

    private var birthdayPicker: some View {
        DatePicker(
            "Date of birth",
            selection: Binding(
                get: { dateOfBirth },
                set: { dateOfBirth = $0; hasChosenBirthday = true }
            ),
            in: ...Date.now,
            displayedComponents: .date
        )
        .datePickerStyle(.compact)
    }

    private static let defaultBirthDate: Date = {
        Calendar.current.date(byAdding: .year, value: -18, to: .now) ?? .now
    }()

    private var meetsAgeMinimum: Bool {
        AgeGate.meetsMinimum(birthDate: dateOfBirth)
    }

    private var isUnderMinimum: Bool {
        hasChosenBirthday && !meetsAgeMinimum
    }

    private var canContinue: Bool {
        !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        hasChosenBirthday &&
        meetsAgeMinimum &&
        !isSubmitting
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                VStack(alignment: .leading, spacing: PDS.Space.sm) {
                    Text("ONE MORE STEP")
                        .font(PDS.TypeScale.label)
                        .tracking(PDS.TypeScale.eyebrowTracking)
                        .foregroundStyle(.secondary)

                    Text("Finish your account")
                        .font(PDS.TypeScale.screenTitle)
                        .foregroundStyle(AppPalette.ink)

                    Text("Pick a username and add your birthday. That's all Pathivon needs to get you into the feed.")
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if isUnderMinimum {
                    ineligibilityCard
                } else {
                    formCard
                }
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, PDS.Space.huge)
            .padding(.bottom, PDS.Space.xxxl)
        }
        .screenBackground()
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focusedField = nil }
            }
        }
    }

    private var formCard: some View {
        VStack(alignment: .leading, spacing: PDS.Space.xxl) {
            VStack(alignment: .leading, spacing: PDS.Space.sm) {
                Text("USERNAME")
                    .font(PDS.TypeScale.label)
                    .tracking(PDS.TypeScale.eyebrowTracking)
                    .foregroundStyle(.secondary)

                TextField("Username", text: Binding(
                    get: { username },
                    set: { username = AppSession.normalizedUsername(from: $0) }
                ))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .foregroundStyle(AppPalette.ink)
                .pdsField(focus: $focusedField, equals: .username)

                Text("@\(username.isEmpty ? "yourname" : username)")
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: PDS.Space.sm) {
                Text("BIRTHDAY")
                    .font(PDS.TypeScale.label)
                    .tracking(PDS.TypeScale.eyebrowTracking)
                    .foregroundStyle(.secondary)

                // Dynamic Type: a `.compact` DatePicker keeps its wheel control
                // at a fixed width, so at accessibility sizes the inline label
                // is crushed into a one-word-per-line column. There the label
                // moves above the control. Below accessibility sizes the inline
                // label is kept and the field is unchanged.
                if dynamicTypeSize.isAccessibilitySize {
                    Text("Date of birth")
                        .font(PDS.TypeScale.body)
                        .foregroundStyle(AppPalette.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    birthdayPicker
                        .labelsHidden()
                        .pdsField()
                        .accessibilityLabel("Date of birth")
                } else {
                    birthdayPicker
                        .pdsField()
                }

                Text("Used only to confirm you're old enough to use Pathivon.")
                    .font(PDS.TypeScale.callout)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: PDS.Space.md) {
                Button(isSubmitting ? "Saving…" : "Enter Pathivon") {
                    focusedField = nil
                    moderationMessage = nil
                    if AccountModeration.containsBlockedLanguage(username) {
                        moderationMessage = "Choose a username without inappropriate language."
                        return
                    }
                    isSubmitting = true
                    Task {
                        await session.completeBaseAccount(username: username, dateOfBirth: dateOfBirth)
                        isSubmitting = false
                    }
                }
                .pdsButton(.primary)
                .disabled(!canContinue || session.isPersistingProfile)

                if let moderationMessage {
                    PDSInlineNote(text: moderationMessage, tone: .warning)
                }
            }
        }
    }

    private var ineligibilityCard: some View {
        VStack(alignment: .leading, spacing: PDS.Space.lg) {
            PDSInlineNote(
                text: "Thanks for your interest in Pathivon. You need to be at least \(AgeGate.minimumAge) to create an account. You're welcome back when you're old enough.",
                tone: .info
            )

            Button("Change birthday") {
                hasChosenBirthday = false
                dateOfBirth = Self.defaultBirthDate
            }
            .pdsButton(.ghost, fullWidth: false)
        }
    }
}

struct BaseAccountCompletionView_Previews: PreviewProvider {
    static var previews: some View {
        BaseAccountCompletionView(session: AppSession())
    }
}
