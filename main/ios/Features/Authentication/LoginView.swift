import SwiftUI
import OSLog

private let authUILogger = Logger(subsystem: "com.projectgrad.pathivon", category: "AuthUI")

private enum AuthMode: String, CaseIterable {
    case signUp = "Sign up"
    case logIn = "Log in"
}

struct LoginView: View {
    private enum Field: Hashable {
        case email
        case school
        case password
    }

    @ObservedObject var session: AppSession
    @State private var mode: AuthMode = .logIn
    @State private var showingNonStudentAuth = false
    @State private var email: String
    @State private var dateOfBirth: Date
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

    private var canContinue: Bool {
        let normalizedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedPassword = password.trimmingCharacters(in: .whitespacesAndNewlines)

        switch mode {
        case .signUp:
            return !normalizedEmail.isEmpty &&
                !normalizedPassword.isEmpty &&
                isSchoolVerified &&
                acceptedPolicies
        case .logIn:
            return !normalizedEmail.isEmpty && !normalizedPassword.isEmpty
        }
    }

    private var isEditingForm: Bool {
        focusedField != nil
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 18) {
                    heroSection
                        .frame(height: isEditingForm ? 120 : geometry.size.height * 0.32)
                        .animation(.easeInOut(duration: 0.2), value: isEditingForm)

                    AppSurface {
                        VStack(alignment: .leading, spacing: 18) {
                            TextField(mode == .signUp ? "School email" : "Email", text: $email)
                                .textInputAutocapitalization(.never)
                                .keyboardType(.emailAddress)
                                .appFieldStyle()
                                .focused($focusedField, equals: .email)

                            if mode == .signUp {
                                DatePicker(
                                    "Date of birth",
                                    selection: $dateOfBirth,
                                    in: ...Date.now,
                                    displayedComponents: .date
                                )
                                .datePickerStyle(.compact)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .background(AppPalette.surfaceRaised)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .stroke(AppPalette.line, lineWidth: 1)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }

                            if mode == .signUp {
                                VStack(alignment: .leading, spacing: 10) {
                                    suggestionField(
                                        title: "School",
                                        text: $schoolQuery,
                                        suggestions: filteredSuggestions(
                                            query: schoolQuery,
                                            in: session.schoolOptions
                                        ),
                                        focusedFieldCase: .school
                                    )

                                    schoolVerificationSection
                                }
                            }

                            SecureField(mode == .signUp ? "Create password" : "Password", text: $password)
                                .appFieldStyle()
                                .focused($focusedField, equals: .password)

                            if mode == .logIn {
                                Button {
                                    mode = .signUp
                                } label: {
                                    Text("Need an Account?")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(AppPalette.navy)
                                }
                                .buttonStyle(.plain)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }

                            if mode == .signUp {
                                VStack(alignment: .leading, spacing: 12) {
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
                                Text(authErrorMessage)
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            }

                            Button(isSubmitting ? "Working..." : (mode == .signUp ? "Create account" : "Log in")) {
                                focusedField = nil
                                session.setAuthError(nil)
                                let submitMode = mode
                                let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
                                let trimmedPassword = password.trimmingCharacters(in: .whitespacesAndNewlines)
                                let normalizedSchool = SchoolDirectory.normalizedSchoolName(schoolQuery)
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
                                                    schoolName: normalizedSchool,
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
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(AppPalette.navy)
                            .disabled(!canContinue || isSubmitting)

                            if mode == .signUp {
                                Button {
                                    mode = .logIn
                                } label: {
                                    Text("Already have an Account?")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(AppPalette.navy)
                                }
                                .buttonStyle(.plain)
                                .frame(maxWidth: .infinity, alignment: .leading)

                                Button("Non-student sign in") {
                                    focusedField = nil
                                    showingNonStudentAuth = true
                                }
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .center)
                            }
                        }
                    }
                    .padding(.bottom, 24)
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .frame(maxWidth: .infinity, alignment: .top)
            }
            .scrollDismissesKeyboard(.interactively)
            .contentShape(Rectangle())
            .onTapGesture {
                focusedField = nil
            }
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
        }
        .ignoresSafeArea(edges: .top)
        .fullScreenCover(isPresented: $showingNonStudentAuth) {
            NonStudentLoginView(session: session)
        }
        .fullScreenCover(item: $activePolicy) { policy in
            NavigationStack {
                PolicyDocumentView(document: policy)
            }
        }
    }

    private var heroSection: some View {
        ZStack {
            AppPalette.authHeroNavy

            Image("AuthHeroLogo")
                .resizable()
                .interpolation(.high)
                .antialiased(true)
                .aspectRatio(contentMode: .fit)
                .frame(width: 176, height: 176)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var schoolVerificationSection: some View {
        if isSchoolVerified {
            VStack(alignment: .leading, spacing: 8) {
                Label("School verified", systemImage: "checkmark.seal.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppPalette.navy)

                Text(verificationSuccessText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text(verificationInstructionText)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if let verificationWarningText {
                    Text(verificationWarningText)
                        .font(.caption)
                        .foregroundStyle(.orange)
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
            : "Current email domain `\(domain)` is not eligible for U.S. school verification."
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
        VStack(alignment: .leading, spacing: 8) {
            TextField(title, text: text)
                .textInputAutocapitalization(.words)
                .appFieldStyle()
                .focused($focusedField, equals: focusedFieldCase)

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
                                        .foregroundStyle(AppPalette.ink)
                                    Spacer()
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if suggestion != suggestions.last {
                                Divider()
                            }
                        }
                    }
                }
                .frame(maxHeight: 180)
                .background(AppPalette.surfaceRaised)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(AppPalette.line, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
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
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 18) {
                    ZStack {
                        AppPalette.authHeroNavy

                        VStack(spacing: 10) {
                            Image("AuthHeroLogo")
                                .resizable()
                                .interpolation(.high)
                                .antialiased(true)
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 124, height: 124)

                            Text("Non-student sign in")
                                .font(AppTypography.sectionTitle)
                                .foregroundStyle(.white)

                            Text("For approved publishers, educators, and other trusted voices.")
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.8))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 24)
                        }
                    }
                    .frame(height: geometry.size.height * 0.3)

                    AppSurface {
                        VStack(alignment: .leading, spacing: 18) {
                            TextField("Email", text: $email)
                                .textInputAutocapitalization(.never)
                                .keyboardType(.emailAddress)
                                .autocorrectionDisabled()
                                .appFieldStyle()
                                .focused($focusedField, equals: .email)

                            SecureField("Password", text: $password)
                                .appFieldStyle()
                                .focused($focusedField, equals: .password)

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
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(AppPalette.navy)
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Button("Claim approved access") {
                                focusedField = nil
                                showingClaimAccess = true
                            }
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(AppPalette.navy)
                            .frame(maxWidth: .infinity, alignment: .leading)

                            if let authErrorMessage = session.authErrorMessage {
                                Text(authErrorMessage)
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            }

                            Button(session.isPerformingNonStudentLogin ? "Working..." : "Sign in") {
                                focusedField = nil
                                session.setAuthError(nil)
                                let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
                                let trimmedPassword = password.trimmingCharacters(in: .whitespacesAndNewlines)
                                session.submitNonStudentLogin(
                                    email: trimmedEmail,
                                    password: trimmedPassword
                                )
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(AppPalette.navy)
                            .disabled(!canContinue || session.isPerformingNonStudentLogin)

                            Button("Back to student sign up") {
                                dismiss()
                            }
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                        }
                    }
                    .padding(.bottom, 24)
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .frame(maxWidth: .infinity, alignment: .top)
            }
            .scrollDismissesKeyboard(.interactively)
            .contentShape(Rectangle())
            .onTapGesture {
                focusedField = nil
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
        }
        .ignoresSafeArea(edges: .top)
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
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 18) {
                    ZStack {
                        AppPalette.authHeroNavy

                        VStack(spacing: 10) {
                            Image("AuthHeroLogo")
                                .resizable()
                                .interpolation(.high)
                                .antialiased(true)
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 112, height: 112)

                            Text("Apply for access")
                                .font(AppTypography.sectionTitle)
                                .foregroundStyle(.white)

                            Text("For publishers, educators, advisors, and other non-student voices who need Pathivon review before account access is created.")
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.8))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 24)
                        }
                    }
                    .frame(height: geometry.size.height * 0.28)

                    AppSurface {
                        VStack(alignment: .leading, spacing: 16) {
                            if didSubmit {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Application received")
                                        .font(.headline)
                                        .foregroundStyle(AppPalette.ink)

                                    Text("Pathivon will review your request before creating non-student publishing access.")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                TextField("Contact email", text: $draft.contactEmail)
                                    .textInputAutocapitalization(.never)
                                    .keyboardType(.emailAddress)
                                    .autocorrectionDisabled()
                                    .appFieldStyle()
                                    .focused($focusedField, equals: .contactEmail)

                                TextField("Requested handle", text: $draft.requestedHandle)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .appFieldStyle()
                                    .focused($focusedField, equals: .requestedHandle)

                                TextField("Display name", text: $draft.displayName)
                                    .textInputAutocapitalization(.words)
                                    .appFieldStyle()
                                    .focused($focusedField, equals: .displayName)

                                TextField("Role title", text: $draft.roleTitle)
                                    .textInputAutocapitalization(.words)
                                    .appFieldStyle()
                                    .focused($focusedField, equals: .roleTitle)

                                TextField("Organization / publication", text: $draft.organization)
                                    .textInputAutocapitalization(.words)
                                    .appFieldStyle()
                                    .focused($focusedField, equals: .organization)

                                Picker("Applicant type", selection: $draft.applicantType) {
                                    ForEach(CreatorApplicantType.allCases, id: \.self) { type in
                                        Text(type.title).tag(type)
                                    }
                                }
                                .pickerStyle(.menu)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .background(AppPalette.surfaceRaised)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .stroke(AppPalette.line, lineWidth: 1)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                                TextField("Website or profile link", text: $draft.websiteURL)
                                    .textInputAutocapitalization(.never)
                                    .keyboardType(.URL)
                                    .autocorrectionDisabled()
                                    .appFieldStyle()
                                    .focused($focusedField, equals: .websiteURL)

                                TextField("Why you want to publish on Pathivon", text: $draft.applicationBio, axis: .vertical)
                                    .lineLimit(4, reservesSpace: true)
                                    .appFieldStyle()
                                    .focused($focusedField, equals: .applicationBio)

                                TextField("Credential summary", text: $draft.credentialSummary, axis: .vertical)
                                    .lineLimit(3, reservesSpace: true)
                                    .appFieldStyle()
                                    .focused($focusedField, equals: .credentialSummary)

                                TextField("Evidence links (one per line)", text: $draft.evidenceLinksText, axis: .vertical)
                                    .lineLimit(4, reservesSpace: true)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .appFieldStyle()
                                    .focused($focusedField, equals: .evidenceLinks)

                                VStack(alignment: .leading, spacing: 12) {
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
                                    Text(syncStatusMessage)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Button(session.isSubmittingCreatorAccessRequest ? "Submitting..." : "Send application") {
                                    focusedField = nil
                                    Task {
                                        let didSubmitRequest = await session.submitCreatorAccessRequest(draft)
                                        if didSubmitRequest {
                                            didSubmit = true
                                        }
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(AppPalette.navy)
                                .disabled(!canSubmit || session.isSubmittingCreatorAccessRequest)
                            }

                            Button(didSubmit ? "Done" : "Back to non-student sign in") {
                                dismiss()
                            }
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                        }
                    }
                    .padding(.bottom, 24)
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .frame(maxWidth: .infinity, alignment: .top)
            }
            .scrollDismissesKeyboard(.interactively)
            .contentShape(Rectangle())
            .onTapGesture {
                focusedField = nil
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
        }
        .ignoresSafeArea(edges: .top)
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
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 18) {
                    ZStack {
                        AppPalette.authHeroNavy

                        VStack(spacing: 10) {
                            Image("AuthHeroLogo")
                                .resizable()
                                .interpolation(.high)
                                .antialiased(true)
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 112, height: 112)

                            Text("Claim approved access")
                                .font(AppTypography.sectionTitle)
                                .foregroundStyle(.white)

                            Text("Use the email from your approved non-student request to create publishing credentials.")
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.8))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 24)
                        }
                    }
                    .frame(height: geometry.size.height * 0.28)

                    AppSurface {
                        VStack(alignment: .leading, spacing: 16) {
                            TextField("Approved email", text: $email)
                                .textInputAutocapitalization(.never)
                                .keyboardType(.emailAddress)
                                .autocorrectionDisabled()
                                .appFieldStyle()
                                .focused($focusedField, equals: .email)

                            SecureField("Create password", text: $password)
                                .appFieldStyle()
                                .focused($focusedField, equals: .password)

                            SecureField("Confirm password", text: $confirmPassword)
                                .appFieldStyle()
                                .focused($focusedField, equals: .confirmPassword)

                            if !confirmPassword.isEmpty && !passwordsMatch {
                                Text("Passwords do not match.")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            }

                            if let authErrorMessage = session.authErrorMessage {
                                Text(authErrorMessage)
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            }

                            Button(session.isPerformingNonStudentClaim ? "Working..." : "Create non-student account") {
                                focusedField = nil
                                session.setAuthError(nil)
                                let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
                                let trimmedPassword = password.trimmingCharacters(in: .whitespacesAndNewlines)
                                session.submitNonStudentClaim(
                                    email: trimmedEmail,
                                    password: trimmedPassword
                                )
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(AppPalette.navy)
                            .disabled(!canSubmit || session.isPerformingNonStudentClaim)

                            Text("If your request was approved but email confirmation is enabled, confirm the email first and then use non-student sign in.")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            Button("Back to non-student sign in") {
                                dismiss()
                            }
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                        }
                    }
                    .padding(.bottom, 24)
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .frame(maxWidth: .infinity, alignment: .top)
            }
            .scrollDismissesKeyboard(.interactively)
            .contentShape(Rectangle())
            .onTapGesture {
                focusedField = nil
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
        }
        .ignoresSafeArea(edges: .top)
    }
}

struct LoginView_Previews: PreviewProvider {
    static var previews: some View {
        LoginView(session: AppSession())
    }
}
