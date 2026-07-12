import SwiftUI

struct OnboardingView: View {
    private enum Field: Hashable {
        case firstName
        case lastName
        case middleInitial
        case homeCity
        case school
        case homeState
        case preferredCity
        case currentMajor
        case alternateMajor
        case additionalAlternateMajor(Int)
    }

    @ObservedObject var session: AppSession
    @State private var stepIndex: Int
    @State private var draftProfile: StudentProfile
    @State private var heroMessageIndex = 0
    @State private var showsPrimaryAlternatePath: Bool
    @State private var showsSeparatePreferredLocation: Bool
    @State private var homeCityOptions: [String] = []
    @State private var isLoadingHomeCities = false
    @State private var preferredCityOptions: [String] = []
    @State private var isLoadingPreferredCities = false
    @State private var isSubmitting = false
    @FocusState private var focusedField: Field?

    private let homeLocationService = CollegeScorecardLocationService()
    private static let maxAlternatePathCount = 4
    private static let maxAdditionalAlternatePaths = maxAlternatePathCount - 1
    /// School verified at sign-up time, captured once so the "School verified"
    /// badge disappears the instant the user edits to a different school.
    private let signupVerifiedSchool: String

    private let steps = [
        "Identity",
        "Academic",
        "Decision"
    ]

    private let heroMessages = [
        "Clear the path before you compare it.",
        "Better decisions start with the right academic context.",
        "Good planning beats guesswork every time.",
        "Map the options now, not after the deadline.",
        "Build for the next move, not just the next semester.",
        "Career readiness starts with honest inputs."
    ]

    init(session: AppSession) {
        self.session = session
        _stepIndex = State(initialValue: {
            #if DEBUG
            // Screenshot-only hook so each onboarding step (incl. the
            // Academic step's "School verified" badge) can be verified
            // without live tap tooling. Never ships: DEBUG-only, clamped to
            // a valid step, and never changes navigation for a real user
            // (default remains step 0).
            if let raw = UserDefaults.standard.string(forKey: "PathivonDebugOnboardingStep"),
               let requestedStep = Int(raw) {
                return min(max(requestedStep, 0), 2)
            }
            #endif
            return 0
        }())
        var initialProfile = session.profile
        if initialProfile.additionalPaths.count > Self.maxAdditionalAlternatePaths {
            initialProfile.additionalPaths = Array(initialProfile.additionalPaths.prefix(Self.maxAdditionalAlternatePaths))
        }
        if initialProfile.additionalPathTypes.count > initialProfile.additionalPaths.count {
            initialProfile.additionalPathTypes = Array(
                initialProfile.additionalPathTypes.prefix(initialProfile.additionalPaths.count)
            )
        }
        self.signupVerifiedSchool = initialProfile.isSchoolVerified ? initialProfile.school : ""
        _draftProfile = State(initialValue: initialProfile)
        _showsPrimaryAlternatePath = State(
            initialValue: !initialProfile.alternateMajor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        )
        _showsSeparatePreferredLocation = State(
            initialValue: (
                !initialProfile.preferredLocationState.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                !initialProfile.preferredLocationCity.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ) && (
                initialProfile.preferredLocationState != initialProfile.homeState ||
                initialProfile.preferredLocationCity != initialProfile.homeCity
            )
        )
        _homeCityOptions = State(initialValue: [])
    }

    private var currentMajorBinding: Binding<String> {
        Binding(
            get: { draftProfile.currentMajor ?? "" },
            set: { value in
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                draftProfile.currentMajor = trimmed.isEmpty ? nil : value
            }
        )
    }

    private var shouldShowCurrentMajor: Bool {
        draftProfile.requiresCurrentMajor
    }

    private var shouldShowAlternatePathControls: Bool {
        switch draftProfile.academicStartingPoint {
        case .switchingMajor, .addingSecondaryPath:
            return true
        case .declaredMajor, .undecided, .none:
            return false
        }
    }

    private var alternatePathButtonLabel: String {
        switch draftProfile.academicStartingPoint {
        case .switchingMajor:
            return "Add possible new path"
        case .addingSecondaryPath:
            return "Add secondary path"
        default:
            return "Add alternate path"
        }
    }

    private var isEditingForm: Bool {
        focusedField != nil
    }

    /// Display-only stage list — credits the account already created before
    /// onboarding started. `steps`/`stepIndex` (the real navigation state)
    /// are untouched; the real steps keep byte-identical accessibility
    /// labels via the explicit override.
    private var stageChips: [PDSStageChip] {
        [PDSStageChip(label: "Account", state: .done, accessibilityLabelOverride: "Account, completed")] +
            steps.enumerated().map { index, label in
                PDSStageChip(
                    label: label,
                    state: index == stepIndex ? .current : .upcoming,
                    accessibilityLabelOverride: "\(label), step \(index + 1) of \(steps.count)\(index == stepIndex ? ", current" : "")"
                )
            }
    }

    private var canContinueFromCurrentStep: Bool {
        switch stepIndex {
        case 0:
            return !draftProfile.firstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                !draftProfile.lastName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                draftProfile.dateOfBirth != nil
        case 1:
            return !draftProfile.school.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                !draftProfile.standing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                !draftProfile.graduationYear.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                draftProfile.academicStartingPoint != nil &&
                (!draftProfile.requiresCurrentMajor || !draftProfile.currentMajorValue.isEmpty)
        default:
            let hasValidLocation = draftProfile.homeState.caseInsensitiveCompare("Out of country") == .orderedSame
                || !draftProfile.homeCity.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let hasValidPreferredLocation = !showsSeparatePreferredLocation ||
                draftProfile.isOpenToAnywhereInUS ||
                draftProfile.isPreferredLocationOutOfCountry ||
                (
                    !draftProfile.preferredLocationState.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                    !draftProfile.preferredLocationCity.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                )

            return hasValidLocation &&
                !draftProfile.homeState.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                !draftProfile.primaryGoal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                hasValidPreferredLocation
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let compactLayout = geometry.size.height < 760

            ScrollView {
                VStack(alignment: .leading, spacing: compactLayout ? 12 : 16) {
                    VStack(alignment: .leading, spacing: isEditingForm ? 6 : (compactLayout ? 8 : 10)) {
                        SectionEyebrow(text: "Onboarding")
                        Text("Getting Things Set Up")
                            .font(AppTypography.onboardingTitle(compact: compactLayout, isEditing: isEditingForm))
                    ZStack(alignment: .leading) {
                        ForEach(Array(heroMessages.enumerated()), id: \.offset) { index, message in
                            Text(message)
                                .font(compactLayout ? .footnote : .subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(2, reservesSpace: true)
                                .opacity(index == heroMessageIndex ? 1 : 0)
                                .animation(.easeInOut(duration: 0.7), value: heroMessageIndex)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                    PDSStageProgressRow(stages: stageChips, compactPadding: compactLayout)

                    AppSurface {
                        VStack(alignment: .leading, spacing: compactLayout ? 12 : 16) {
                            Text(stepDescription)
                                .font(compactLayout ? .footnote : .subheadline)
                                .foregroundStyle(.secondary)
                            stepContent
                            if let syncStatusMessage = session.syncStatusMessage,
                               syncStatusMessage.localizedCaseInsensitiveContains("failed") {
                                PDSInlineNote(text: syncStatusMessage, tone: .error)
                            }
                        }
                    }

                    HStack(spacing: PDS.Space.md) {
                        Button("Back") {
                            stepIndex = max(0, stepIndex - 1)
                        }
                        .pdsButton(.secondary, fullWidth: false)
                        .disabled(stepIndex == 0)
                        .opacity(stepIndex == 0 ? 0 : 1)
                        .accessibilityHidden(stepIndex == 0)

                        Spacer()

                        if stepIndex < steps.count - 1 {
                            Button("Continue") {
                                let nextStepIndex = min(steps.count - 1, stepIndex + 1)
                                if nextStepIndex == 1 {
                                    focusedField = nil
                                    Task {
                                        await session.refreshMajors(for: draftProfile.school)
                                    }
                                }
                                stepIndex = nextStepIndex
                            }
                            .pdsButton(.primary, fullWidth: false)
                            .disabled(!canContinueFromCurrentStep)
                        } else {
                            Button {
                                focusedField = nil
                                isSubmitting = true
                                Task {
                                    await session.finishOnboarding(with: draftProfile)
                                    isSubmitting = false
                                }
                            } label: {
                                HStack(spacing: PDS.Space.sm) {
                                    if isSubmitting {
                                        PathivonSpinner(size: .small, color: .white)
                                    }
                                    Text(isSubmitting ? "Saving…" : "Open dashboard")
                                }
                            }
                            .pdsButton(.primary, fullWidth: false)
                            .disabled(!canContinueFromCurrentStep || isSubmitting || session.isPersistingProfile)
                        }
                    }
                }
                .padding(.horizontal, PDS.Space.screenH)
                .padding(.top, 18)
                .padding(.bottom, PDS.Space.xl)
                .frame(maxWidth: .infinity, alignment: .top)
            }
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        focusedField = nil
                    }
                }
            }
        }
        .background(AppPalette.paper.ignoresSafeArea())
        .task {
            guard heroMessages.count > 1 else {
                return
            }

            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(4.5))
                guard !Task.isCancelled else {
                    break
                }

                await MainActor.run {
                    withAnimation(.easeInOut(duration: 0.7)) {
                        heroMessageIndex = (heroMessageIndex + 1) % heroMessages.count
                    }
                }
            }
        }
        .task(id: draftProfile.homeState) {
            await loadHomeCitiesIfNeeded(for: draftProfile.homeState)
        }
        .task(id: draftProfile.preferredLocationState) {
            await loadPreferredCitiesIfNeeded(for: draftProfile.preferredLocationState)
        }
    }

    private var stepDescription: String {
        switch stepIndex {
        case 0:
            return "Set up the account details tied to your student identity."
        case 1:
            return "Tell Pathivon where you are academically so recommendations match your real options."
        default:
            return "Tell Pathivon what matters most so it can rank paths the right way."
        }
    }

    @ViewBuilder
    private var stepContent: some View {
        switch stepIndex {
        case 0:
            identityStep
        case 1:
            academicStep
        default:
            decisionStep
        }
    }

    private var identityStep: some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            TextField("First name", text: $draftProfile.firstName)
                .textInputAutocapitalization(.words)
                .pdsField(focus: $focusedField, equals: .firstName)

            TextField("Last name", text: $draftProfile.lastName)
                .textInputAutocapitalization(.words)
                .pdsField(focus: $focusedField, equals: .lastName)

            TextField(
                "Middle initial (optional)",
                text: Binding(
                    get: { draftProfile.middleInitial },
                    set: { draftProfile.middleInitial = String($0.prefix(1)).uppercased() }
                )
            )
            .textInputAutocapitalization(.characters)
            .pdsField(focus: $focusedField, equals: .middleInitial)
        }
    }

    private var academicStep: some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            if draftProfile.isSchoolVerified,
               !signupVerifiedSchool.isEmpty,
               draftProfile.school == signupVerifiedSchool {
                PDSStatusBadge(label: "School verified", tone: .positive)
            }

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
                title: "Expected graduation year",
                text: $draftProfile.graduationYear,
                suggestions: OnboardingOptions.graduationYears,
                onSelect: { value in
                    draftProfile.graduationYear = value
                }
            )

            menuField(
                title: "Where are you starting from academically?",
                currentValue: draftProfile.academicStartingPoint?.title ?? ""
            ) {
                ForEach(AcademicStartingPoint.allCases, id: \.self) { option in
                    Button(option.title) {
                        applyAcademicStartingPoint(option)
                    }
                }
            }

            if shouldShowCurrentMajor {
                if session.majorCoverageState == .loading {
                    HStack(spacing: PDS.Space.sm) {
                        PathivonSpinner(size: .small)
                        Text("Loading majors for \(draftProfile.school)...")
                            .font(PDS.TypeScale.callout)
                            .foregroundStyle(.secondary)
                    }
                }

                suggestionField(
                    title: currentMajorTitle,
                    text: currentMajorBinding,
                    suggestions: filteredSuggestions(
                        query: draftProfile.currentMajorValue,
                        in: session.majorOptions
                    ),
                    focusedFieldCase: .currentMajor
                )

                if let majorCoverageSummary = session.majorCoverageSummary,
                   !draftProfile.school.isEmpty {
                    PDSInlineNote(text: majorCoverageSummary, tone: .info)
                }

                if session.majorCoverageState == .unavailable && !draftProfile.school.isEmpty {
                    PDSInlineNote(text: "You can still type a major manually and continue.", tone: .info)
                }
            } else if draftProfile.academicStartingPoint == .undecided {
                PDSInlineNote(
                    text: "Current major is not required for undecided students. Pathivon will use the rest of your profile to guide discovery.",
                    tone: .info
                )
            }

            if shouldShowAlternatePathControls, showsPrimaryAlternatePath {
                pathTypeField(
                    title: primaryAlternatePathTypeTitle,
                    selection: $draftProfile.alternatePathType
                )

                suggestionField(
                    title: primaryAlternatePathTitle,
                    text: $draftProfile.alternateMajor,
                    suggestions: filteredSuggestions(
                        query: draftProfile.alternateMajor,
                        in: availablePathSuggestions(
                            for: draftProfile.alternatePathType,
                            excluding: [draftProfile.currentMajorValue]
                        )
                    ),
                    focusedFieldCase: .alternateMajor
                )

                Button {
                    draftProfile.alternateMajor = ""
                    draftProfile.alternatePathType = .major
                    draftProfile.additionalPaths = []
                    draftProfile.additionalPathTypes = []
                    showsPrimaryAlternatePath = false
                    focusedField = nil
                } label: {
                    Label("Remove alternate path", systemImage: "minus.circle")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }

            if shouldShowAlternatePathControls, showsPrimaryAlternatePath {
                ForEach(draftProfile.additionalPaths.indices, id: \.self) { index in
                    pathTypeField(
                        title: "Alternate path \(index + 2) type",
                        selection: Binding(
                            get: { additionalPathType(at: index) },
                            set: { updateAdditionalPathType($0, at: index) }
                        )
                    )

                    suggestionField(
                        title: "Alternate path \(index + 2) (optional)",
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
                        focusedFieldCase: .additionalAlternateMajor(index)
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
            }

            if shouldShowAlternatePathControls, showsPrimaryAlternatePath, alternatePathCount < Self.maxAlternatePathCount {
                Button {
                    addAdditionalPath()
                    focusedField = nil
                } label: {
                    Label("Add alternate path", systemImage: "plus.circle")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .foregroundStyle(AppPalette.navy)
            } else if shouldShowAlternatePathControls {
                Button {
                    showsPrimaryAlternatePath = true
                    focusedField = nil
                } label: {
                    Label(alternatePathButtonLabel, systemImage: "plus.circle")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .foregroundStyle(AppPalette.navy)
            }
        }
    }

    private var decisionStep: some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            selectionField(
                title: "Home state",
                text: $draftProfile.homeState,
                suggestions: OnboardingOptions.states,
                onSelect: { value in
                    if draftProfile.homeState != value {
                        draftProfile.homeCity = ""
                    }
                    draftProfile.homeState = value
                    if !showsSeparatePreferredLocation {
                        draftProfile.preferredLocationState = value
                    }
                    focusedField = nil
                    Task {
                        await loadHomeCities(for: value)
                    }
                }
            )

            let isOutOfCountry = draftProfile.homeState.caseInsensitiveCompare("Out of country") == .orderedSame

            if !isOutOfCountry {
                suggestionField(
                    title: "Home city",
                    text: Binding(
                        get: { draftProfile.homeCity },
                        set: { value in
                            draftProfile.homeCity = value
                            if !showsSeparatePreferredLocation {
                                draftProfile.preferredLocationCity = value
                            }
                        }
                    ),
                    suggestions: filteredSuggestions(
                        query: draftProfile.homeCity,
                        in: homeCityOptions
                    ),
                    focusedFieldCase: .homeCity,
                    isDisabled: draftProfile.homeState.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                )

                if draftProfile.homeState.isEmpty {
                    PDSInlineNote(text: "Select a state first so Pathivon can narrow city matches.", tone: .info)
                } else if isLoadingHomeCities {
                    HStack(spacing: PDS.Space.sm) {
                        PathivonSpinner(size: .small)
                        Text("Loading city matches for \(draftProfile.homeState)...")
                            .font(PDS.TypeScale.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if isOutOfCountry {
                PDSInlineNote(text: "Location will be treated as outside the U.S. for matching.", tone: .info)
            }

            selectionField(
                title: "Primary goal",
                text: $draftProfile.primaryGoal,
                suggestions: OnboardingOptions.primaryGoals,
                onSelect: { value in
                    draftProfile.primaryGoal = value
                }
            )

            Button {
                showsSeparatePreferredLocation.toggle()
                focusedField = nil

                if showsSeparatePreferredLocation {
                    if draftProfile.preferredLocationState.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        draftProfile.preferredLocationState = draftProfile.homeState
                        draftProfile.preferredLocationCity = draftProfile.homeCity
                    }
                } else {
                    syncPreferredLocationToHome()
                }
            } label: {
                HStack(spacing: PDS.Space.md) {
                    Image(systemName: showsSeparatePreferredLocation ? "checkmark.square.fill" : "square")
                        .foregroundStyle(showsSeparatePreferredLocation ? AppPalette.navy : .secondary)
                    Text("Set a preferred location different from home")
                        .foregroundStyle(AppPalette.ink)
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showsSeparatePreferredLocation {
                selectionField(
                    title: "Preferred state",
                    text: $draftProfile.preferredLocationState,
                    suggestions: OnboardingOptions.destinationStates,
                    onSelect: { value in
                        if draftProfile.preferredLocationState != value {
                            draftProfile.preferredLocationCity = ""
                        }
                        draftProfile.preferredLocationState = value
                        if draftProfile.isOpenToAnywhereInUS {
                            draftProfile.willingToRelocate = nil
                        }
                        focusedField = nil
                        Task {
                            await loadPreferredCities(for: value)
                        }
                    }
                )

                if !draftProfile.isOpenToAnywhereInUS && !draftProfile.isPreferredLocationOutOfCountry {
                    suggestionField(
                        title: "Preferred city",
                        text: $draftProfile.preferredLocationCity,
                        suggestions: filteredSuggestions(
                            query: draftProfile.preferredLocationCity,
                            in: preferredCityOptions
                        ),
                        focusedFieldCase: .preferredCity,
                        isDisabled: draftProfile.preferredLocationState.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    )

                    if draftProfile.preferredLocationState.isEmpty {
                        PDSInlineNote(text: "Select a preferred state first.", tone: .info)
                    } else if isLoadingPreferredCities {
                        HStack(spacing: PDS.Space.sm) {
                            PathivonSpinner(size: .small)
                            Text("Loading city matches for \(draftProfile.preferredLocationState)...")
                                .font(PDS.TypeScale.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if draftProfile.isOpenToAnywhereInUS {
                    PDSInlineNote(text: "Pathivon will treat your target location as flexible across the U.S.", tone: .info)
                } else if draftProfile.isPreferredLocationOutOfCountry {
                    PDSInlineNote(text: "Pathivon will treat your target location as outside the U.S.", tone: .info)
                } else {
                    menuField(
                        title: "Willing to relocate",
                        currentValue: draftProfile.willingToRelocate?.title ?? ""
                    ) {
                        ForEach(RelocationPreference.allCases, id: \.self) { option in
                            Button(option.title) {
                                draftProfile.willingToRelocate = option
                                focusedField = nil
                            }
                        }
                    }
                }
            }

            menuField(
                title: "Cost sensitivity",
                currentValue: draftProfile.costSensitivity?.title ?? ""
            ) {
                ForEach(CostSensitivity.allCases, id: \.self) { option in
                    Button(option.title) {
                        draftProfile.costSensitivity = option
                        focusedField = nil
                    }
                }
            }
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
        draftProfile.currentMajor = nil
        draftProfile.alternateMajor = ""
        draftProfile.alternatePathType = .major
        draftProfile.additionalPaths = []
        draftProfile.additionalPathTypes = []
        showsPrimaryAlternatePath = false
        focusedField = nil

        Task {
            await session.refreshMajors(for: normalizedSchoolName)
        }
    }

    private var currentMajorTitle: String {
        switch draftProfile.academicStartingPoint {
        case .switchingMajor:
            return "Current major"
        case .addingSecondaryPath:
            return "Current major"
        default:
            return "Current major"
        }
    }

    private var primaryAlternatePathTypeTitle: String {
        switch draftProfile.academicStartingPoint {
        case .addingSecondaryPath:
            return "Secondary path type"
        default:
            return "Path type"
        }
    }

    private var primaryAlternatePathTitle: String {
        switch draftProfile.academicStartingPoint {
        case .switchingMajor:
            return "Possible new major or path (optional)"
        case .addingSecondaryPath:
            return "Secondary path (optional)"
        default:
            return "Alternate path (optional)"
        }
    }

    private func applyAcademicStartingPoint(_ value: AcademicStartingPoint) {
        draftProfile.academicStartingPoint = value
        if !draftProfile.requiresCurrentMajor {
            draftProfile.currentMajor = nil
        }
        if !shouldShowAlternatePathControls {
            draftProfile.alternateMajor = ""
            draftProfile.alternatePathType = .major
            draftProfile.additionalPaths = []
            draftProfile.additionalPathTypes = []
            showsPrimaryAlternatePath = false
        } else if value == .addingSecondaryPath && draftProfile.alternateMajor.isEmpty {
            draftProfile.alternatePathType = .minor
        }
        focusedField = nil
    }

    private var alternatePathCount: Int {
        (showsPrimaryAlternatePath ? 1 : 0) + draftProfile.additionalPaths.count
    }

    private func additionalPath(at index: Int) -> String {
        guard draftProfile.additionalPaths.indices.contains(index) else {
            return ""
        }
        return draftProfile.additionalPaths[index]
    }

    private func additionalPathType(at index: Int) -> AcademicPathType {
        guard draftProfile.additionalPathTypes.indices.contains(index) else {
            return .major
        }
        return draftProfile.additionalPathTypes[index]
    }

    private func updateAdditionalPath(_ value: String, at index: Int) {
        guard draftProfile.additionalPaths.indices.contains(index) else {
            return
        }
        draftProfile.additionalPaths[index] = value
    }

    private func updateAdditionalPathType(_ value: AcademicPathType, at index: Int) {
        while draftProfile.additionalPathTypes.count <= index {
            draftProfile.additionalPathTypes.append(.major)
        }
        draftProfile.additionalPathTypes[index] = value
    }

    private func addAdditionalPath() {
        guard alternatePathCount < Self.maxAlternatePathCount else {
            return
        }
        draftProfile.additionalPaths.append("")
        draftProfile.additionalPathTypes.append(.major)
    }

    private func removeAdditionalPath(at index: Int) {
        guard draftProfile.additionalPaths.indices.contains(index) else {
            return
        }
        draftProfile.additionalPaths.remove(at: index)
        if draftProfile.additionalPathTypes.indices.contains(index) {
            draftProfile.additionalPathTypes.remove(at: index)
        }
    }

    private func alternatePathExclusions(upTo index: Int) -> [String] {
        [draftProfile.currentMajorValue, draftProfile.alternateMajor] +
            Array(draftProfile.additionalPaths.prefix(index))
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

    private func loadPreferredCitiesIfNeeded(for stateName: String) async {
        let trimmedState = stateName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedState.isEmpty else {
            preferredCityOptions = []
            return
        }

        if trimmedState.caseInsensitiveCompare("Open to anywhere in the U.S.") == .orderedSame ||
            trimmedState.caseInsensitiveCompare("Out of country") == .orderedSame {
            preferredCityOptions = []
            return
        }

        if !preferredCityOptions.isEmpty {
            return
        }

        await loadPreferredCities(for: trimmedState)
    }

    private func loadPreferredCities(for stateName: String) async {
        let trimmedState = stateName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedState.isEmpty else {
            preferredCityOptions = []
            return
        }

        if trimmedState.caseInsensitiveCompare("Open to anywhere in the U.S.") == .orderedSame ||
            trimmedState.caseInsensitiveCompare("Out of country") == .orderedSame {
            preferredCityOptions = []
            return
        }

        isLoadingPreferredCities = true
        defer { isLoadingPreferredCities = false }

        do {
            preferredCityOptions = try await homeLocationService.fetchCities(forState: trimmedState)
        } catch {
            preferredCityOptions = []
        }
    }

    private func syncPreferredLocationToHome() {
        draftProfile.preferredLocationState = draftProfile.homeState
        draftProfile.preferredLocationCity = draftProfile.homeCity
        preferredCityOptions = []
    }

    @ViewBuilder
    private func suggestionField(
        title: String,
        text: Binding<String>,
        suggestions: [String],
        focusedFieldCase: Field,
        isDisabled: Bool = false,
        keyboardType: UIKeyboardType = .default,
        onSelect: ((String) -> Void)? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: PDS.Space.sm) {
            TextField(title, text: text)
                .keyboardType(keyboardType)
                .textInputAutocapitalization(.words)
                .pdsField(focus: $focusedField, equals: focusedFieldCase)
                .disabled(isDisabled)
                .opacity(isDisabled ? 0.55 : 1)

            if !isDisabled && focusedField == focusedFieldCase && !suggestions.isEmpty {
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
                .frame(maxHeight: 220)
                .background(AppPalette.surfaceRaised)
                .overlay(
                    RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous)
                        .stroke(AppPalette.line, lineWidth: PDS.Border.hairline)
                )
                .clipShape(RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous))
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
            .frame(maxWidth: .infinity, alignment: .leading)
            .pdsField()
            .contentShape(Rectangle())
        }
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
            .frame(maxWidth: .infinity, alignment: .leading)
            .pdsField()
            .contentShape(Rectangle())
        }
    }

    @ViewBuilder
    private func menuField<MenuContent: View>(
        title: String,
        currentValue: String,
        @ViewBuilder content: () -> MenuContent
    ) -> some View {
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
            .frame(maxWidth: .infinity, alignment: .leading)
            .pdsField()
            .contentShape(Rectangle())
        }
    }
}

struct OnboardingView_Previews: PreviewProvider {
    static var previews: some View {
        OnboardingView(session: AppSession())
    }
}

// MARK: - Base account completion (onboarding remodel P1)
//
// Safety-net surface for an authenticated session whose base account is
// incomplete (username + birthday). The primary collection happens on the
// signup form (LoginView); this view exists so RootView never dead-ends and
// never falls back into the retired OnboardingView/AccountSetupView funnel.
// Birthday is compliance-only (age gate 13+, founder decision D1); under-13
// gets a neutral, non-shaming ineligibility screen.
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

    init(session: AppSession) {
        self.session = session
        _username = State(initialValue: session.profile.username)
        _dateOfBirth = State(initialValue: session.profile.dateOfBirth ?? Self.defaultBirthDate)
        _hasChosenBirthday = State(initialValue: session.profile.dateOfBirth != nil)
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
