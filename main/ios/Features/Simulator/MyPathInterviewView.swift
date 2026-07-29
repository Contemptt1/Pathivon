import SwiftUI
import UIKit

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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Question-to-question content transition (animation plan §3b): slide-left
    /// + fade, replacing the old hard cut on `.id(question.id)`. Reduce motion
    /// drops the slide and crossfades only.
    private var questionTransition: AnyTransition {
        if reduceMotion {
            return .opacity
        }
        return .asymmetric(
            insertion: .move(edge: .trailing).combined(with: .opacity),
            removal: .move(edge: .leading).combined(with: .opacity)
        )
    }

    private var questionTransitionAnimation: Animation {
        reduceMotion
            ? .easeInOut(duration: PathivonPathFinderMotion.reducedMotionCrossFade)
            : .easeInOut(duration: PDS.Motion.base)
    }

    var body: some View {
        Group {
            switch viewModel.stage {
            case .disclosure:
                MyPathDisclosureView(
                    onContinue: { viewModel.beginFromDisclosure() },
                    onClose: { viewModel.showAbandonConfirm = true }
                )
            case .question:
                // Scoped narrowly to this case: the animation is keyed only to
                // `currentQuestion?.id`, so it never fires for unrelated
                // `@Published` changes or for other stage switches (which stay
                // hard cuts). Because this Group is freshly inserted whenever
                // `.stage` first becomes `.question`, the first question's
                // appearance is not animated — only subsequent id changes are.
                Group {
                    if let question = viewModel.currentQuestion {
                        MyPathQuestionView(viewModel: viewModel, question: question)
                            .id(question.id)
                            .transition(questionTransition)
                    } else {
                        MyPathComputingView(message: "Preparing your questions…")
                    }
                }
                .animation(questionTransitionAnimation, value: viewModel.currentQuestion?.id)
            case .summary:
                MyPathSummaryView(viewModel: viewModel)
            case .computing, .reveal:
                // One structural branch spans compute → reveal so the transition
                // layer stays mounted across the stage flip (plan §3d·5): the
                // spinner settles into the lock-in, then a triangle iris opens
                // onto the read beneath. Combining the cases is what keeps the
                // cancelable Task and its animation state alive through the flip.
                MyPathComputeRevealStage(
                    viewModel: viewModel,
                    session: session,
                    onFinished: onFinished
                )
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
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.secondary)
                            // S6-A (hit target): 15pt glyph + 10pt padding is a
                            // ~35pt target; 44×44pt minimum.
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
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

// MARK: - Lock-in → iris reveal (plan §3d)
//
// The transition layer that spans compute → reveal as one continuous beat. The
// read view is mounted underneath the whole time (so it's ready to be revealed);
// an opaque splash on top runs the choreography and is torn down only once the
// iris has landed:
//   spinner (compute beat) → lock-in settle → triangle iris opens onto the read
//   → meter fills once, on screen.
// Structure mirrors the launch intro (`PathivonIntroTransitionView`): fixed-size
// shapes animated purely via transforms over the shared even-odd
// `PathivonIrisSheetShape` — no mask/`destinationOut`, no per-frame layout — all
// driven by a single cancelable `Task` that guards cancellation and is torn down
// in `onDisappear`.
//
// Accepted trade-off (plan §3d·2): the lock-in is a dedicated render that starts
// at modest counter-offsets and settles to alignment; it reads as the spinner
// resolving but does NOT pick up the live `PathivonSpinner` angles (its state is
// private). The swap from the spinning spinner to the settling mark is a small,
// fast pop at the same center and size (both `markBase`), which the eye reads as
// the instrument locking.
struct MyPathComputeRevealStage: View {
    @ObservedObject var viewModel: MyPathInterviewViewModel
    @ObservedObject var session: AppSession
    var onFinished: () -> Void = {}

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Phase { case spinning, locking, iris }

    /// The mark/iris base size — matched to the compute spinner's 72 pt so the
    /// spinner → lock-in swap lands at the same center and scale.
    private let markBase: CGFloat = 72

    @State private var phase: Phase = .spinning
    @State private var showSplash = true
    @State private var splashOpacity: CGFloat = 1
    @State private var markOuterAngle: Double = 0
    @State private var markInnerAngle: Double = 0
    @State private var holeScale: CGFloat = 0.001
    @State private var groupScale: CGFloat = 1
    @State private var strokeOpacity: CGFloat = 1
    @State private var meterArmed = false
    @State private var hasStarted = false
    @State private var sequenceTask: Task<Void, Never>?

    private var strokeColor: Color {
        colorScheme == .dark ? .white : AppPalette.navy
    }
    private var sheetColor: Color {
        colorScheme == .dark ? AppPalette.authHeroNavy : AppPalette.pageBackground
    }

    var body: some View {
        ZStack {
            if let read = viewModel.read {
                MyPathDashboardView(
                    session: session,
                    read: read,
                    firstName: viewModel.firstName,
                    anchorType: session.myPath.anchor?.type ?? .major,
                    isReveal: true,
                    meterFillTrigger: meterArmed,
                    onDone: onFinished
                )
                // S6-A: the read is mounted UNDER an opaque splash for the whole
                // compute + lock-in beat. Visually it's hidden; without this it
                // stayed in the accessibility tree, so VoiceOver could read out
                // the match % while the user is still looking at the spinner —
                // the reveal happening early, and only for blind users.
                .accessibilityHidden(showSplash)
            }

            if showSplash {
                GeometryReader { geo in
                    splashOverlay(in: geo.size)
                }
                .ignoresSafeArea()
                // Keep focus on the splash for the duration of the beat.
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isModal)
            }
        }
        .task { startIfNeeded() }
        .onDisappear {
            sequenceTask?.cancel()
            sequenceTask = nil
        }
    }

    private func splashOverlay(in size: CGSize) -> some View {
        let strokeWidth = PathivonLogoGeometry.strokeWidth(forMarkSize: markBase)
        return ZStack {
            // Sheet — solid until the iris opens, then the even-odd hole so the
            // read beneath renders through the growing inner triangle.
            if phase == .iris {
                PathivonIrisSheetShape(holeScale: holeScale, markBase: markBase)
                    .fill(sheetColor, style: FillStyle(eoFill: true))
            } else {
                sheetColor
            }

            if phase == .spinning {
                VStack(spacing: PDS.Space.xl) {
                    PathivonSpinner(diameter: markBase)
                    Text("Reading your path…")
                        .font(PDS.TypeScale.body)
                        .foregroundStyle(.secondary)
                }
            } else {
                // The locked mark: two triangles that settle to alignment, then
                // ride outward with the hole while fading. Same anchor as the
                // hole so the inner stroke stays glued to the hole's edge.
                ZStack {
                    PathivonTriangleShape(kind: .outer)
                        .stroke(strokeColor, style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round, lineJoin: .round))
                        .rotationEffect(.degrees(markOuterAngle), anchor: PathivonLogoGeometry.outerCentroid)
                    PathivonTriangleShape(kind: .inner)
                        .stroke(strokeColor, style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round, lineJoin: .round))
                        .rotationEffect(.degrees(markInnerAngle), anchor: PathivonLogoGeometry.innerCentroid)
                }
                .frame(width: markBase, height: markBase)
                .compositingGroup()
                .scaleEffect(groupScale, anchor: PathivonLogoGeometry.innerCentroid)
                .opacity(strokeOpacity)
            }
        }
        .frame(width: size.width, height: size.height)
        .opacity(splashOpacity)
    }

    /// Scale at which the inner-triangle hole clears every screen corner —
    /// incircle cover test (a triangle hole, not a circle iris; see the launch
    /// intro's `revealTargetScale`). Scaling about the triangle's own centroid,
    /// the screen is fully inside the triangle once the incircle reaches past
    /// the farthest corner.
    private func revealTargetScale() -> CGFloat {
        let size = UIScreen.main.bounds.size
        let side = (PathivonLogoGeometry.innerBottomRight.x - PathivonLogoGeometry.innerBottomLeft.x) * markBase
        let inradius = side * sqrt(3) / 6
        let anchorOffsetY = (PathivonLogoGeometry.innerCentroid.y - 0.5) * markBase
        let farthestCorner = hypot(size.width / 2, size.height / 2 + abs(anchorOffsetY))
        return farthestCorner * 1.15 / inradius
    }

    /// Polls for the read becoming ready (compute beat), capped so a stalled
    /// resolve can never strand the user on the splash.
    private func waitForReveal() async {
        var waited: Double = 0
        while viewModel.stage != .reveal && waited < 6.0 {
            try? await Task.sleep(for: .milliseconds(40))
            if Task.isCancelled { return }
            waited += 0.04
        }
    }

    private func startIfNeeded() {
        guard !hasStarted else { return }
        hasStarted = true
        sequenceTask?.cancel()
        sequenceTask = Task { @MainActor in
            // Hold on the spinner until the read resolves.
            await waitForReveal()
            guard !Task.isCancelled else { return }

            if reduceMotion {
                // Skip lock-in and iris: cross-fade the splash away. The meter
                // renders at its final value (reduce-motion path in `animateIn`).
                meterArmed = true
                withAnimation(.easeInOut(duration: PathivonPathFinderMotion.reducedMotionCrossFade)) {
                    splashOpacity = 0
                }
                try? await Task.sleep(for: .seconds(PathivonPathFinderMotion.reducedMotionCrossFade))
                showSplash = false
                return
            }

            // Lock-in: swap the spinner for the settling mark. It starts at
            // modest counter-offsets, overshoots through alignment by
            // `lockInOvershoot`, then settles to 0 — the seeking resolving into
            // a lock. Shortened when the compute beat is disabled (DEBUG
            // fixtures jump straight to reveal) so the iris still plays cleanly.
            markOuterAngle = -8
            markInnerAngle = 8
            phase = .locking

            let lockScale = viewModel.computeBeatEnabled ? 1.0 : 0.5
            let overshootDuration = PathivonPathFinderMotion.lockInDuration * 0.6 * lockScale
            let settleDuration = PathivonPathFinderMotion.lockInDuration * 0.4 * lockScale
            withAnimation(.easeOut(duration: overshootDuration)) {
                markOuterAngle = PathivonPathFinderMotion.lockInOvershoot
                markInnerAngle = -PathivonPathFinderMotion.lockInOvershoot
            }
            try? await Task.sleep(for: .seconds(overshootDuration))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: settleDuration)) {
                markOuterAngle = 0
                markInnerAngle = 0
            }
            try? await Task.sleep(for: .seconds(settleDuration))
            guard !Task.isCancelled else { return }

            // Iris opens inside the inner triangle…
            phase = .iris
            withAnimation(.easeIn(duration: PathivonPathFinderMotion.irisOpenDuration)) {
                holeScale = 1
            }
            try? await Task.sleep(for: .seconds(PathivonPathFinderMotion.irisOpenDuration))
            guard !Task.isCancelled else { return }

            // …then hole + strokes ride past the corners while the strokes fade.
            let targetScale = revealTargetScale()
            withAnimation(PathivonPathFinderMotion.irisCurve) {
                holeScale = targetScale
                groupScale = targetScale
            }
            withAnimation(
                .easeOut(duration: PathivonPathFinderMotion.strokeFadeDuration)
                    .delay(PathivonPathFinderMotion.strokeFadeDelay)
            ) {
                strokeOpacity = 0
            }
            try? await Task.sleep(for: .seconds(PathivonPathFinderMotion.irisExpandDuration))
            guard !Task.isCancelled else { return }

            // Iris has landed — drop the splash and fill the meter once, on screen.
            showSplash = false
            meterArmed = true
        }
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
                    // S6-A: the star lives inside the row's own Button label, so
                    // VoiceOver flattens it away. Offer it as a custom action on
                    // the row instead — same handler, reachable without sight.
                    trailingAccessibilityActionName: (question.marksPrimary == true && isSelected)
                        ? (primaryGoal == option.value ? "Top priority" : "Mark as top priority")
                        : nil,
                    trailingAccessibilityAction: (question.marksPrimary == true && isSelected)
                        ? { primaryGoal = option.value }
                        : nil,
                    trailing: {
                        if question.marksPrimary == true, isSelected {
                            Button {
                                primaryGoal = option.value
                            } label: {
                                Image(systemName: primaryGoal == option.value ? "star.fill" : "star")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(primaryGoal == option.value ? AppPalette.navy : Color.secondary)
                                    // S6-A (hit target): a bare 15pt glyph is a
                                    // ~17pt target. 44×44pt minimum.
                                    .frame(minWidth: 44, minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityHidden(true)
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
