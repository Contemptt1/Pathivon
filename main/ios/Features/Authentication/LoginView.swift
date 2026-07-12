import SwiftUI
import OSLog

private let authUILogger = Logger(subsystem: "com.projectgrad.pathivon", category: "AuthUI")

private enum AuthMode: String, CaseIterable {
    case signUp = "Sign up"
    case logIn = "Log in"
}

/// Sign-up role choice. Client-side routing only — there is no persisted role
/// column on the profile. `.student` is the app's baseline account (school
/// verification → student onboarding). `.trustedVoice` routes to the existing
/// trusted-voice entry (sign in / apply for access), which is the genuine,
/// server-backed creator path (admin-approved `creator_access` records). See
/// the role-foundation decision memo for what a persisted role field would
/// require.
private enum AuthRole: String, CaseIterable {
    case student
    case trustedVoice

    var title: String {
        switch self {
        case .student: return "Student"
        case .trustedVoice: return "Trusted Voice / Creator"
        }
    }

    var summary: String {
        switch self {
        case .student:
            return "Get a data-grounded read on whether to stay, switch, or add a path."
        case .trustedVoice:
            return "Publish sourced insights as an approved voice or creator."
        }
    }

    var systemImage: String {
        switch self {
        case .student: return "graduationcap"
        case .trustedVoice: return "checkmark.seal"
        }
    }
}

// The auth flow is a deliberate dark-navy entry surface in both system
// schemes (PDS direction: near-black / deep-navy canvases). Pinning the
// scheme makes every adaptive token resolve to its dark variant, which is
// the only combination with correct contrast on the navy canvas.
private let authCanvasScheme: ColorScheme = .dark

struct LoginView: View {
    private enum Field: Hashable {
        case email
        case username
        case school
        case password
    }

    /// Onboarding remodel (P1) — inline username availability state for signup.
    private enum UsernameAvailability: Equatable {
        case idle
        case checking
        case available
        case taken
    }

    @ObservedObject var session: AppSession
    @State private var mode: AuthMode = .logIn
    @State private var role: AuthRole = .student
    @State private var showingNonStudentAuth = false
    @State private var email: String
    @State private var dateOfBirth: Date
    @State private var hasChosenBirthday = false
    @State private var username = ""
    @State private var usernameAvailability: UsernameAvailability = .idle
    @State private var usernameCheckTask: Task<Void, Never>?
    @State private var schoolQuery: String
    @State private var password = ""
    @State private var isSubmitting = false
    @State private var activeSubmissionID: UUID?
    @State private var hasLeftEmailField = false
    @State private var acceptedPolicies = false
    @State private var activePolicy: PolicyDocumentKind?
    @FocusState private var focusedField: Field?

    init(session: AppSession) {
        self.session = session
        _email = State(initialValue: session.profile.schoolEmail)
        _dateOfBirth = State(initialValue: session.profile.dateOfBirth ?? Self.defaultBirthDate)
        _schoolQuery = State(initialValue: session.profile.school)
        #if DEBUG
        // Screenshot/verification hook, same convention as -PathivonDebugInitialTab.
        // Never ships: DEBUG-only.
        if ProcessInfo.processInfo.arguments.contains("-PathivonDebugAuthSignUp") {
            _mode = State(initialValue: .signUp)
        }
        // Preselects the Trusted Voice / Creator sign-up role for headless
        // verification of the role-routing panel. Never ships: DEBUG-only.
        if ProcessInfo.processInfo.arguments.contains("-PathivonDebugAuthTrustedVoice") {
            _mode = State(initialValue: .signUp)
            _role = State(initialValue: .trustedVoice)
        }
        #endif
    }

    private static let defaultBirthDate: Date = {
        Calendar.current.date(byAdding: .year, value: -18, to: .now) ?? .now
    }()

    private var isSchoolVerified: Bool {
        !SchoolDirectory.normalizedSchoolName(schoolQuery).isEmpty &&
            SchoolDirectory.isVerifiedSchoolEmail(
                email: email,
                schoolName: schoolQuery
            )
    }

    /// Onboarding remodel (P1) — the birthday age gate. 13+ (founder D1).
    private var meetsAgeMinimum: Bool {
        AgeGate.meetsMinimum(birthDate: dateOfBirth)
    }

    private var isUnderMinimum: Bool {
        hasChosenBirthday && !meetsAgeMinimum
    }

    private var normalizedUsername: String {
        username.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canContinue: Bool {
        let normalizedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedPassword = password.trimmingCharacters(in: .whitespacesAndNewlines)

        switch mode {
        case .signUp:
            return !normalizedEmail.isEmpty &&
                !normalizedPassword.isEmpty &&
                !normalizedUsername.isEmpty &&
                usernameAvailability != .taken &&
                hasChosenBirthday &&
                meetsAgeMinimum &&
                acceptedPolicies
        case .logIn:
            return !normalizedEmail.isEmpty && !normalizedPassword.isEmpty
        }
    }

    private var isEditingForm: Bool {
        focusedField != nil
    }

    /// The student sign-up/log-in form shows for every log-in and for the
    /// Student sign-up role. The Trusted Voice / Creator role swaps in its own
    /// routing panel instead of the school-email form.
    private var showsStudentForm: Bool {
        mode == .logIn || role == .student
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: PDS.Space.xxl) {
                brandHeader

                HStack {
                    Spacer(minLength: 0)
                    PDSSegmentedControl(
                        options: AuthMode.allCases,
                        selection: $mode,
                        title: { $0.rawValue }
                    )
                    Spacer(minLength: 0)
                }

                if mode == .signUp {
                    roleChooser
                }

                if showsStudentForm {
                    formSection

                    actionSection
                } else {
                    trustedVoicePanel
                }
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, PDS.Space.xl)
            .padding(.bottom, PDS.Space.huge)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: focusedField) { _, newValue in
            if newValue != .email, !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                hasLeftEmailField = true
            }
        }
        .background(AppPalette.authHeroNavy.ignoresSafeArea())
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    focusedField = nil
                }
            }
        }
        .environment(\.colorScheme, authCanvasScheme)
        .animation(PDS.Motion.expand, value: mode)
        .animation(PDS.Motion.expand, value: role)
        .animation(PDS.Motion.expand, value: isEditingForm)
        .fullScreenCover(isPresented: $showingNonStudentAuth) {
            NonStudentLoginView(session: session)
        }
        .fullScreenCover(item: $activePolicy) { policy in
            NavigationStack {
                PolicyDocumentView(document: policy)
            }
        }
    }

    // MARK: Header — compact brand block, not a marketing hero

    private var brandHeader: some View {
        VStack(spacing: PDS.Space.md) {
            AppLogoMark(style: .authHero)
                .frame(width: isEditingForm ? 48 : 84, height: isEditingForm ? 48 : 84)

            if !isEditingForm {
                VStack(spacing: PDS.Space.xs) {
                    Text("Pathivon")
                        .font(PDS.TypeScale.screenTitle)
                        .foregroundStyle(AppPalette.ink)
                    Text("Stay, switch, or add a path — grounded in data.")
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, isEditingForm ? 0 : PDS.Space.xxl)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Pathivon. Stay, switch, or add a path, grounded in data.")
    }

    // MARK: Form

    private var formSection: some View {
        VStack(alignment: .leading, spacing: PDS.Space.lg) {
            TextField("Email", text: $email)
                .textInputAutocapitalization(.never)
                .keyboardType(.emailAddress)
                .autocorrectionDisabled()
                .pdsField(focus: $focusedField, equals: .email)
                .accessibilityLabel("Email")

            if mode == .signUp {
                usernameSignupField

                VStack(alignment: .leading, spacing: PDS.Space.sm + 2) {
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
                    .pdsField()
                    .accessibilityLabel("Date of birth")

                    if isUnderMinimum {
                        PDSInlineNote(
                            text: "You need to be at least \(AgeGate.minimumAge) to use Pathivon. You're welcome back when you're old enough.",
                            tone: .warning
                        )
                    } else {
                        Text("Your birthday only confirms you're old enough to use Pathivon — it isn't shown on your profile.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            SecureField(mode == .signUp ? "Create password" : "Password", text: $password)
                .pdsField(focus: $focusedField, equals: .password)
                .accessibilityLabel(mode == .signUp ? "Create password" : "Password")

            if mode == .signUp {
                VStack(alignment: .leading, spacing: PDS.Space.md) {
                    PolicyAcknowledgmentToggle(
                        isOn: $acceptedPolicies,
                        text: "",
                        markdownText: "I agree to the [Terms of Service](pathivon://terms) and [Community Guidelines](pathivon://guidelines).",
                        onOpenLink: { url in
                            guard url.scheme == "pathivon" else { return }
                            if url.host == "terms" {
                                activePolicy = .termsOfService
                            } else if url.host == "guidelines" {
                                activePolicy = .communityGuidelines
                            }
                        }
                    )

                    Text("You must be old enough to use Pathivon under its eligibility rules. Student comments and creator content are subject to moderation.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let authErrorMessage = session.authErrorMessage {
                PDSInlineNote(text: authErrorMessage, tone: .error)
            }
        }
    }

    /// Onboarding remodel (P1) — signup username field with inline availability.
    /// Availability is advisory (fails open offline); the age gate and username
    /// presence are the real client-side signup requirements.
    private var usernameSignupField: some View {
        VStack(alignment: .leading, spacing: PDS.Space.sm) {
            TextField("Username", text: Binding(
                get: { username },
                set: { value in
                    let normalized = AppSession.normalizedUsername(from: value)
                    if normalized != username {
                        username = normalized
                        scheduleUsernameAvailabilityCheck()
                    }
                }
            ))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .pdsField(focus: $focusedField, equals: .username)
            .accessibilityLabel("Username")

            HStack(spacing: PDS.Space.sm) {
                Text("@\(normalizedUsername.isEmpty ? "yourname" : normalizedUsername)")
                    .font(PDS.TypeScale.label)
                    .foregroundStyle(.secondary)

                Spacer(minLength: 0)

                switch usernameAvailability {
                case .checking:
                    PathivonSpinner(size: .small)
                case .available:
                    Label("Available", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                        .labelStyle(.titleAndIcon)
                case .taken:
                    Label("Taken", systemImage: "xmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .labelStyle(.titleAndIcon)
                case .idle:
                    EmptyView()
                }
            }
        }
    }

    private func scheduleUsernameAvailabilityCheck() {
        usernameCheckTask?.cancel()
        let candidate = normalizedUsername
        guard candidate.count >= 3 else {
            usernameAvailability = .idle
            return
        }
        usernameAvailability = .checking
        usernameCheckTask = Task {
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            let available = await session.isUsernameAvailable(candidate)
            guard !Task.isCancelled, candidate == normalizedUsername else { return }
            usernameAvailability = available ? .available : .taken
        }
    }

    // MARK: Actions

    private var actionSection: some View {
        VStack(spacing: PDS.Space.lg) {
            Button {
                focusedField = nil
                session.setAuthError(nil)
                let submitMode = mode
                let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
                let trimmedPassword = password.trimmingCharacters(in: .whitespacesAndNewlines)
                let submittedUsername = normalizedUsername
                let submittedDateOfBirth = dateOfBirth
                let submissionID = UUID()
                authUILogger.log("submit.tap mode=\(submitMode.rawValue) email=\(trimmedEmail) submission=\(submissionID.uuidString)")
                activeSubmissionID = submissionID
                isSubmitting = true

                DispatchQueue.main.asyncAfter(deadline: .now() + 20) {
                    guard activeSubmissionID == submissionID else { return }
                    authUILogger.error("submit.timeout submission=\(submissionID.uuidString)")
                    isSubmitting = false
                    activeSubmissionID = nil
                    session.setAuthError("Pathivon could not complete authentication in time. Check your connection and try again.")
                }

                Task {
                    defer {
                        if activeSubmissionID == submissionID {
                            authUILogger.log("submit.defer.clear submission=\(submissionID.uuidString)")
                            activeSubmissionID = nil
                            isSubmitting = false
                        }
                    }

                    do {
                        if submitMode == .signUp {
                            try await submitWithTimeout(seconds: 20) {
                                try await session.signUp(
                                    email: trimmedEmail,
                                    password: trimmedPassword,
                                    username: submittedUsername,
                                    dateOfBirth: submittedDateOfBirth
                                )
                            }
                        } else {
                            try await submitWithTimeout(seconds: 20) {
                                try await session.performStudentLogin(
                                    email: trimmedEmail,
                                    password: trimmedPassword
                                )
                            }
                        }
                        authUILogger.log("submit.success mode=\(submitMode.rawValue) submission=\(submissionID.uuidString)")
                    } catch {
                        authUILogger.error("submit.failure mode=\(submitMode.rawValue) submission=\(submissionID.uuidString) error=\(error.localizedDescription)")
                        session.setAuthError(error.localizedDescription)
                    }
                }
            } label: {
                HStack(spacing: PDS.Space.sm) {
                    if isSubmitting {
                        PathivonSpinner(size: .small, color: .white)
                    }
                    Text(isSubmitting ? "Working…" : (mode == .signUp ? "Create account" : "Log in"))
                }
            }
            .pdsButton(.primary)
            .disabled(!canContinue || isSubmitting)
        }
    }

    // MARK: Role choice (sign-up)

    /// Sign-up role selector. Reuses PDS tokens; no new persisted state.
    private var roleChooser: some View {
        VStack(alignment: .leading, spacing: PDS.Space.sm) {
            Text("I'm signing up as")
                .font(PDS.TypeScale.label)
                .foregroundStyle(.secondary)

            VStack(spacing: PDS.Space.sm) {
                ForEach(AuthRole.allCases, id: \.self) { option in
                    RoleOptionCard(
                        role: option,
                        isSelected: role == option
                    ) {
                        guard role != option else { return }
                        focusedField = nil
                        session.setAuthError(nil)
                        withAnimation(PDS.Motion.expand) { role = option }
                    }
                }
            }
        }
    }

    /// Shown when the Trusted Voice / Creator role is selected at sign-up.
    /// Routes into the existing, server-backed trusted-voice entry
    /// (`NonStudentLoginView`: sign in for approved voices + apply for access).
    private var trustedVoicePanel: some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            PDSInlineNote(
                text: "Trusted voices and creators publish sourced insights on Pathivon. Access is reviewed by our team — sign in if you're already approved, or apply for access.",
                tone: .info
            )

            Button("Continue") {
                focusedField = nil
                session.setAuthError(nil)
                showingNonStudentAuth = true
            }
            .pdsButton(.primary)
        }
    }

    @ViewBuilder
    private var schoolVerificationSection: some View {
        if isSchoolVerified {
            VStack(alignment: .leading, spacing: PDS.Space.sm) {
                PDSStatusBadge(label: "School verified", tone: .positive)

                Text(verificationSuccessText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } else {
            VStack(alignment: .leading, spacing: PDS.Space.sm + 2) {
                PDSInlineNote(text: verificationInstructionText, tone: .info)

                if let verificationWarningText {
                    PDSInlineNote(text: verificationWarningText, tone: .warning)
                }
            }
        }
    }

    private var verificationSuccessText: String {
        let normalizedSchool = SchoolDirectory.normalizedSchoolName(schoolQuery)
        if SchoolDirectory.isOutOfCountrySelection(normalizedSchool) {
            return "Your institutional email is accepted for international verification."
        }

        return "Your .edu address is accepted for \(normalizedSchool)."
    }

    private var verificationInstructionText: String {
        if SchoolDirectory.isOutOfCountrySelection(schoolQuery) {
            return "Select Out of country and use your institution-issued email to verify your school."
        }

        return "Enter your school and use your official .edu email to verify it."
    }

    private var verificationWarningText: String? {
        guard hasLeftEmailField, focusedField != .email else {
            return nil
        }

        guard let domain = SchoolDirectory.emailDomain(for: email) else {
            return nil
        }

        if SchoolDirectory.isOutOfCountrySelection(schoolQuery) {
            return SchoolDirectory.isInstitutionalEmail(email)
                ? nil
                : "Use an institution-issued email instead of a personal inbox for international verification."
        }

        return domain.hasSuffix(".edu")
            ? nil
            : "Current email domain \(domain) is not eligible for U.S. school verification."
    }

    private func filteredSuggestions(query: String, in values: [String]) -> [String] {
        SuggestionMatcher.filteredSuggestions(query: query, in: values)
    }

    @ViewBuilder
    private func suggestionField(
        title: String,
        text: Binding<String>,
        suggestions: [String],
        focusedFieldCase: Field
    ) -> some View {
        VStack(alignment: .leading, spacing: PDS.Space.sm) {
            TextField(title, text: text)
                .textInputAutocapitalization(.words)
                .pdsField(focus: $focusedField, equals: focusedFieldCase)
                .accessibilityLabel(title)

            if focusedField == focusedFieldCase && !suggestions.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(suggestions, id: \.self) { suggestion in
                            Button {
                                text.wrappedValue = suggestion
                                focusedField = nil
                            } label: {
                                HStack {
                                    Text(suggestion)
                                        .font(PDS.TypeScale.body)
                                        .foregroundStyle(AppPalette.ink)
                                    Spacer()
                                }
                                .padding(.horizontal, PDS.Space.lg)
                                .padding(.vertical, PDS.Space.md)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if suggestion != suggestions.last {
                                PDSDivider(inset: PDS.Space.lg)
                            }
                        }
                    }
                }
                .frame(maxHeight: 180)
                .background(AppPalette.surfaceRaised)
                .overlay(
                    RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous)
                        .stroke(AppPalette.line, lineWidth: PDS.Border.hairline)
                )
                .clipShape(RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous))
            }
        }
    }
}

private func submitWithTimeout(
    seconds: Double,
    operation: @escaping @Sendable () async throws -> Void
) async throws {
    try await withThrowingTaskGroup(of: Void.self) { group in
        group.addTask {
            try await operation()
        }

        group.addTask {
            try await Task.sleep(for: .seconds(seconds))
            throw AuthServiceError.remote("Pathivon could not complete authentication in time. Check your connection and try again.")
        }

        let result = try await group.next()
        group.cancelAll()
        _ = result
    }
}

/// Selectable role row for the sign-up role chooser. Styled from PDS tokens on
/// the dark auth canvas; selected state uses the ink (white) accent for
/// contrast — no new brand color.
private struct RoleOptionCard: View {
    let role: AuthRole
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: PDS.Space.md) {
                Image(systemName: role.systemImage)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(isSelected ? AppPalette.ink : Color.secondary)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 2) {
                    Text(role.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(AppPalette.ink)
                    Text(role.summary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 0)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(isSelected ? AppPalette.ink : AppPalette.line)
            }
            .padding(PDS.Space.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous)
                    .fill(AppPalette.surfaceRaised)
            )
            .overlay(
                RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous)
                    .stroke(
                        isSelected ? AppPalette.ink : AppPalette.line,
                        lineWidth: isSelected ? 1.5 : PDS.Border.hairline
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(role.title). \(role.summary)")
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : [.isButton])
    }
}

private struct NonStudentLoginView: View {
    private enum Field: Hashable {
        case email
        case password
    }

    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    @State private var showingAccessRequest = false
    @State private var showingClaimAccess = false
    @State private var activePolicy: PolicyDocumentKind?
    @State private var email = ""
    @State private var password = ""
    @FocusState private var focusedField: Field?

    private var canContinue: Bool {
        !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: PDS.Space.xxl) {
                AuthFlowHeader(
                    title: "Non-student sign in",
                    subtitle: "For approved publishers, educators, and other trusted voices."
                )

                VStack(alignment: .leading, spacing: PDS.Space.lg) {
                    TextField("Email", text: $email)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.emailAddress)
                        .autocorrectionDisabled()
                        .pdsField(focus: $focusedField, equals: .email)

                    SecureField("Password", text: $password)
                        .pdsField(focus: $focusedField, equals: .password)

                    Text("This sign-in is for accounts approved to publish or manage trusted-voice content. Student accounts should use the main sign up / log in flow.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    PolicyInlineLinks(links: [
                        (.creatorStandards, { activePolicy = .creatorStandards }),
                        (.termsOfService, { activePolicy = .termsOfService })
                    ])

                    Button("Apply for access") {
                        focusedField = nil
                        showingAccessRequest = true
                    }
                    .pdsButton(.ghost, fullWidth: false)

                    Button("Claim approved access") {
                        focusedField = nil
                        showingClaimAccess = true
                    }
                    .pdsButton(.ghost, fullWidth: false)

                    if let authErrorMessage = session.authErrorMessage {
                        PDSInlineNote(text: authErrorMessage, tone: .error)
                    }

                    Button(session.isPerformingNonStudentLogin ? "Working…" : "Sign in") {
                        focusedField = nil
                        session.setAuthError(nil)
                        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
                        let trimmedPassword = password.trimmingCharacters(in: .whitespacesAndNewlines)
                        session.submitNonStudentLogin(
                            email: trimmedEmail,
                            password: trimmedPassword
                        )
                    }
                    .pdsButton(.primary)
                    .disabled(!canContinue || session.isPerformingNonStudentLogin)

                    HStack {
                        Spacer(minLength: 0)
                        Button("Back to student sign up") {
                            dismiss()
                        }
                        .pdsButton(.ghost, fullWidth: false)
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, PDS.Space.xl)
            .padding(.bottom, PDS.Space.huge)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(AppPalette.authHeroNavy.ignoresSafeArea())
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    focusedField = nil
                }
            }
        }
        .environment(\.colorScheme, authCanvasScheme)
        .fullScreenCover(isPresented: $showingAccessRequest) {
            NonStudentAccessRequestView(session: session)
        }
        .fullScreenCover(isPresented: $showingClaimAccess) {
            NonStudentClaimAccessView(session: session)
        }
        .fullScreenCover(item: $activePolicy) { policy in
            NavigationStack {
                PolicyDocumentView(document: policy)
            }
        }
    }
}

/// Shared compact header for the auth sub-flows (non-student, apply, claim).
private struct AuthFlowHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: PDS.Space.md) {
            AppLogoMark(style: .authHero)
                .frame(width: 64, height: 64)

            VStack(spacing: PDS.Space.xs) {
                Text(title)
                    .font(PDS.TypeScale.sectionTitle)
                    .foregroundStyle(AppPalette.ink)
                Text(subtitle)
                    .font(PDS.TypeScale.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, PDS.Space.xl)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, PDS.Space.xl)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title). \(subtitle)")
    }
}

private struct NonStudentAccessRequestView: View {
    private enum Field: Hashable {
        case contactEmail
        case requestedHandle
        case displayName
        case roleTitle
        case organization
        case websiteURL
        case applicationBio
        case credentialSummary
        case evidenceLinks
    }

    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    @State private var draft = CreatorAccessRequestDraft()
    @State private var didSubmit = false
    @State private var acceptedCreatorStandards = false
    @State private var acceptedTerms = false
    @State private var activePolicy: PolicyDocumentKind?
    @FocusState private var focusedField: Field?

    private var canSubmit: Bool {
        !draft.contactEmail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.requestedHandle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.roleTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.organization.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.applicationBio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.credentialSummary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            acceptedCreatorStandards &&
            acceptedTerms
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: PDS.Space.xxl) {
                AuthFlowHeader(
                    title: "Apply for access",
                    subtitle: "For publishers, educators, advisors, and other non-student voices who need Pathivon review before account access is created."
                )

                VStack(alignment: .leading, spacing: PDS.Space.lg) {
                    if didSubmit {
                        VStack(alignment: .leading, spacing: PDS.Space.sm) {
                            PDSStatusBadge(label: "Application received", tone: .positive)

                            Text("Pathivon will review your request before creating non-student publishing access.")
                                .font(PDS.TypeScale.callout)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        TextField("Contact email", text: $draft.contactEmail)
                            .textInputAutocapitalization(.never)
                            .keyboardType(.emailAddress)
                            .autocorrectionDisabled()
                            .pdsField(focus: $focusedField, equals: .contactEmail)

                        TextField("Requested handle", text: $draft.requestedHandle)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .pdsField(focus: $focusedField, equals: .requestedHandle)

                        TextField("Display name", text: $draft.displayName)
                            .textInputAutocapitalization(.words)
                            .pdsField(focus: $focusedField, equals: .displayName)

                        TextField("Role title", text: $draft.roleTitle)
                            .textInputAutocapitalization(.words)
                            .pdsField(focus: $focusedField, equals: .roleTitle)

                        TextField("Organization / publication", text: $draft.organization)
                            .textInputAutocapitalization(.words)
                            .pdsField(focus: $focusedField, equals: .organization)

                        Picker("Applicant type", selection: $draft.applicantType) {
                            ForEach(CreatorApplicantType.allCases, id: \.self) { type in
                                Text(type.title).tag(type)
                            }
                        }
                        .pickerStyle(.menu)
                        .pdsField()

                        TextField("Website or profile link", text: $draft.websiteURL)
                            .textInputAutocapitalization(.never)
                            .keyboardType(.URL)
                            .autocorrectionDisabled()
                            .pdsField(focus: $focusedField, equals: .websiteURL)

                        TextField("Why you want to publish on Pathivon", text: $draft.applicationBio, axis: .vertical)
                            .lineLimit(4, reservesSpace: true)
                            .pdsField(focus: $focusedField, equals: .applicationBio)

                        TextField("Credential summary", text: $draft.credentialSummary, axis: .vertical)
                            .lineLimit(3, reservesSpace: true)
                            .pdsField(focus: $focusedField, equals: .credentialSummary)

                        TextField("Evidence links (one per line)", text: $draft.evidenceLinksText, axis: .vertical)
                            .lineLimit(4, reservesSpace: true)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .pdsField(focus: $focusedField, equals: .evidenceLinks)

                        VStack(alignment: .leading, spacing: PDS.Space.md) {
                            PolicyAcknowledgmentToggle(
                                isOn: $acceptedCreatorStandards,
                                text: "I have read the Creator Standards and understand that publisher or educator access is subject to review, sourcing expectations, and verification rules."
                            )

                            PolicyAcknowledgmentToggle(
                                isOn: $acceptedTerms,
                                text: "I agree to the Terms of Service and understand that non-student access is discretionary and may be denied, restricted, or revoked."
                            )

                            PolicyInlineLinks(links: [
                                (.creatorStandards, { activePolicy = .creatorStandards }),
                                (.communityGuidelines, { activePolicy = .communityGuidelines }),
                                (.termsOfService, { activePolicy = .termsOfService })
                            ])
                        }

                        if let syncStatusMessage = session.syncStatusMessage,
                           syncStatusMessage.contains("request") || syncStatusMessage.contains("Access request") {
                            PDSInlineNote(text: syncStatusMessage, tone: .info)
                        }

                        Button(session.isSubmittingCreatorAccessRequest ? "Submitting…" : "Send application") {
                            focusedField = nil
                            Task {
                                let didSubmitRequest = await session.submitCreatorAccessRequest(draft)
                                if didSubmitRequest {
                                    didSubmit = true
                                }
                            }
                        }
                        .pdsButton(.primary)
                        .disabled(!canSubmit || session.isSubmittingCreatorAccessRequest)
                    }

                    HStack {
                        Spacer(minLength: 0)
                        Button(didSubmit ? "Done" : "Back to non-student sign in") {
                            dismiss()
                        }
                        .pdsButton(.ghost, fullWidth: false)
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, PDS.Space.xl)
            .padding(.bottom, PDS.Space.huge)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(AppPalette.authHeroNavy.ignoresSafeArea())
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    focusedField = nil
                }
            }
        }
        .environment(\.colorScheme, authCanvasScheme)
        .fullScreenCover(item: $activePolicy) { policy in
            NavigationStack {
                PolicyDocumentView(document: policy)
            }
        }
    }
}

private struct NonStudentClaimAccessView: View {
    private enum Field: Hashable {
        case email
        case password
        case confirmPassword
    }

    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    @State private var email = ""
    @State private var password = ""
    @State private var confirmPassword = ""
    @FocusState private var focusedField: Field?

    private var passwordsMatch: Bool {
        !password.isEmpty && password == confirmPassword
    }

    private var canSubmit: Bool {
        !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            passwordsMatch
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: PDS.Space.xxl) {
                AuthFlowHeader(
                    title: "Claim approved access",
                    subtitle: "Use the email from your approved non-student request to create publishing credentials."
                )

                VStack(alignment: .leading, spacing: PDS.Space.lg) {
                    TextField("Approved email", text: $email)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.emailAddress)
                        .autocorrectionDisabled()
                        .pdsField(focus: $focusedField, equals: .email)

                    SecureField("Create password", text: $password)
                        .pdsField(focus: $focusedField, equals: .password)

                    SecureField("Confirm password", text: $confirmPassword)
                        .pdsField(focus: $focusedField, equals: .confirmPassword)

                    if !confirmPassword.isEmpty && !passwordsMatch {
                        PDSInlineNote(text: "Passwords do not match.", tone: .error)
                    }

                    if let authErrorMessage = session.authErrorMessage {
                        PDSInlineNote(text: authErrorMessage, tone: .error)
                    }

                    Button(session.isPerformingNonStudentClaim ? "Working…" : "Create non-student account") {
                        focusedField = nil
                        session.setAuthError(nil)
                        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
                        let trimmedPassword = password.trimmingCharacters(in: .whitespacesAndNewlines)
                        session.submitNonStudentClaim(
                            email: trimmedEmail,
                            password: trimmedPassword
                        )
                    }
                    .pdsButton(.primary)
                    .disabled(!canSubmit || session.isPerformingNonStudentClaim)

                    Text("If your request was approved but email confirmation is enabled, confirm the email first and then use non-student sign in.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    HStack {
                        Spacer(minLength: 0)
                        Button("Back to non-student sign in") {
                            dismiss()
                        }
                        .pdsButton(.ghost, fullWidth: false)
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, PDS.Space.xl)
            .padding(.bottom, PDS.Space.huge)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(AppPalette.authHeroNavy.ignoresSafeArea())
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    focusedField = nil
                }
            }
        }
        .environment(\.colorScheme, authCanvasScheme)
    }
}

struct LoginView_Previews: PreviewProvider {
    static var previews: some View {
        LoginView(session: AppSession())
    }
}
