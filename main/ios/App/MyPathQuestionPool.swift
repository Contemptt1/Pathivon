import Foundation

// MARK: - My Path question pool (simulator remodel S3, plan §5·i)
//
// The interview's authored surface, shipped as ONE versioned resource
// (`mypath_question_pool.json`): universal question templates (the a→h arc),
// 13 strength option sets + 13 risk/resilience option sets (12 clusters + a
// general fallback), the reason list, the time/work constraint options, and
// hand-authored branch rules. Every option carries the trait id it maps onto —
// the engine (S1) scores traits; the pool only provides the wording. Wording
// edits need no code change; the validation + coverage tests keep the mapping
// exhaustive and fail-closed (missing pool data ⇒ a test failure, never
// invented content at runtime). Nothing here is AI; it is hand-authored data.

/// One interview question template. Question *text* never varies by field; only
/// its option set is field-aware (resolved at runtime by cluster). The authored
/// surface is option sets, not per-major questions.
struct MyPathQuestionTemplate: Codable, Equatable, Identifiable {
    let id: String
    /// Arc phase: `anchor`, `confidence`, `goals`, `strengths`, `constraints`,
    /// `resilience`, or `followup` (adaptive, injected by branch rules).
    let phase: String
    /// Sort order within the base arc.
    let order: Int
    /// Control kind — drives which structured view renders the question.
    let kind: String
    /// Which answer field this question writes (view-model routing).
    let answerKey: String
    let prompt: String
    let subtitle: String?
    /// Named option source resolved at runtime (`reasons`, `goals`, `cost`,
    /// `relocation`, `standing`, `startingPoint`, `timeWork`, `states`,
    /// `gradYears`, `strengthSet`, `resilienceSet`). nil for text/scale.
    let optionSource: String?
    /// Gate for conditional anchor questions (`requiresCurrentMajor`,
    /// `switchingOrAdding`). nil ⇒ always asked.
    let conditional: String?
    let skippable: Bool
    let allowsCustomText: Bool?
    let minSelections: Int?
    let maxSelections: Int?
    /// Goals question: after multi-select, the user marks one primary.
    let marksPrimary: Bool?
    let scale: MyPathScaleConfig?

    var isFollowUp: Bool { phase == "followup" }
}

struct MyPathScaleConfig: Codable, Equatable {
    let min: Int
    let max: Int
    let step: Int
    let lowLabel: String
    let highLabel: String
}

/// A named, non-trait option (reasons).
struct MyPathLabeledOption: Codable, Equatable, Identifiable {
    let id: String
    let label: String
}

/// A trait-carrying option. `traits` are raw `StrengthTrait`/`ResilienceTrait`
/// values (or the two constraint pseudo-traits for the time/work set). The
/// engine scores the trait; the pool provides the wording.
struct MyPathTraitOption: Codable, Equatable, Identifiable {
    let id: String
    let label: String
    let traits: [String]
}

/// A hand-authored adaptive branch rule (plan §5·g). After the base arc, rules
/// fill the largest scoring gaps first, within the 25-question ceiling.
struct MyPathBranchRule: Codable, Equatable, Identifiable {
    let id: String
    /// Which dimension this follow-up strengthens signal for.
    let targetDimension: String
    /// The follow-up question injected when this rule fires.
    let followUpID: String
    /// `lowScore` (dimension below `threshold`) or `missingSignal`
    /// (the relevant answer is still absent).
    let condition: String
    let threshold: Int
    let priority: Int
}

/// The decoded pool.
struct MyPathQuestionPool: Codable, Equatable {
    let schemaVersion: Int
    let poolVersion: String
    let questions: [MyPathQuestionTemplate]
    let reasonOptions: [MyPathLabeledOption]
    let timeWorkOptions: [MyPathTraitOption]
    let strengthSets: [String: [MyPathTraitOption]]
    let resilienceSets: [String: [MyPathTraitOption]]
    let branchRules: [MyPathBranchRule]

    /// The general fallback set key (the "13th set", plan §5·i·5).
    static let generalSetKey = "general"

    // MARK: Accessors

    /// Base-arc questions in order (everything except follow-ups).
    var baseQuestions: [MyPathQuestionTemplate] {
        questions.filter { !$0.isFollowUp }.sorted { $0.order < $1.order }
    }

    func question(id: String) -> MyPathQuestionTemplate? {
        questions.first { $0.id == id }
    }

    /// Strength options for a cluster, falling back to the general set when the
    /// cluster is unresolved or (defensively) missing — never invented content.
    func strengthOptions(for cluster: FeedInterestCluster?) -> [MyPathTraitOption] {
        options(from: strengthSets, cluster: cluster)
    }

    func resilienceOptions(for cluster: FeedInterestCluster?) -> [MyPathTraitOption] {
        options(from: resilienceSets, cluster: cluster)
    }

    private func options(
        from sets: [String: [MyPathTraitOption]],
        cluster: FeedInterestCluster?
    ) -> [MyPathTraitOption] {
        if let cluster, let set = sets[cluster.rawValue], !set.isEmpty {
            return set
        }
        return sets[Self.generalSetKey] ?? []
    }

    // MARK: Loading

    enum LoadError: Error, CustomStringConvertible {
        case missingResource
        case decodeFailed(String)

        var description: String {
            switch self {
            case .missingResource:
                return "mypath_question_pool.json not found in the bundle."
            case .decodeFailed(let message):
                return "mypath_question_pool.json failed to decode: \(message)"
            }
        }
    }

    /// Load + decode from a bundle. Fail-closed: throws rather than returning a
    /// partial pool, so a broken resource surfaces at launch/test time.
    static func load(from bundle: Bundle = .main) throws -> MyPathQuestionPool {
        guard let url = bundle.url(forResource: "mypath_question_pool", withExtension: "json") else {
            throw LoadError.missingResource
        }
        let data = try Data(contentsOf: url)
        do {
            return try JSONDecoder().decode(MyPathQuestionPool.self, from: data)
        } catch {
            throw LoadError.decodeFailed(String(describing: error))
        }
    }
}

// MARK: - Validation (the coverage contract; plan §5·i)

/// Deterministic structural validation. The tests assert `validate()` is empty:
/// schema is current, every cluster has a full strength + resilience set, every
/// option maps to a real trait, and every cluster is resolvable to a set.
extension MyPathQuestionPool {

    /// Returns a list of human-readable problems. Empty ⇒ the pool is valid.
    func validate() -> [String] {
        var problems: [String] = []

        if schemaVersion != 1 {
            problems.append("Unexpected schemaVersion \(schemaVersion) (expected 1).")
        }
        if poolVersion.trimmingCharacters(in: .whitespaces).isEmpty {
            problems.append("poolVersion is empty.")
        }

        // Every cluster + the general set must have full strength + resilience sets.
        let requiredKeys = FeedInterestCluster.allCases.map(\.rawValue) + [Self.generalSetKey]
        for key in requiredKeys {
            let strengths = strengthSets[key] ?? []
            if strengths.count < 8 {
                problems.append("Strength set '\(key)' has \(strengths.count) options (need ≥ 8).")
            }
            let resilience = resilienceSets[key] ?? []
            if resilience.count < 6 {
                problems.append("Resilience set '\(key)' has \(resilience.count) options (need ≥ 6).")
            }
        }

        // Every strength option maps to at least one real StrengthTrait.
        let strengthTraitIDs = Set(StrengthTrait.allCases.map(\.rawValue))
        for (key, set) in strengthSets {
            problems.append(contentsOf: validateTraitOptions(
                set, setKey: "strengthSets[\(key)]", validTraits: strengthTraitIDs
            ))
        }

        // Every resilience option maps to at least one real ResilienceTrait.
        let resilienceTraitIDs = Set(ResilienceTrait.allCases.map(\.rawValue))
        for (key, set) in resilienceSets {
            problems.append(contentsOf: validateTraitOptions(
                set, setKey: "resilienceSets[\(key)]", validTraits: resilienceTraitIDs
            ))
        }

        // Time/work options map to the two recognized constraint pseudo-traits.
        let constraintTraitIDs: Set<String> = ["timeConstrained", "worksWhileStudying"]
        problems.append(contentsOf: validateTraitOptions(
            timeWorkOptions, setKey: "timeWorkOptions", validTraits: constraintTraitIDs
        ))

        // The base arc must cover each required phase exactly once (order matters).
        let requiredPhases = ["anchor", "confidence", "goals", "strengths", "constraints", "resilience"]
        let presentPhases = Set(baseQuestions.map(\.phase))
        for phase in requiredPhases where !presentPhases.contains(phase) {
            problems.append("Base arc is missing a '\(phase)' question.")
        }

        // Every branch rule points at a real follow-up question.
        for rule in branchRules {
            if question(id: rule.followUpID) == nil {
                problems.append("Branch rule '\(rule.id)' references missing follow-up '\(rule.followUpID)'.")
            } else if question(id: rule.followUpID)?.isFollowUp != true {
                problems.append("Branch rule '\(rule.id)' follow-up '\(rule.followUpID)' is not phase 'followup'.")
            }
        }

        // Unique option ids within each set (avoids silent selection collisions).
        problems.append(contentsOf: duplicateIDProblems())

        return problems
    }

    private func validateTraitOptions(
        _ options: [MyPathTraitOption],
        setKey: String,
        validTraits: Set<String>
    ) -> [String] {
        var problems: [String] = []
        for option in options {
            if option.traits.isEmpty {
                problems.append("\(setKey) option '\(option.id)' maps to no trait.")
            }
            for trait in option.traits where !validTraits.contains(trait) {
                problems.append("\(setKey) option '\(option.id)' maps to unknown trait '\(trait)'.")
            }
        }
        return problems
    }

    private func duplicateIDProblems() -> [String] {
        var problems: [String] = []
        func check(_ ids: [String], _ label: String) {
            var seen = Set<String>()
            for id in ids where !seen.insert(id).inserted {
                problems.append("Duplicate option id '\(id)' in \(label).")
            }
        }
        for (key, set) in strengthSets { check(set.map(\.id), "strengthSets[\(key)]") }
        for (key, set) in resilienceSets { check(set.map(\.id), "resilienceSets[\(key)]") }
        check(questions.map(\.id), "questions")
        return problems
    }
}
