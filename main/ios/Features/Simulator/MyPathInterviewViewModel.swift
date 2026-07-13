import Foundation
import SwiftUI

// MARK: - My Path interview planner + view model (simulator remodel S3, plan §5)
//
// The deterministic engine that sequences the guided interview: the fixed arc
// a→f, adaptive follow-ups (g) that fill the largest scoring gaps first, and the
// 25-question ceiling. No randomness, no Date-dependent question logic — the
// same answers always produce the same sequence (the determinism contract the
// tests hold). The planner is a pure struct so tests exercise it without UI.

/// The ceiling on total questions (base arc + follow-ups), plan §5·g.
enum MyPathInterviewLimits {
    static let questionCeiling = 25
}

/// Pure, deterministic sequencing logic. Given the pool, the engine, and the
/// working profile, it computes the base arc, the next follow-up (if any), and
/// the resolved read — all without side effects.
struct MyPathInterviewPlanner {
    let pool: MyPathQuestionPool
    let engine: PathScenarioEngine
    let insights: [OccupationInsight]

    // MARK: Cluster resolution

    func cluster(for session: MyPathInterviewSession) -> FeedInterestCluster? {
        let label = session.anchorLabel
        guard !label.isEmpty else { return nil }
        return MajorTaxonomy.cluster(for: label, insights: insights)
    }

    // MARK: Base arc

    /// The base arc for this session, filtered by conditionals, in order.
    func baseSequence(for session: MyPathInterviewSession) -> [MyPathQuestionTemplate] {
        pool.baseQuestions.filter { question in
            switch question.conditional {
            case nil:
                return true
            case "requiresCurrentMajor":
                return requiresCurrentMajor(session)
            case "switchingOrAdding":
                switch session.startingPoint {
                case .switchingMajor, .addingSecondaryPath:
                    return true
                default:
                    return false
                }
            default:
                return true
            }
        }
    }

    private func requiresCurrentMajor(_ session: MyPathInterviewSession) -> Bool {
        switch session.startingPoint {
        case .declaredMajor, .switchingMajor, .addingSecondaryPath:
            return true
        case .undecided, .none:
            return false
        }
    }

    // MARK: Follow-ups (adaptive, largest-gap-first)

    /// The next follow-up to inject given what's already been asked, or nil when
    /// no rule is eligible or the ceiling is reached. Deterministic: rules are
    /// ranked by (gap desc, priority asc, id asc).
    func nextFollowUp(
        session: MyPathInterviewSession,
        askedCount: Int
    ) -> MyPathQuestionTemplate? {
        guard askedCount < MyPathInterviewLimits.questionCeiling else { return nil }
        let asked = Set(session.askedQuestionIDs)
        let data = session.interview
        let dimensions = anchorDimensions(for: session)

        let eligible: [(rule: MyPathBranchRule, gap: Int)] = pool.branchRules.compactMap { rule in
            guard let followUp = pool.question(id: rule.followUpID), followUp.isFollowUp else { return nil }
            guard !asked.contains(rule.followUpID) else { return nil }

            switch rule.condition {
            case "lowScore":
                guard let score = dimensionScore(rule.targetDimension, in: dimensions) else { return nil }
                let gap = rule.threshold - score
                return gap > 0 ? (rule, gap) : nil
            case "missingSignal":
                return isSignalMissing(for: rule, data: data) ? (rule, 100) : nil
            default:
                return nil
            }
        }

        let ranked = eligible.sorted { lhs, rhs in
            if lhs.gap != rhs.gap { return lhs.gap > rhs.gap }
            if lhs.rule.priority != rhs.rule.priority { return lhs.rule.priority < rhs.rule.priority }
            return lhs.rule.id < rhs.rule.id
        }

        guard let winner = ranked.first else { return nil }
        return pool.question(id: winner.rule.followUpID)
    }

    private func isSignalMissing(for rule: MyPathBranchRule, data: MyPathInterviewData) -> Bool {
        switch rule.targetDimension {
        case "constraintFit":
            // Time/work signal absent when neither flag has been set.
            return data.constraints.timeConstrained == nil && data.constraints.worksWhileStudying == nil
        default:
            return false
        }
    }

    private func dimensionScore(_ key: String, in dimensions: MyPathDimensionScores?) -> Int? {
        guard let dimensions else { return nil }
        switch key {
        case "fit": return dimensions.fit
        case "efficiency": return dimensions.efficiency
        case "outcome": return dimensions.outcome
        case "flexibility": return dimensions.flexibility
        case "switchingEase": return dimensions.switchingEase
        case "strengthsFit": return dimensions.strengthsFit
        case "riskResilience": return dimensions.riskResilience
        case "constraintFit": return dimensions.constraintFit
        default: return nil
        }
    }

    // MARK: Engine bridge

    /// A working profile overlaid with the interview's anchor + constraint
    /// answers, so the engine scores against what the interview actually
    /// captured (not the stale account profile).
    func workingProfile(base: StudentProfile, session: MyPathInterviewSession) -> StudentProfile {
        var profile = base
        if !session.school.isEmpty { profile.school = session.school }
        if !session.standing.isEmpty { profile.standing = session.standing }
        profile.academicStartingPoint = session.startingPoint ?? profile.academicStartingPoint
        if !session.currentMajor.isEmpty { profile.currentMajor = session.currentMajor }
        if !session.alternateMajor.isEmpty { profile.alternateMajor = session.alternateMajor }
        profile.alternatePathType = session.alternatePathType
        if !session.additionalPaths.isEmpty { profile.additionalPaths = session.additionalPaths }
        if !session.gradYear.isEmpty { profile.graduationYear = session.gradYear }
        if let primary = session.interview.primaryGoal {
            profile.primaryGoal = primary.rawValue
        }
        if let cost = session.interview.constraints.costSensitivity {
            profile.costSensitivity = cost
        }
        if let relocate = session.interview.constraints.willingToRelocate {
            profile.willingToRelocate = relocate
        }
        return profile
    }

    func anchorCandidate(for session: MyPathInterviewSession) -> MyPathCandidate {
        MyPathCandidate(label: session.anchorLabel, type: .major, source: "anchor")
    }

    func alternativeCandidates(for session: MyPathInterviewSession) -> [MyPathCandidate] {
        var candidates: [MyPathCandidate] = []
        let alt = session.alternateMajor.trimmingCharacters(in: .whitespacesAndNewlines)
        if !alt.isEmpty, alt.caseInsensitiveCompare(session.anchorLabel) != .orderedSame {
            candidates.append(MyPathCandidate(label: alt, type: session.alternatePathType, source: "alternate"))
        }
        for path in session.additionalPaths {
            let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            candidates.append(MyPathCandidate(label: trimmed, type: .other, source: "additional"))
        }
        return candidates
    }

    private func anchorDimensions(for session: MyPathInterviewSession) -> MyPathDimensionScores? {
        guard !session.anchorLabel.isEmpty else { return nil }
        let profile = workingProfile(base: .sample, session: session)
        let match = engine.evaluateMyPath(
            candidate: anchorCandidate(for: session),
            profile: profile,
            interview: session.interview,
            insights: insights
        )
        return match.dimensions
    }

    /// The resolved read for the reveal (plan §3, §4). Uses the widen-then-honest
    /// engine resolution over the overlaid working profile.
    func read(base: StudentProfile, session: MyPathInterviewSession) -> MyPathRead {
        let profile = workingProfile(base: base, session: session)
        return engine.resolveMyPathRead(
            profile: profile,
            interview: session.interview,
            anchor: anchorCandidate(for: session),
            providedAlternatives: alternativeCandidates(for: session),
            insights: insights
        )
    }
}

// MARK: - View model

@MainActor
final class MyPathInterviewViewModel: ObservableObject {

    enum Stage: Equatable {
        case disclosure
        case question
        case summary
        case computing
        case reveal
    }

    @Published private(set) var stage: Stage
    @Published private(set) var session: MyPathInterviewSession
    @Published private(set) var currentQuestion: MyPathQuestionTemplate?
    @Published private(set) var read: MyPathRead?
    @Published var showAbandonConfirm = false

    private let planner: MyPathInterviewPlanner
    private let baseProfile: StudentProfile
    private weak var appSession: AppSession?

    /// Reduce-motion / test override to skip the compute beat delay.
    var computeBeatEnabled = true

    init(
        pool: MyPathQuestionPool,
        engine: PathScenarioEngine,
        insights: [OccupationInsight],
        baseProfile: StudentProfile,
        existingSession: MyPathInterviewSession?,
        appSession: AppSession?,
        startAt stage: Stage? = nil
    ) {
        self.planner = MyPathInterviewPlanner(pool: pool, engine: engine, insights: insights)
        self.baseProfile = baseProfile
        self.appSession = appSession

        if let existingSession, !existingSession.askedQuestionIDs.isEmpty {
            // Resume mid-interview: land exactly where the user left off.
            self.session = existingSession
            self.stage = stage ?? .question
        } else {
            var fresh = existingSession ?? MyPathInterviewSession.seed(from: baseProfile)
            // Prime the first base question.
            let base = MyPathInterviewPlanner(pool: pool, engine: engine, insights: insights)
                .baseSequence(for: fresh)
            if let first = base.first {
                fresh.askedQuestionIDs = [first.id]
                fresh.currentIndex = 0
            }
            self.session = fresh
            self.stage = stage ?? .disclosure
        }
        self.currentQuestion = pool.question(id: self.session.askedQuestionIDs.indices.contains(self.session.currentIndex)
            ? self.session.askedQuestionIDs[self.session.currentIndex]
            : (self.session.askedQuestionIDs.last ?? ""))
    }

    // MARK: Derived UI state

    var resolvedCluster: FeedInterestCluster? { planner.cluster(for: session) }

    var firstName: String { session.firstName.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Closeness-to-strong-match progress in [0,1] (plan §5). NOT a step
    /// counter; the exact % stays hidden until the reveal. Deterministic.
    var progress: Double {
        switch stage {
        case .disclosure:
            return 0.04
        case .summary, .computing, .reveal:
            return 1.0
        case .question:
            let base = planner.baseSequence(for: session)
            let answered = max(0, session.currentIndex)
            let total = max(1, base.count)
            let coverage = min(1.0, Double(answered) / Double(total))
            let match = currentMatchTowardStrong()
            let blend = 0.55 * coverage + 0.45 * match
            return min(0.96, max(0.06, 0.06 + 0.90 * blend))
        }
    }

    private func currentMatchTowardStrong() -> Double {
        guard !session.anchorLabel.isEmpty else { return 0 }
        let profile = planner.workingProfile(base: baseProfile, session: session)
        let match = planner.engineEvaluate(profile: profile, session: session)
        return min(1.0, Double(match) / 70.0)
    }

    // MARK: Options for the current question

    func strengthOptions() -> [MyPathTraitOption] { planner.pool.strengthOptions(for: resolvedCluster) }
    func resilienceOptions() -> [MyPathTraitOption] { planner.pool.resilienceOptions(for: resolvedCluster) }
    func reasonOptions() -> [MyPathLabeledOption] { planner.pool.reasonOptions }
    func timeWorkOptions() -> [MyPathTraitOption] { planner.pool.timeWorkOptions }

    // MARK: Answer recording — every write persists immediately (resume, §5/§9)

    func setFirstName(_ value: String) { session.firstName = value; persist() }
    func setSchool(_ value: String) { session.school = value; persist() }
    func setStanding(_ value: String) { session.standing = value; persist() }
    func setStartingPoint(_ value: AcademicStartingPoint) { session.startingPoint = value; persist() }
    func setCurrentMajor(_ value: String) { session.currentMajor = value; persist() }
    func setAlternate(_ value: String) {
        session.alternateMajor = value
        session.alternatePathType = AcademicPathType.inferred(from: value) == .other ? .major : AcademicPathType.inferred(from: value)
        persist()
    }
    func setConfidence(_ value: Int) { session.interview.confidence = value; persist() }
    func setGradYear(_ value: String) { session.gradYear = value; persist() }

    func setReasons(_ selections: [String], custom: String?) {
        session.interview.reasonSelections = selections
        session.interview.customReason = custom?.trimmingCharacters(in: .whitespacesAndNewlines)
        persist()
    }

    func setGoals(_ selections: [PathGoal], primary: PathGoal?) {
        session.interview.goalSelections = selections
        session.interview.primaryGoal = primary ?? selections.first
        persist()
    }

    /// Strengths accumulate (a follow-up can add more without erasing the first
    /// pass). Deduplicated, order-stable.
    func setStrengths(_ selections: [StrengthTrait], accumulate: Bool) {
        if accumulate {
            var merged = session.interview.strengthSelections
            for trait in selections where !merged.contains(trait) { merged.append(trait) }
            session.interview.strengthSelections = merged
        } else {
            session.interview.strengthSelections = selections
        }
        persist()
    }

    func setResilience(_ selections: [ResilienceTrait], accumulate: Bool) {
        if accumulate {
            var merged = session.interview.resilienceSelections
            for trait in selections where !merged.contains(trait) { merged.append(trait) }
            session.interview.resilienceSelections = merged
        } else {
            session.interview.resilienceSelections = selections
        }
        persist()
    }

    func setCost(_ value: CostSensitivity) { session.interview.constraints.costSensitivity = value; persist() }
    func setRelocation(_ value: RelocationPreference) { session.interview.constraints.willingToRelocate = value; persist() }

    func setTimeWork(_ traitIDs: [String]) {
        session.interview.constraints.timeConstrained = traitIDs.contains("timeConstrained")
        session.interview.constraints.worksWhileStudying = traitIDs.contains("worksWhileStudying")
        persist()
    }

    func setPreferredLocation(_ state: String) {
        session.interview.constraints.preferredLocationState = state
        session.interview.constraints.preferredLocationCity = ""
        persist()
    }

    // MARK: Navigation

    func beginFromDisclosure() {
        stage = .question
        persist()
    }

    /// Advance from the current question to the next (base, then follow-ups,
    /// then summary). Re-evaluates conditional base questions live, since an
    /// anchor answer (starting point) can add/remove a later base question.
    func advance() {
        // If the just-answered question changed conditionals, resync the base
        // portion of the asked list before deciding what's next.
        resyncBaseSequence()

        let nextIndex = session.currentIndex + 1
        if nextIndex < session.askedQuestionIDs.count {
            session.currentIndex = nextIndex
            currentQuestion = planner.pool.question(id: session.askedQuestionIDs[nextIndex])
            persist()
            return
        }

        // Exhausted the current list. If still within the base arc, append the
        // next base question; otherwise consider a follow-up; else summary.
        let base = planner.baseSequence(for: session)
        let askedBase = session.askedQuestionIDs.filter { id in base.contains { $0.id == id } }
        if askedBase.count < base.count {
            let next = base[askedBase.count]
            appendQuestion(next.id)
            return
        }

        if let followUp = planner.nextFollowUp(session: session, askedCount: session.askedQuestionIDs.count) {
            appendQuestion(followUp.id)
            return
        }

        stage = .summary
        persist()
    }

    private func appendQuestion(_ id: String) {
        session.askedQuestionIDs.append(id)
        session.currentIndex = session.askedQuestionIDs.count - 1
        currentQuestion = planner.pool.question(id: id)
        persist()
    }

    /// Keep the base-question prefix of `askedQuestionIDs` consistent with the
    /// current conditionals (e.g. picking "switching" adds the alternate
    /// question; picking "undecided" drops the current-major question).
    private func resyncBaseSequence() {
        let base = planner.baseSequence(for: session)
        let baseIDs = base.map(\.id)
        let followUpIDs = session.askedQuestionIDs.filter { id in !baseIDs.contains(id) }
        // Rebuild: the base questions asked so far, in canonical order, capped at
        // how far we've progressed, then any follow-ups already asked.
        let answeredBaseCount = min(session.currentIndex + 1, baseIDs.count)
        let keptBase = Array(baseIDs.prefix(max(answeredBaseCount, countAskedBase(in: baseIDs))))
        let rebuilt = keptBase + followUpIDs
        if rebuilt != session.askedQuestionIDs {
            let currentID = session.askedQuestionIDs.indices.contains(session.currentIndex)
                ? session.askedQuestionIDs[session.currentIndex] : nil
            session.askedQuestionIDs = rebuilt
            if let currentID, let idx = rebuilt.firstIndex(of: currentID) {
                session.currentIndex = idx
            }
        }
    }

    private func countAskedBase(in baseIDs: [String]) -> Int {
        session.askedQuestionIDs.filter { baseIDs.contains($0) }.count
    }

    // MARK: Skip (skippable questions are neutral, never penalized)

    func skipCurrent() {
        advance()
    }

    // MARK: Summary → reveal

    func proceedToReveal() {
        stage = .computing
        let resolved = planner.read(base: baseProfile, session: session)
        self.read = resolved
        if computeBeatEnabled {
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                self.finishReveal(resolved)
            }
        } else {
            finishReveal(resolved)
        }
    }

    private func finishReveal(_ resolved: MyPathRead) {
        stage = .reveal
        commit(read: resolved)
    }

    /// Jump straight to a computed reveal (DEBUG screenshot hooks).
    func debugForceReveal() {
        let resolved = planner.read(base: baseProfile, session: session)
        self.read = resolved
        self.stage = .reveal
    }

    func debugForceSummary() { self.stage = .summary }

    // MARK: Abandon (allowed, with confirmation; never guilt — §5)

    func abandon() {
        appSession?.abandonMyPathInterview()
    }

    // MARK: Persistence

    private func persist() {
        session.updatedAt = Date()
        appSession?.persistMyPathInterviewInProgress(session)
    }

    private func commit(read: MyPathRead) {
        let anchor = MyPathAnchor(
            label: session.anchorLabel,
            type: .major,
            cluster: resolvedCluster
        )
        let context = MyPathContext(
            lifecycleState: .active,
            anchor: anchor,
            interview: session.interview,
            archived: appSession?.myPath.archived ?? []
        )
        appSession?.commitMyPathContext(context, session: session, read: read)
    }
}

// MARK: - Planner engine convenience

extension MyPathInterviewPlanner {
    /// The anchor match % under the current session (for the progress meter).
    func engineEvaluate(profile: StudentProfile, session: MyPathInterviewSession) -> Int {
        guard !session.anchorLabel.isEmpty else { return 0 }
        return engine.evaluateMyPath(
            candidate: anchorCandidate(for: session),
            profile: profile,
            interview: session.interview,
            insights: insights
        ).matchPercent
    }
}
