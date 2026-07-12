import PhotosUI
import SwiftUI

// Account details editor, extracted verbatim from ProfileView.swift
// (2026-07-02 structure pass, blueprint §3.11).
//
// Onboarding remodel (P5): the profile-photo picker and display-name edit now
// live here (relocated from the retired AccountSetupView), so the base account
// stays minimal at signup and these become dashboard edits. The PhotosPicker +
// PDSAvatar + selectedPhotoItem data path is behavior-identical to the one that
// used to run in AccountSetupView.

struct AccountEditorView: View {
    private enum Field: Hashable {
        case school
        case homeCity
        case currentMajor
        case alternateMajor
        case additionalAlternateMajor(Int)
    }

    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: AppSession
    @State private var draft: StudentProfile
    @State private var homeCityOptions: [String]
    @State private var isLoadingHomeCities = false
    @State private var attemptedExit = false
    @State private var moderationMessage: String?
    @State private var selectedPhotoItem: PhotosPickerItem?
    @FocusState private var focusedField: Field?
    let onSave: (StudentProfile) -> Void
    private let homeLocationService: HomeLocationServicing
    private static let maxAlternatePathCount = 4
    private static let maxAdditionalAlternatePaths = maxAlternatePathCount - 1

    init(
        session: AppSession,
        profile: StudentProfile,
        homeLocationService: HomeLocationServicing = CollegeScorecardLocationService(),
        onSave: @escaping (StudentProfile) -> Void
    ) {
        self.session = session
        var cappedProfile = profile
        if cappedProfile.additionalPaths.count > Self.maxAdditionalAlternatePaths {
            cappedProfile.additionalPaths = Array(cappedProfile.additionalPaths.prefix(Self.maxAdditionalAlternatePaths))
        }
        if cappedProfile.additionalPathTypes.count > cappedProfile.additionalPaths.count {
            cappedProfile.additionalPathTypes = Array(cappedProfile.additionalPathTypes.prefix(cappedProfile.additionalPaths.count))
        }
        _draft = State(initialValue: cappedProfile)
        _homeCityOptions = State(initialValue: [])
        self.homeLocationService = homeLocationService
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        if !canExitEditor {
                            Text("Fill every required field before leaving account details.")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.orange)

                            Text("Required fields include account basics, school context, and recommendation inputs.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        if let moderationMessage {
                            Text(moderationMessage)
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }

                    profilePhotoPicker

                    editorSection(
                        eyebrow: "Account",
                        title: "Identity",
                        fields: {
                            editorField("Preferred name", text: $draft.preferredName)
                            editorField(
                                "Username",
                                text: $draft.username,
                                capitalization: .never,
                                disableAutocorrection: true
                            )
                            editorField("First name", text: $draft.firstName)
                            editorField("Last name", text: $draft.lastName)
                            editorField(
                                "Middle initial",
                                text: Binding(
                                    get: { draft.middleInitial },
                                    set: { draft.middleInitial = String($0.prefix(1)).uppercased() }
                                )
                            )
                        }
                    )

                    editorSection(
                        eyebrow: "Personal",
                        title: "Personal details",
                        fields: {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Date of birth")
                                    .font(AppTypography.label)
                                    .foregroundStyle(.secondary)

                                DatePicker(
                                    "",
                                    selection: Binding(
                                        get: { draft.dateOfBirth ?? .now },
                                        set: { draft.dateOfBirth = $0 }
                                    ),
                                    displayedComponents: .date
                                )
                                .datePickerStyle(.compact)
                                .labelsHidden()
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .background(AppPalette.surfaceRaised)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(AppPalette.line, lineWidth: 1)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }

                            editorField(
                                "School email",
                                text: $draft.schoolEmail,
                                capitalization: .never,
                                keyboard: .emailAddress,
                                disableAutocorrection: true
                            )
                            editorSelectionField(
                                "Home state",
                                text: $draft.homeState,
                                suggestions: OnboardingOptions.states,
                                onSelect: { value in
                                    if draft.homeState != value {
                                        draft.homeCity = ""
                                        homeCityOptions = []
                                    }
                                    draft.homeState = value
                                    focusedField = nil
                                    Task {
                                        await loadHomeCities(for: value)
                                    }
                                }
                            )
                            editorSuggestionField(
                                "Home city",
                                text: $draft.homeCity,
                                suggestions: filteredSuggestions(
                                    query: draft.homeCity,
                                    in: homeCityOptions
                                ),
                                focusedCase: .homeCity,
                                isDisabled: homeCityFieldDisabled
                            )

                            if homeCityFieldDisabled {
                                Text("Select a home state first.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else if isLoadingHomeCities {
                                HStack(spacing: 10) {
                                    PathivonSpinner(size: .small)
                                    Text("Loading city matches for \(draft.homeState)...")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    )

                    editorSection(
                        eyebrow: "Recommendation",
                        title: "Recommendation inputs",
                        fields: {
                            editorSuggestionField(
                                "School",
                                text: $draft.school,
                                suggestions: filteredSuggestions(
                                    query: draft.school,
                                    in: session.schoolOptions
                                ),
                                focusedCase: .school,
                                onSelect: { value in
                                    handleSchoolSelection(value)
                                }
                            )
                            editorSelectionField(
                                "Current year in school",
                                text: $draft.standing,
                                suggestions: OnboardingOptions.schoolYears
                            )
                            editorSelectionField(
                                "Expected graduation year",
                                text: $draft.graduationYear,
                                suggestions: OnboardingOptions.graduationYears
                            )
                            editorMenuField(
                                "Academic starting point",
                                currentValue: draft.academicStartingPoint?.title ?? ""
                            ) {
                                ForEach(AcademicStartingPoint.allCases, id: \.self) { option in
                                    Button(option.title) {
                                        draft.academicStartingPoint = option
                                        if !draft.requiresCurrentMajor {
                                            draft.currentMajor = nil
                                        }
                                    }
                                }
                            }
                            editorSuggestionField(
                                "Current major",
                                text: Binding(
                                    get: { draft.currentMajor ?? "" },
                                    set: { draft.currentMajor = $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
                                ),
                                suggestions: filteredSuggestions(
                                    query: draft.currentMajorValue,
                                    in: session.majorOptions
                                ),
                                focusedCase: .currentMajor
                            )
                            editorMenuField(
                                "Alternate path type",
                                currentValue: draft.alternatePathType.title
                            ) {
                                ForEach(AcademicPathType.allCases, id: \.self) { type in
                                    Button(type.title) {
                                        draft.alternatePathType = type
                                    }
                                }
                            }
                            editorSuggestionField(
                                "Alternate path",
                                text: $draft.alternateMajor,
                                suggestions: filteredSuggestions(
                                    query: draft.alternateMajor,
                                    in: availablePathSuggestions(
                                        for: draft.alternatePathType,
                                        excluding: [draft.currentMajorValue]
                                    )
                                ),
                                focusedCase: .alternateMajor
                            )
                            ForEach(draft.additionalPaths.indices, id: \.self) { index in
                                editorMenuField(
                                    "Alternate path \(index + 2) type",
                                    currentValue: additionalPathType(at: index).title
                                ) {
                                    ForEach(AcademicPathType.allCases, id: \.self) { type in
                                        Button(type.title) {
                                            updateAdditionalPathType(type, at: index)
                                        }
                                    }
                                }

                                editorSuggestionField(
                                    "Alternate path \(index + 2)",
                                    text: Binding(
                                        get: { additionalPath(at: index) },
                                        set: { updateAdditionalPath($0, at: index) }
                                    ),
                                    suggestions: filteredSuggestions(
                                        query: additionalPath(at: index),
                                        in: availablePathSuggestions(
                                            for: additionalPathType(at: index),
                                            excluding: alternatePathExclusions(upTo: index)
                                        )
                                    ),
                                    focusedCase: .additionalAlternateMajor(index)
                                )

                                Button {
                                    removeAdditionalPath(at: index)
                                    focusedField = nil
                                } label: {
                                    Label("Remove alternate path \(index + 2)", systemImage: "minus.circle")
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(.secondary)
                            }

                            if alternatePathCount < Self.maxAlternatePathCount {
                                Button {
                                    addAdditionalPath()
                                    focusedField = nil
                                } label: {
                                    Label("Add alternate path", systemImage: "plus.circle")
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(AppPalette.navy)
                            }
                            editorSelectionField(
                                "Primary goal",
                                text: $draft.primaryGoal,
                                suggestions: OnboardingOptions.primaryGoals
                            )
                            editorSelectionField(
                                "Preferred state",
                                text: $draft.preferredLocationState,
                                suggestions: OnboardingOptions.destinationStates
                            )
                            editorField("Preferred city", text: $draft.preferredLocationCity)
                        }
                    )
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 36)
            }
            .navigationBarBackButtonHidden()
            .enablesInteractivePopGesture()
            .directoryBackButton(color: AppPalette.ink) {
                focusedField = nil
                dismiss()
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        focusedField = nil
                        attemptedExit = true
                        moderationMessage = nil
                        if let blockedField = blockedFieldName {
                            moderationMessage = "Remove inappropriate language from the \(blockedField) before saving."
                            return
                        }
                        guard canExitEditor else {
                            return
                        }
                        onSave(draft)
                        dismiss()
                    }
                    .foregroundStyle(AppPalette.navy)
                }
            }
            .screenBackground()
        }
        .interactiveDismissDisabled(true)
        .task(id: draft.school) {
            let trimmedSchool = draft.school.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedSchool.isEmpty {
                await session.refreshMajors(for: trimmedSchool)
            }
        }
        .task(id: draft.homeState) {
            await loadHomeCitiesIfNeeded(for: draft.homeState)
        }
        .task(id: selectedPhotoItem) {
            guard let selectedPhotoItem else { return }
            if let data = try? await selectedPhotoItem.loadTransferable(type: Data.self) {
                draft.avatarImageData = data
            }
        }
    }

    /// Onboarding remodel (P5): relocated profile-photo picker (was in
    /// AccountSetupView). Behavior-identical PhotosPicker → PDSAvatar data path.
    private var profilePhotoPicker: some View {
        HStack {
            Spacer()
            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                VStack(spacing: PDS.Space.sm + 2) {
                    PDSAvatar(
                        imageData: draft.avatarImageData,
                        initials: PDSAvatar.initials(from: draft.displayName.isEmpty ? draft.username : draft.displayName),
                        size: .huge,
                        showsBorder: true
                    )

                    Text(draft.avatarImageData != nil ? "Change profile photo" : "Add profile photo")
                        .font(PDS.TypeScale.label)
                        .foregroundStyle(AppPalette.navy)
                }
            }
            Spacer()
        }
    }

    private var canExitEditor: Bool {
        // Simulator remodel (S2): the heavy Path Finder profile predicate retired
        // with the run-based model. The account editor gates on the account basics
        // it actually owns; the decision inputs move to the My Path interview (S3).
        draft.hasCompletedAccountSetup
    }

    private var blockedFieldName: String? {
        AccountModeration.firstBlockedField(
            username: draft.username,
            preferredName: draft.preferredName,
            firstName: draft.firstName,
            lastName: draft.lastName,
            middleInitial: draft.middleInitial
        )
    }

    @ViewBuilder
    private func editorSection<Fields: View>(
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
    private func editorField(
        _ title: String,
        text: Binding<String>,
        capitalization: TextInputAutocapitalization = .words,
        keyboard: UIKeyboardType = .default,
        disableAutocorrection: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(AppTypography.label)
                .foregroundStyle(.secondary)

            TextField(title, text: text)
                .textInputAutocapitalization(capitalization)
                .keyboardType(keyboard)
                .autocorrectionDisabled(disableAutocorrection)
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
    private func editorSelectionField(
        _ title: String,
        text: Binding<String>,
        suggestions: [String],
        onSelect: ((String) -> Void)? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(AppTypography.label)
                .foregroundStyle(.secondary)

            Menu {
                ForEach(suggestions, id: \.self) { suggestion in
                    Button(suggestion) {
                        text.wrappedValue = suggestion
                        onSelect?(suggestion)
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
    private func editorMenuField<MenuContent: View>(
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
    private func editorSuggestionField(
        _ title: String,
        text: Binding<String>,
        suggestions: [String],
        focusedCase: Field,
        isDisabled: Bool = false,
        onSelect: ((String) -> Void)? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(AppTypography.label)
                .foregroundStyle(.secondary)

            TextField(title, text: text)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .disabled(isDisabled)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(AppPalette.surfaceRaised)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(AppPalette.line, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .foregroundStyle(AppPalette.ink)
                .focused($focusedField, equals: focusedCase)
                .opacity(isDisabled ? 0.55 : 1)

            if !isDisabled && focusedField == focusedCase && !suggestions.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(suggestions, id: \.self) { suggestion in
                            Button {
                                onSelect?(suggestion)
                                if onSelect == nil {
                                    text.wrappedValue = suggestion
                                }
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
                .frame(maxHeight: 220)
                .background(AppPalette.surfaceRaised)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }

    private func filteredSuggestions(query: String, in values: [String]) -> [String] {
        SuggestionMatcher.filteredSuggestions(query: query, in: values)
    }

    private func handleSchoolSelection(_ schoolName: String) {
        let normalizedSchoolName = SchoolDirectory.normalizedSchoolName(schoolName)
        guard normalizedSchoolName != draft.school else {
            return
        }

        draft.school = normalizedSchoolName
        draft.verifiedSchoolName = normalizedSchoolName
        draft.currentMajor = nil
        draft.alternateMajor = ""
        focusedField = nil

        Task {
            await session.refreshMajors(for: normalizedSchoolName)
        }
    }

    private var alternatePathCount: Int {
        (draft.alternateMajor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0 : 1) +
            draft.additionalPaths.count
    }

    private func additionalPath(at index: Int) -> String {
        guard draft.additionalPaths.indices.contains(index) else {
            return ""
        }
        return draft.additionalPaths[index]
    }

    private func additionalPathType(at index: Int) -> AcademicPathType {
        guard draft.additionalPathTypes.indices.contains(index) else {
            return .major
        }
        return draft.additionalPathTypes[index]
    }

    private func updateAdditionalPath(_ value: String, at index: Int) {
        guard draft.additionalPaths.indices.contains(index) else {
            return
        }
        draft.additionalPaths[index] = value
    }

    private func updateAdditionalPathType(_ value: AcademicPathType, at index: Int) {
        while draft.additionalPathTypes.count <= index {
            draft.additionalPathTypes.append(.major)
        }
        draft.additionalPathTypes[index] = value
    }

    private func addAdditionalPath() {
        guard alternatePathCount < Self.maxAlternatePathCount else {
            return
        }
        draft.additionalPaths.append("")
        draft.additionalPathTypes.append(.major)
    }

    private func removeAdditionalPath(at index: Int) {
        guard draft.additionalPaths.indices.contains(index) else {
            return
        }
        draft.additionalPaths.remove(at: index)
        if draft.additionalPathTypes.indices.contains(index) {
            draft.additionalPathTypes.remove(at: index)
        }
    }

    private func alternatePathExclusions(upTo index: Int) -> [String] {
        [draft.currentMajorValue, draft.alternateMajor] +
            Array(draft.additionalPaths.prefix(index))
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

    private var homeCityFieldDisabled: Bool {
        let trimmedState = draft.homeState.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedState.isEmpty || trimmedState.caseInsensitiveCompare("Out of country") == .orderedSame
    }

    private func loadHomeCitiesIfNeeded(for stateName: String) async {
        let trimmedState = stateName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedState.isEmpty else {
            homeCityOptions = []
            return
        }

        if trimmedState.caseInsensitiveCompare("Out of country") == .orderedSame {
            homeCityOptions = []
            return
        }

        if !homeCityOptions.isEmpty {
            return
        }

        await loadHomeCities(for: trimmedState)
    }

    private func loadHomeCities(for stateName: String) async {
        let trimmedState = stateName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedState.isEmpty else {
            homeCityOptions = []
            return
        }

        if trimmedState.caseInsensitiveCompare("Out of country") == .orderedSame {
            homeCityOptions = []
            return
        }

        isLoadingHomeCities = true
        defer { isLoadingHomeCities = false }

        do {
            homeCityOptions = try await homeLocationService.fetchCities(forState: trimmedState)
        } catch {
            homeCityOptions = []
        }
    }
}
