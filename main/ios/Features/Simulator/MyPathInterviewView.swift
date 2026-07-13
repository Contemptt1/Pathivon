import SwiftUI

// MARK: - My Path guided interview (simulator remodel S3, plan §5 arc a→h)
//
// The product's front door: a calm, premium, step-by-step intake — one focused
// question per screen, structured controls only, no back-editing (the flow asks
// clarifying follow-ups instead). Opens on a plain-language disclosure, ends on
// a summary recap → reveal. Every answer persists immediately (resume, §9).

struct MyPathInterviewView: View {
    @ObservedObject var viewModel: MyPathInterviewViewModel
    @ObservedObject var session: AppSession
    /// Called from the reveal's "Go to my path" — dismisses the interview cover
    /// so the (now `active`) Simulator tab shows the persistent read.
    var onFinished: () -> Void = {}

    var body: some View {
        Group {
            switch viewModel.stage {
            case .disclosure:
                MyPathDisclosureView(
                    onContinue: { viewModel.beginFromDisclosure() },
                    onClose: { viewModel.showAbandonConfirm = true }
                )
            case .question:
                if let question = viewModel.currentQuestion {
                    MyPathQuestionView(viewModel: viewModel, question: question)
                        .id(question.id)
                } else {
                    MyPathComputingView(message: "Preparing your questions…")
                }
            case .summary:
                MyPathSummaryView(viewModel: viewModel)
            case .computing:
                MyPathComputingView(message: "Reading your path…")
            case .reveal:
                if let read = viewModel.read {
                    MyPathReadResultView(
                        read: read,
                        firstName: viewModel.firstName,
                        anchorType: session.myPath.anchor?.type ?? .major,
                        isReveal: true,
                        onDone: onFinished
                    )
                } else {
                    MyPathComputingView(message: "Reading your path…")
                }
            }
        }
        .confirmationDialog(
            "Leave the interview?",
            isPresented: $viewModel.showAbandonConfirm,
            titleVisibility: .visible
        ) {
            Button("Save & leave", role: .cancel) { }
            Button("Discard and leave", role: .destructive) { viewModel.abandon() }
        } message: {
            Text("Your progress is saved automatically — you can pick up right where you left off. Discarding clears what you've answered so far.")
        }
    }
}

// MARK: - Disclosure (plain language, one screen; plan §5)

struct MyPathDisclosureView: View {
    let onContinue: () -> Void
    var onClose: (() -> Void)? = nil

    private let points: [(String, String, String)] = [
        ("lock.shield", "Saved to your account", "Your answers personalize Pathivon and sync so your path is there across devices."),
        ("trash", "Deletable with your account", "Remove your account and this goes with it. Sensitive questions are always skippable."),
        ("hand.raised", "Never sold", "Your answers are never sold or handed to advertisers. This is yours.")
    ]

    var body: some View {
        VStack(spacing: 0) {
            if let onClose {
                HStack {
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(.secondary).padding(10)
                    }
                    .accessibilityLabel("Close")
                }
                .padding(.horizontal, PDS.Space.sm)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                    VStack(alignment: .leading, spacing: PDS.Space.md) {
                        PathivonLogoMark(size: 40)
                            .accessibilityHidden(true)
                        Text("Let's build your path")
                            .font(PDS.TypeScale.display)
                            .foregroundStyle(AppPalette.ink)
                        Text("A short, guided read — about 10 minutes. There are no wrong answers, and you can stop and come back anytime.")
                            .font(PDS.TypeScale.body)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(spacing: PDS.Space.md) {
                        ForEach(points, id: \.0) { point in
                            HStack(alignment: .top, spacing: PDS.Space.md) {
                                Image(systemName: point.0)
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(AppPalette.navy)
                                    .frame(width: 26)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(point.1).font(PDS.TypeScale.bodyStrong).foregroundStyle(AppPalette.ink)
                                    Text(point.2).font(PDS.TypeScale.callout).foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                            }
                        }
                    }
                }
                .padding(.horizontal, PDS.Space.screenH)
                .padding(.top, PDS.Space.xl)
                .padding(.bottom, PDS.Space.xxxl)
            }

            VStack(spacing: 0) {
                Button(action: onContinue) { Text("Get started") }
                    .pdsButton(.primary)
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.vertical, PDS.Space.lg)
        }
        .screenBackground()
    }
}

// MARK: - Compute beat

struct MyPathComputingView: View {
    var message: String = "Reading your path…"

    var body: some View {
        VStack(spacing: PDS.Space.xl) {
            Spacer()
            PathivonSpinner(diameter: 72)
            Text(message)
                .font(PDS.TypeScale.body)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .screenBackground()
    }
}

// MARK: - Summary recap (plan §5·h)

struct MyPathSummaryView: View {
    @ObservedObject var viewModel: MyPathInterviewViewModel

    var body: some View {
        VStack(spacing: 0) {
            MyPathProgressHeader(progress: 1.0)
                .padding(.horizontal, PDS.Space.screenH)
                .padding(.top, PDS.Space.sm)
                .padding(.bottom, PDS.Space.lg)

            ScrollView {
                VStack(alignment: .leading, spacing: PDS.Space.xl) {
                    VStack(alignment: .leading, spacing: PDS.Space.sm) {
                        Text(viewModel.firstName.isEmpty ? "Here's what we learned" : "Here's what we learned, \(viewModel.firstName)")
                            .font(PDS.TypeScale.screenTitle)
                            .foregroundStyle(AppPalette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("A quick recap before your read. Everything here shaped the math.")
                            .font(PDS.TypeScale.callout)
                            .foregroundStyle(.secondary)
                    }

                    PDSCard {
                        VStack(alignment: .leading, spacing: PDS.Space.md) {
                            ForEach(recapRows, id: \.0) { row in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(row.0.uppercased())
                                        .font(PDS.TypeScale.label)
                                        .tracking(PDS.TypeScale.eyebrowTracking)
                                        .foregroundStyle(.secondary)
                                    Text(row.1)
                                        .font(PDS.TypeScale.body)
                                        .foregroundStyle(AppPalette.ink)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, PDS.Space.screenH)
                .padding(.bottom, PDS.Space.xxxl)
            }

            VStack {
                Button(action: { viewModel.proceedToReveal() }) { Text("See my read") }
                    .pdsButton(.primary)
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.vertical, PDS.Space.lg)
        }
        .screenBackground()
    }

    private var recapRows: [(String, String)] {
        let s = viewModel.session
        var rows: [(String, String)] = []
        if !s.anchorLabel.isEmpty { rows.append(("Your path", s.anchorLabel)) }
        if let primary = s.interview.primaryGoal { rows.append(("Top priority", primary.title)) }
        if !s.interview.goalSelections.isEmpty {
            rows.append(("What it should create", s.interview.goalSelections.map(\.title).joined(separator: ", ")))
        }
        if !s.interview.strengthSelections.isEmpty {
            rows.append(("Strengths captured", "\(s.interview.strengthSelections.count) selected"))
        }
        if !s.interview.resilienceSelections.isEmpty {
            rows.append(("Resilience captured", "\(s.interview.resilienceSelections.count) selected"))
        }
        if let cost = s.interview.constraints.costSensitivity {
            rows.append(("Cost sensitivity", cost.title))
        }
        return rows
    }
}

// MARK: - One question, one screen (composes the structured controls)

struct MyPathQuestionView: View {
    @ObservedObject var viewModel: MyPathInterviewViewModel
    let question: MyPathQuestionTemplate

    @State private var textValue = ""
    @State private var singleSelection: String?
    @State private var multiSelection: [String] = []
    @State private var scaleValue: Int?
    @State private var customReason = ""
    @State private var primaryGoal: String?

    var body: some View {
        MyPathQuestionScaffold(
            progress: viewModel.progress,
            prompt: personalize(question.prompt),
            subtitle: question.subtitle,
            canContinue: canContinue,
            isSkippable: question.skippable,
            onAbandon: { viewModel.showAbandonConfirm = true },
            onContinue: commitAndAdvance,
            onSkip: { viewModel.skipCurrent() }
        ) {
            control
        }
        .onAppear(perform: seed)
    }

    // MARK: Control switch

    @ViewBuilder private var control: some View {
        switch question.kind {
        case "text":
            TextField("Your first name", text: $textValue)
                .textInputAutocapitalization(.words)
                .pdsField()
        case "schoolAutocomplete":
            MyPathAutocompleteField(
                placeholder: "Search for your school",
                options: OnboardingOptions.schools,
                text: $textValue,
                onSelect: { textValue = $0 }
            )
        case "majorAutocomplete":
            MyPathAutocompleteField(
                placeholder: "Search majors and paths",
                options: OnboardingOptions.majors,
                text: $textValue,
                onSelect: { textValue = $0 }
            )
        case "scale":
            if let scale = question.scale {
                MyPathScaleControl(config: scale, value: $scaleValue)
            }
        case "singleChoice":
            singleChoiceList
        case "multiChoice":
            multiChoiceList
        default:
            EmptyView()
        }
    }

    private var singleChoiceList: some View {
        VStack(spacing: PDS.Space.sm) {
            ForEach(singleOptions, id: \.value) { option in
                MyPathSelectableRow(
                    label: option.label,
                    isSelected: singleSelection == option.value,
                    isMulti: false,
                    action: { singleSelection = option.value }
                )
            }
        }
    }

    @ViewBuilder private var multiChoiceList: some View {
        VStack(spacing: PDS.Space.sm) {
            ForEach(multiOptions, id: \.value) { option in
                let isSelected = multiSelection.contains(option.value)
                MyPathSelectableRow(
                    label: option.label,
                    isSelected: isSelected,
                    isMulti: true,
                    action: { toggleMulti(option.value) },
                    trailing: {
                        if question.marksPrimary == true, isSelected {
                            Button {
                                primaryGoal = option.value
                            } label: {
                                Image(systemName: primaryGoal == option.value ? "star.fill" : "star")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(primaryGoal == option.value ? AppPalette.navy : Color.secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(primaryGoal == option.value ? "Top priority" : "Mark as top priority")
                        }
                    }
                )
            }

            if question.allowsCustomText == true {
                TextField("Add your own reason (optional)", text: $customReason)
                    .pdsField()
            }

            if question.marksPrimary == true, !multiSelection.isEmpty {
                PDSInlineNote(text: "Tap the star on your single most important one.", tone: .info)
            }
        }
    }

    private func toggleMulti(_ value: String) {
        if let index = multiSelection.firstIndex(of: value) {
            multiSelection.remove(at: index)
            if primaryGoal == value { primaryGoal = multiSelection.first }
        } else {
            let cap = question.maxSelections ?? Int.max
            guard multiSelection.count < cap else { return }
            multiSelection.append(value)
            if question.marksPrimary == true, primaryGoal == nil { primaryGoal = value }
        }
    }

    // MARK: Options resolution

    private struct Option { let value: String; let label: String }

    private var singleOptions: [Option] {
        switch question.optionSource {
        case "standing": return OnboardingOptions.schoolYears.map { Option(value: $0, label: $0) }
        case "startingPoint": return AcademicStartingPoint.allCases.map { Option(value: $0.rawValue, label: $0.title) }
        case "cost": return CostSensitivity.allCases.map { Option(value: $0.rawValue, label: costLabel($0)) }
        case "relocation": return RelocationPreference.allCases.map { Option(value: $0.rawValue, label: relocationLabel($0)) }
        case "states": return OnboardingOptions.states.map { Option(value: $0, label: $0) }
        case "gradYears": return OnboardingOptions.graduationYears.map { Option(value: $0, label: $0) }
        default: return []
        }
    }

    private var multiOptions: [Option] {
        switch question.optionSource {
        case "reasons": return viewModel.reasonOptions().map { Option(value: $0.label, label: $0.label) }
        case "goals": return PathGoal.allCases.map { Option(value: $0.rawValue, label: $0.title) }
        case "strengthSet": return viewModel.strengthOptions().map { Option(value: $0.id, label: $0.label) }
        case "resilienceSet": return viewModel.resilienceOptions().map { Option(value: $0.id, label: $0.label) }
        case "timeWork": return viewModel.timeWorkOptions().map { Option(value: $0.id, label: $0.label) }
        default: return []
        }
    }

    private func costLabel(_ c: CostSensitivity) -> String {
        switch c {
        case .low: return "Not much — I have flexibility"
        case .medium: return "Somewhat — it's a real factor"
        case .high: return "A lot — cost drives the decision"
        }
    }

    private func relocationLabel(_ r: RelocationPreference) -> String {
        switch r {
        case .yes: return "Yes, I'd relocate for the right fit"
        case .maybe: return "Maybe, depending on where"
        case .no: return "No, I want to stay put"
        }
    }

    // MARK: canContinue

    private var canContinue: Bool {
        switch question.kind {
        case "text", "schoolAutocomplete", "majorAutocomplete":
            return !textValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case "scale":
            return scaleValue != nil
        case "singleChoice":
            return question.skippable || singleSelection != nil
        case "multiChoice":
            let min = question.minSelections ?? 0
            return question.skippable || multiSelection.count >= max(1, min) || min == 0
        default:
            return true
        }
    }

    // MARK: Seed + commit

    private func seed() {
        let s = viewModel.session
        switch question.answerKey {
        case "firstName": textValue = s.firstName
        case "school": textValue = s.school
        case "currentMajor": textValue = s.currentMajor
        case "alternate": textValue = s.alternateMajor
        case "standing": singleSelection = s.standing.isEmpty ? nil : s.standing
        case "startingPoint": singleSelection = s.startingPoint?.rawValue
        case "confidence": scaleValue = s.interview.confidence
        case "cost": singleSelection = s.interview.constraints.costSensitivity?.rawValue
        case "relocation": singleSelection = s.interview.constraints.willingToRelocate?.rawValue
        case "gradYear": singleSelection = s.gradYear.isEmpty ? nil : s.gradYear
        case "preferredLocation": singleSelection = s.interview.constraints.preferredLocationState
        case "reasons":
            multiSelection = s.interview.reasonSelections
            customReason = s.interview.customReason ?? ""
        case "goals":
            multiSelection = s.interview.goalSelections.map(\.rawValue)
            primaryGoal = s.interview.primaryGoal?.rawValue
        case "timeWork":
            var ids: [String] = []
            if s.interview.constraints.timeConstrained == true { ids.append("timeConstrained") }
            if s.interview.constraints.worksWhileStudying == true { ids.append("worksWhileStudying") }
            multiSelection = ids
        default:
            break
        }
    }

    private func commitAndAdvance() {
        let trimmedText = textValue.trimmingCharacters(in: .whitespacesAndNewlines)
        switch question.answerKey {
        case "firstName": viewModel.setFirstName(trimmedText)
        case "school": viewModel.setSchool(trimmedText)
        case "currentMajor": viewModel.setCurrentMajor(trimmedText)
        case "alternate": viewModel.setAlternate(trimmedText)
        case "standing": if let v = singleSelection { viewModel.setStanding(v) }
        case "startingPoint":
            if let v = singleSelection, let sp = AcademicStartingPoint(rawValue: v) { viewModel.setStartingPoint(sp) }
        case "confidence": if let v = scaleValue { viewModel.setConfidence(v) }
        case "cost": if let v = singleSelection, let c = CostSensitivity(rawValue: v) { viewModel.setCost(c) }
        case "relocation": if let v = singleSelection, let r = RelocationPreference(rawValue: v) { viewModel.setRelocation(r) }
        case "gradYear": if let v = singleSelection { viewModel.setGradYear(v) }
        case "preferredLocation": if let v = singleSelection { viewModel.setPreferredLocation(v) }
        case "reasons":
            viewModel.setReasons(multiSelection, custom: customReason.isEmpty ? nil : customReason)
        case "goals":
            let goals = multiSelection.compactMap { PathGoal(rawValue: $0) }
            let primary = primaryGoal.flatMap { PathGoal(rawValue: $0) }
            viewModel.setGoals(goals, primary: primary)
        case "strengths":
            let traits = resolveTraits(from: multiSelection, options: viewModel.strengthOptions())
                .compactMap { StrengthTrait(rawValue: $0) }
            viewModel.setStrengths(traits, accumulate: question.isFollowUp)
        case "resilience":
            let traits = resolveTraits(from: multiSelection, options: viewModel.resilienceOptions())
                .compactMap { ResilienceTrait(rawValue: $0) }
            viewModel.setResilience(traits, accumulate: question.isFollowUp)
        case "timeWork":
            viewModel.setTimeWork(multiSelection)
        default:
            break
        }
        viewModel.advance()
    }

    private func resolveTraits(from optionIDs: [String], options: [MyPathTraitOption]) -> [String] {
        var traits: [String] = []
        for id in optionIDs {
            guard let option = options.first(where: { $0.id == id }) else { continue }
            for trait in option.traits where !traits.contains(trait) { traits.append(trait) }
        }
        return traits
    }

    private func personalize(_ prompt: String) -> String {
        prompt
    }
}
