import Foundation

// MARK: - My Path model (simulator remodel S1, plan §3)
//
// "My Path" is the account-linked, stored decision context the simulator
// maintains for one path — NOT a run-based tool. These are pure Codable models:
// the guided interview (S3) populates them; the living dashboard (S4) renders
// them. S1 defines the shape and the deterministic scoring the engine runs over
// them. Nothing here is described as AI; every dimension is hand-authored rules.

/// Lifecycle of a My Path context (plan §3):
/// `empty` (no intake started) → `interviewing` (resumable, auto-saved per
/// answer) → `active` (read + living dashboard) → `rebuilding` (path changed;
/// delta interview). Prior contexts are `archived` (see `MyPathArchivedContext`).
enum MyPathLifecycleState: String, Codable, CaseIterable, Equatable {
    case empty
    case interviewing
    case active
    case rebuilding
}

/// The goal vocabulary the interview presents (plan §5·c). The user selects
/// goals and marks one primary; those selections become the engine weight
/// vector (plan §4). Raw values match `OnboardingOptions.primaryGoals` so an
/// existing `StudentProfile.primaryGoal` string resolves without a migration.
enum PathGoal: String, Codable, CaseIterable, Equatable, Identifiable {
    case maximizeSalary = "Maximize salary"
    case improveJobStability = "Improve job stability"
    case graduateOnTime = "Graduate on time"
    case reduceDebt = "Reduce debt"
    case findBestFit = "Find the best-fit path"
    case prepareGradSchool = "Prepare for graduate school"
    case keepOptionsFlexible = "Keep options flexible"
    case enterWorkforceQuickly = "Enter the workforce quickly"

    var id: String { rawValue }
    var title: String { rawValue }

    /// Resolve a stored `primaryGoal` string to a goal. Fail-closed: an
    /// unrecognized string returns nil (treated as no primary goal, neutral).
    static func resolve(_ raw: String) -> PathGoal? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return PathGoal(rawValue: trimmed)
    }
}

/// Transferable strength traits — the deterministic vocabulary strengths-fit
/// scores against (plan §4·1, §5·d). The bundled insights export carries NO
/// O*NET skill/work-style descriptors (verified 2026-07-12: only wage +
/// projection per occupation), so strengths-fit is grounded on cluster-level
/// trait profiles, never on invented per-path skill data. The interview's
/// major-aware strength options (S3) each map onto one or more of these traits.
enum StrengthTrait: String, Codable, CaseIterable, Equatable, Identifiable {
    case quantitativeReasoning
    case analyticalProblemSolving
    case technicalBuilding          // hands-on engineering / making
    case digitalTechnical           // computing / software fluency
    case creativeExpression
    case communication
    case interpersonalEmpathy       // caring for / helping people
    case leadershipInfluence
    case attentionToDetail
    case scientificInquiry          // research / experimentation
    case physicalPractical          // kinesthetic / physical craft
    case organizationExecution      // planning / logistics / follow-through

    var id: String { rawValue }
}

/// Resilience / adaptability traits — the human advantages that protect a path
/// (plan §5·f). Risk-resilience scores the user's selected traits against how
/// much a field leans on them. Framed as resilience, never as doom.
enum ResilienceTrait: String, Codable, CaseIterable, Equatable, Identifiable {
    case adaptability
    case soundJudgment
    case clearCommunication
    case continuousLearning         // willingness to learn new tools
    case collaboration
    case initiativeOwnership
    case composureUnderPressure

    var id: String { rawValue }
}

/// Constraint answers the interview captures (plan §5·e). All optional —
/// skipping is neutral, never penalized (plan §2: absent ⇒ neutral).
struct MyPathConstraints: Codable, Equatable {
    var costSensitivity: CostSensitivity?
    var willingToRelocate: RelocationPreference?
    /// True when the student has a hard time budget (heavy course load is a
    /// conflict). nil ⇒ unknown ⇒ neutral.
    var timeConstrained: Bool?
    /// True when the student works while studying (heavy load is a conflict).
    var worksWhileStudying: Bool?
    /// Optional preferred location (plan §2: optional, engine treats absent as
    /// neutral). Kept for the dashboard/field pulse, not scored here.
    var preferredLocationCity: String?
    var preferredLocationState: String?

    init(
        costSensitivity: CostSensitivity? = nil,
        willingToRelocate: RelocationPreference? = nil,
        timeConstrained: Bool? = nil,
        worksWhileStudying: Bool? = nil,
        preferredLocationCity: String? = nil,
        preferredLocationState: String? = nil
    ) {
        self.costSensitivity = costSensitivity
        self.willingToRelocate = willingToRelocate
        self.timeConstrained = timeConstrained
        self.worksWhileStudying = worksWhileStudying
        self.preferredLocationCity = preferredLocationCity
        self.preferredLocationState = preferredLocationState
    }
}

/// Everything the guided interview (S3) captures for scoring. The UI is later;
/// this is the data contract it fills. Auto-saved per answer (plan §5, §9).
struct MyPathInterviewData: Codable, Equatable {
    /// Arc b — confidence (0–100 scale value) and why-this-path.
    var confidence: Int?
    var reasonSelections: [String]
    var customReason: String?
    /// Arc c — goals (the weight-vector source). One marked primary.
    var goalSelections: [PathGoal]
    var primaryGoal: PathGoal?
    /// Arc d — major-aware strengths → strengths-fit.
    var strengthSelections: [StrengthTrait]
    /// Arc f — risk & resilience → risk-resilience.
    var resilienceSelections: [ResilienceTrait]
    /// Arc e — constraints → constraint-fit.
    var constraints: MyPathConstraints

    init(
        confidence: Int? = nil,
        reasonSelections: [String] = [],
        customReason: String? = nil,
        goalSelections: [PathGoal] = [],
        primaryGoal: PathGoal? = nil,
        strengthSelections: [StrengthTrait] = [],
        resilienceSelections: [ResilienceTrait] = [],
        constraints: MyPathConstraints = MyPathConstraints()
    ) {
        self.confidence = confidence
        self.reasonSelections = reasonSelections
        self.customReason = customReason
        self.goalSelections = goalSelections
        self.primaryGoal = primaryGoal
        self.strengthSelections = strengthSelections
        self.resilienceSelections = resilienceSelections
        self.constraints = constraints
    }

    static let empty = MyPathInterviewData()
}

/// The active path anchor (plan §3). "The decision context Pathivon is helping
/// you analyze right now" — not an identity. `cluster` is the resolved interest
/// cluster (nil ⇒ general fallback, never invented).
struct MyPathAnchor: Codable, Equatable {
    var label: String
    var type: AcademicPathType
    var cluster: FeedInterestCluster?

    init(label: String, type: AcademicPathType = .major, cluster: FeedInterestCluster? = nil) {
        self.label = label
        self.type = type
        self.cluster = cluster
    }
}

/// A prior My Path context, archived (not deleted) on a confirmed path change
/// (plan §3, §9). Carries the read snapshot for trend history continuity.
struct MyPathArchivedContext: Codable, Equatable, Identifiable {
    let id: UUID
    let anchor: MyPathAnchor
    let interview: MyPathInterviewData
    let archivedAt: Date

    init(id: UUID = UUID(), anchor: MyPathAnchor, interview: MyPathInterviewData, archivedAt: Date) {
        self.id = id
        self.anchor = anchor
        self.interview = interview
        self.archivedAt = archivedAt
    }
}

/// The account-linked My Path context. One active per account (plan §3). The
/// interview (S3) drives `lifecycleState` and fills `interview`; the engine
/// computes reads over it; changing the path archives the prior context.
struct MyPathContext: Codable, Equatable, Identifiable {
    let id: UUID
    var lifecycleState: MyPathLifecycleState
    var anchor: MyPathAnchor?
    var interview: MyPathInterviewData
    var archived: [MyPathArchivedContext]

    init(
        id: UUID = UUID(),
        lifecycleState: MyPathLifecycleState = .empty,
        anchor: MyPathAnchor? = nil,
        interview: MyPathInterviewData = .empty,
        archived: [MyPathArchivedContext] = []
    ) {
        self.id = id
        self.lifecycleState = lifecycleState
        self.anchor = anchor
        self.interview = interview
        self.archived = archived
    }

    static let empty = MyPathContext()
}

// MARK: - Scoring value types (engine output; plan §4)

/// The eight scored dimensions (five inherited from the deterministic core +
/// three new). Each 0–100. Additive to `RecommendationScores`, which is left
/// intact so the legacy engine paths and their persistence tests stay green.
struct MyPathDimensionScores: Codable, Equatable {
    let fit: Int
    let efficiency: Int
    let outcome: Int
    let flexibility: Int
    let switchingFriction: Int   // raw friction; higher = MORE friction (as legacy)
    let strengthsFit: Int
    let riskResilience: Int
    let constraintFit: Int

    /// Friction contributes to match as its complement (lower friction is
    /// better), mirroring the legacy `100 - friction` blend.
    var switchingEase: Int { 100 - switchingFriction }
}

/// Weights over the eight dimensions, summing to 1.0. Derived deterministically
/// from goal selections + primary goal (plan §4; table in `MyPathWeighting`).
struct MyPathWeightVector: Codable, Equatable {
    let fit: Double
    let efficiency: Double
    let outcome: Double
    let flexibility: Double
    let switchingEase: Double
    let strengthsFit: Double
    let riskResilience: Double
    let constraintFit: Double

    /// Weighted match % — the match number is exactly this weighted total.
    func match(for scores: MyPathDimensionScores) -> Int {
        let total =
            fit * Double(scores.fit) +
            efficiency * Double(scores.efficiency) +
            outcome * Double(scores.outcome) +
            flexibility * Double(scores.flexibility) +
            switchingEase * Double(scores.switchingEase) +
            strengthsFit * Double(scores.strengthsFit) +
            riskResilience * Double(scores.riskResilience) +
            constraintFit * Double(scores.constraintFit)
        return min(100, max(0, Int(total.rounded())))
    }
}

/// Match tiers (plan §4): ≥70 Strong / 40–69 Moderate / <40 Weak.
enum MatchTier: String, Codable, Equatable {
    case strong
    case moderate
    case weak

    init(percent: Int) {
        switch percent {
        case 70...:
            self = .strong
        case 40..<70:
            self = .moderate
        default:
            self = .weak
        }
    }

    var title: String {
        switch self {
        case .strong: return "Strong"
        case .moderate: return "Moderate"
        case .weak: return "Weak"
        }
    }
}

/// A lightweight path descriptor fed into My Path scoring. `source` mirrors the
/// legacy engine's provenance tags ("anchor", "alternate", "adjacent", …).
struct MyPathCandidate: Equatable {
    let label: String
    let type: AcademicPathType
    let source: String

    init(label: String, type: AcademicPathType = .major, source: String = "anchor") {
        self.label = label
        self.type = type
        self.source = source
    }
}

/// One scored path read.
struct MyPathMatch: Identifiable, Equatable {
    let id: UUID
    let label: String
    let type: AcademicPathType
    let cluster: FeedInterestCluster?
    let dimensions: MyPathDimensionScores
    let weights: MyPathWeightVector
    let matchPercent: Int
    let tier: MatchTier
    let rationale: [String]
    let tradeoffs: [String]
    /// Citations for sourced facts only. Empty when no approved insight
    /// matched — the engine never invents a source (fail-closed, plan §4).
    let sources: [SourceCitation]

    init(
        id: UUID = UUID(),
        label: String,
        type: AcademicPathType,
        cluster: FeedInterestCluster?,
        dimensions: MyPathDimensionScores,
        weights: MyPathWeightVector,
        matchPercent: Int,
        tier: MatchTier,
        rationale: [String],
        tradeoffs: [String],
        sources: [SourceCitation]
    ) {
        self.id = id
        self.label = label
        self.type = type
        self.cluster = cluster
        self.dimensions = dimensions
        self.weights = weights
        self.matchPercent = matchPercent
        self.tier = tier
        self.rationale = rationale
        self.tradeoffs = tradeoffs
        self.sources = sources
    }
}

/// The resolved read for a My Path (plan §3, §4). Carries the anchor's TRUE
/// tier plus ranked alternatives. When the anchor can't clear Strong, the
/// engine widens to adjacent paths hunting for a genuine strong match; if none
/// clears after widening, `strongMatchFound` is false and the honest
/// best-available read stands. Never inflated, never stalled.
struct MyPathRead: Equatable {
    let anchor: MyPathMatch
    let alternatives: [MyPathMatch]
    let strongMatchFound: Bool
    let widened: Bool
}
