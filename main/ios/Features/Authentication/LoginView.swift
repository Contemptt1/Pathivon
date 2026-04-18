import SwiftUI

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

    private static let authHeroBackground = Color(
        red: 31.0 / 255.0,
        green: 45.0 / 255.0,
        blue: 74.0 / 255.0
    )

    @ObservedObject var session: AppSession
    @State private var mode: AuthMode = .signUp
    @State private var email: String
    @State private var dateOfBirth: Date
    @State private var schoolQuery: String
    @State private var password = ""
    @State private var isSubmitting = false
    @State private var hasLeftEmailField = false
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
                isSchoolVerified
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
                            authModePicker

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

                            if let authErrorMessage = session.authErrorMessage {
                                Text(authErrorMessage)
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            }

                            Button(isSubmitting ? "Working..." : (mode == .signUp ? "Create account" : "Log in")) {
                                focusedField = nil
                                isSubmitting = true
                                session.setAuthError(nil)

                                Task {
                                    do {
                                        if mode == .signUp {
                                            try await session.signUp(
                                                email: email.trimmingCharacters(in: .whitespacesAndNewlines),
                                                password: password.trimmingCharacters(in: .whitespacesAndNewlines),
                                                schoolName: SchoolDirectory.normalizedSchoolName(schoolQuery),
                                                dateOfBirth: dateOfBirth
                                            )
                                        } else {
                                            try await session.logIn(
                                                email: email.trimmingCharacters(in: .whitespacesAndNewlines),
                                                password: password.trimmingCharacters(in: .whitespacesAndNewlines)
                                            )
                                        }
                                    } catch {
                                        session.setAuthError(error.localizedDescription)
                                    }

                                    isSubmitting = false
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(AppPalette.navy)
                            .disabled(!canContinue || isSubmitting)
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
            .background(Self.authHeroBackground.ignoresSafeArea())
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

    private var heroSection: some View {
        ZStack {
            Self.authHeroBackground

            Image("AuthHeroLogo")
                .resizable()
                .interpolation(.high)
                .antialiased(true)
                .aspectRatio(contentMode: .fit)
                .frame(width: 176, height: 176)
        }
        .frame(maxWidth: .infinity)
    }

    private var authModePicker: some View {
        HStack(spacing: 10) {
            ForEach(AuthMode.allCases, id: \.self) { authMode in
                Button(authMode.rawValue) {
                    mode = authMode
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(mode == authMode ? .white : AppPalette.ink)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(mode == authMode ? AppPalette.navy : AppPalette.surfaceRaised)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .contentShape(Rectangle())
            }
        }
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

struct LoginView_Previews: PreviewProvider {
    static var previews: some View {
        LoginView(session: AppSession())
    }
}
