import SwiftUI

struct OnboardingView: View {
    private enum Field: Hashable {
        case fullName
        case email
        case school
        case currentMajor
        case alternateMajor
        case additionalPath(Int)
        case careerFocus
    }

    @ObservedObject var session: AppSession
    @State private var stepIndex = 0
    @State private var draftProfile: StudentProfile
    @State private var showsPrimaryAlternativePath: Bool
    @FocusState private var focusedField: Field?

    private let steps = [
        "Account",
        "School",
        "Path",
        "Goals"
    ]

    init(session: AppSession) {
        self.session = session
        _draftProfile = State(initialValue: session.profile)
        _showsPrimaryAlternativePath = State(initialValue: !session.profile.alternateMajor.isEmpty)
    }

    var body: some View {
        GeometryReader { geometry in
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    SectionEyebrow(text: "Onboarding")
                    ProgressDots(total: steps.count, current: stepIndex)
                    Text("Build a profile that can support real comparisons.")
                        .font(.system(size: 28, weight: .semibold, design: .serif))
                    Text("Keep setup short. Collect only what will improve recommendations.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { index, label in
                        Text(label)
                            .font(.caption.weight(index == stepIndex ? .semibold : .medium))
                            .foregroundStyle(index == stepIndex ? .white : AppPalette.ink)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(index == stepIndex ? AppPalette.navy : AppPalette.surfaceRaised)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }

                AppSurface {
                    VStack(alignment: .leading, spacing: 16) {
                        SectionEyebrow(text: "Step \(stepIndex + 1) of \(steps.count)")
                        Text(stepDescription)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        stepContent
                    }
                }
                .frame(maxHeight: stepIndex == 2 ? geometry.size.height * 0.56 : geometry.size.height * 0.38)

                Spacer(minLength: 0)

                HStack {
                    Button("Back") {
                        stepIndex = max(0, stepIndex - 1)
                    }
                    .buttonStyle(.bordered)
                    .tint(AppPalette.navy)
                    .disabled(stepIndex == 0)

                    Spacer()

                    if stepIndex < steps.count - 1 {
                        Button("Continue") {
                            let nextStepIndex = min(steps.count - 1, stepIndex + 1)
                            if nextStepIndex == 2 {
                                focusedField = nil
                                Task {
                                    await session.refreshMajors(for: draftProfile.school)
                                }
                            }
                            stepIndex = min(steps.count - 1, stepIndex + 1)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(AppPalette.navy)
                    } else {
                        Button("Open dashboard") {
                            session.finishOnboarding(with: draftProfile)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(AppPalette.navy)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .contentShape(Rectangle())
            .onTapGesture {
                focusedField = nil
            }
        }
        .background(AppPalette.paper.ignoresSafeArea())
    }

    private var stepDescription: String {
        switch stepIndex {
        case 0:
            return "Keep the identity layer simple so the profile can carry the product context."
        case 1:
            return draftProfile.isSchoolVerified
                ? "Verified school context is locked in from account setup. Add the academic details that shape graduation timing."
                : "School and graduation timing give the comparison engine the right baseline."
        case 2:
            return "Let students model more than one credible next move, including majors, minors, certificates, and pre-professional routes."
        default:
            return "Capture the direction the student wants so the recommendation layer can stay useful."
        }
    }

    @ViewBuilder
    private var stepContent: some View {
        switch stepIndex {
        case 0:
            Group {
                TextField("Full name", text: $draftProfile.fullName)
                    .textInputAutocapitalization(.words)
                    .appFieldStyle()
                    .focused($focusedField, equals: .fullName)
                TextField("Email", text: $draftProfile.email)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.emailAddress)
                    .appFieldStyle()
                    .focused($focusedField, equals: .email)
            }
        case 1:
            Group {
                suggestionField(
                    title: "Verified school",
                    text: $draftProfile.school,
                    suggestions: filteredSuggestions(
                        query: draftProfile.school,
                        in: session.schoolOptions
                    ),
                    focusedFieldCase: .school,
                    onSelect: { value in
                        handleSchoolSelection(value)
                    }
                )

                selectionField(
                    title: "Current year in school",
                    text: $draftProfile.standing,
                    suggestions: OnboardingOptions.schoolYears,
                    onSelect: { value in
                        draftProfile.standing = value
                    }
                )

                selectionField(
                    title: "Expected graduating year",
                    text: $draftProfile.graduationYear,
                    suggestions: OnboardingOptions.graduationYears,
                    onSelect: { value in
                        draftProfile.graduationYear = value
                    }
                )
            }
        case 2:
            VStack(alignment: .leading, spacing: 12) {
                suggestionField(
                    title: "Current major",
                    text: $draftProfile.currentMajor,
                    suggestions: filteredSuggestions(
                        query: draftProfile.currentMajor,
                        in: session.majorOptions
                    ),
                    focusedFieldCase: .currentMajor
                )

                if session.majorOptions.isEmpty && !draftProfile.school.isEmpty {
                    Text("Only official school-specific programs are shown here. If this stays empty, load the `institution_programs` seed into Supabase and tap `Resync from Supabase` in Profile.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if !session.majorOptions.isEmpty && session.pathOptions.isEmpty && !draftProfile.school.isEmpty {
                    Text("No school-specific alternative paths are available yet for the selected school.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if showsPrimaryAlternativePath {
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 10) {
                            pathTypeField(
                                title: "Path type",
                                selection: $draftProfile.alternatePathType
                            )

                            suggestionField(
                                title: "Alternative path",
                                text: $draftProfile.alternateMajor,
                                suggestions: filteredSuggestions(
                                    query: draftProfile.alternateMajor,
                                    in: availablePathSuggestions(
                                        for: draftProfile.alternatePathType,
                                        excluding: [draftProfile.currentMajor] + draftProfile.additionalPaths
                                    )
                                ),
                                focusedFieldCase: .alternateMajor
                            )
                        }

                        Button {
                            draftProfile.alternateMajor = ""
                            draftProfile.alternatePathType = .major
                            showsPrimaryAlternativePath = false
                            focusedField = nil
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.title3)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 14)
                    }
                }

                ForEach(Array(draftProfile.additionalPaths.enumerated()), id: \.offset) { index, _ in
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 10) {
                            pathTypeField(
                                title: "Path type",
                                selection: Binding(
                                    get: { pathType(at: index) },
                                    set: { setPathType($0, at: index) }
                                )
                            )

                            suggestionField(
                                title: "Additional path",
                                text: Binding(
                                    get: { draftProfile.additionalPaths[index] },
                                    set: { draftProfile.additionalPaths[index] = $0 }
                                ),
                                suggestions: filteredSuggestions(
                                    query: draftProfile.additionalPaths[index],
                                    in: availablePathSuggestions(
                                        for: pathType(at: index),
                                        excluding: [draftProfile.currentMajor, draftProfile.alternateMajor] +
                                            draftProfile.additionalPaths.enumerated().compactMap { offset, value in
                                                offset == index ? nil : value
                                            }
                                    )
                                ),
                                focusedFieldCase: .additionalPath(index)
                            )
                        }

                        Button {
                            draftProfile.additionalPaths.remove(at: index)
                            if index < draftProfile.additionalPathTypes.count {
                                draftProfile.additionalPathTypes.remove(at: index)
                            }
                            focusedField = nil
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.title3)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 14)
                    }
                }

                if !showsPrimaryAlternativePath || draftProfile.additionalPaths.count < 3 {
                    Button {
                        if !showsPrimaryAlternativePath {
                            showsPrimaryAlternativePath = true
                        } else {
                            draftProfile.additionalPaths.append("")
                            draftProfile.additionalPathTypes.append(.major)
                        }
                    } label: {
                        Label("Add another path", systemImage: "plus.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AppPalette.navy)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                }
            }
        default:
            suggestionField(
                title: "Primary goal",
                text: $draftProfile.careerInterests,
                suggestions: filteredSuggestions(
                    query: draftProfile.careerInterests,
                    in: OnboardingOptions.goalFocuses
                ),
                focusedFieldCase: .careerFocus
            )
        }
    }

    private func filteredSuggestions(query: String, in values: [String]) -> [String] {
        SuggestionMatcher.filteredSuggestions(query: query, in: values)
    }

    private func availablePathSuggestions(
        for pathType: AcademicPathType,
        excluding values: [String]
    ) -> [String] {
        let excluded = Set(
            values
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { !$0.isEmpty }
        )

        let matchingTypeOptions = session.pathOptions.filter {
            !excluded.contains($0.label.lowercased()) &&
            $0.type == pathType
        }.map(\.label)

        if !matchingTypeOptions.isEmpty {
            return matchingTypeOptions
        }

        return session.pathOptions.filter {
            !excluded.contains($0.label.lowercased())
        }.map(\.label)
    }

    private func handleSchoolSelection(_ schoolName: String) {
        let normalizedSchoolName = SchoolDirectory.normalizedSchoolName(schoolName)
        guard normalizedSchoolName != draftProfile.school else {
            draftProfile.verifiedSchoolName = normalizedSchoolName
            return
        }

        draftProfile.school = normalizedSchoolName
        draftProfile.verifiedSchoolName = normalizedSchoolName
        draftProfile.currentMajor = ""
        draftProfile.alternateMajor = ""
        draftProfile.alternatePathType = .major
        draftProfile.additionalPaths = []
        draftProfile.additionalPathTypes = []
        focusedField = nil

        Task {
            await session.refreshMajors(for: normalizedSchoolName)
        }
    }

    @ViewBuilder
    private func suggestionField(
        title: String,
        text: Binding<String>,
        suggestions: [String],
        focusedFieldCase: Field,
        keyboardType: UIKeyboardType = .default,
        onSelect: ((String) -> Void)? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField(title, text: text)
                .keyboardType(keyboardType)
                .textInputAutocapitalization(.words)
                .appFieldStyle()
                .focused($focusedField, equals: focusedFieldCase)

            if focusedField == focusedFieldCase && !suggestions.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(suggestions, id: \.self) { suggestion in
                        Button {
                            text.wrappedValue = suggestion
                            onSelect?(suggestion)
                            focusedField = nil
                        } label: {
                            HStack {
                                Text(suggestion)
                                    .foregroundStyle(AppPalette.ink)
                                Spacer()
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                        }
                        .buttonStyle(.plain)

                        if suggestion != suggestions.last {
                            Divider()
                        }
                    }
                }
                .background(AppPalette.surfaceRaised)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(AppPalette.line, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }

    @ViewBuilder
    private func pathTypeField(
        title: String,
        selection: Binding<AcademicPathType>
    ) -> some View {
        Menu {
            ForEach(AcademicPathType.allCases, id: \.self) { type in
                Button(type.title) {
                    selection.wrappedValue = type
                    focusedField = nil
                }
            }
        } label: {
            HStack {
                Text(selection.wrappedValue.title.isEmpty ? title : selection.wrappedValue.title)
                    .foregroundStyle(AppPalette.ink)
                Spacer()
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .appFieldStyle()
        }
    }

    private func pathType(at index: Int) -> AcademicPathType {
        if index < draftProfile.additionalPathTypes.count {
            return draftProfile.additionalPathTypes[index]
        }

        return .major
    }

    private func setPathType(_ type: AcademicPathType, at index: Int) {
        while draftProfile.additionalPathTypes.count <= index {
            draftProfile.additionalPathTypes.append(.major)
        }

        draftProfile.additionalPathTypes[index] = type
    }

    @ViewBuilder
    private func selectionField(
        title: String,
        text: Binding<String>,
        suggestions: [String],
        onSelect: @escaping (String) -> Void
    ) -> some View {
        Menu {
            ForEach(suggestions, id: \.self) { suggestion in
                Button(suggestion) {
                    text.wrappedValue = suggestion
                    onSelect(suggestion)
                    focusedField = nil
                }
            }
        } label: {
            HStack {
                Text(text.wrappedValue.isEmpty ? title : text.wrappedValue)
                    .foregroundStyle(text.wrappedValue.isEmpty ? .secondary : AppPalette.ink)
                Spacer()
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .appFieldStyle()
        }
    }
}

struct OnboardingView_Previews: PreviewProvider {
    static var previews: some View {
        OnboardingView(session: AppSession())
    }
}
