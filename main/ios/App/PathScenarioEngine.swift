import Foundation

struct RecommendationScores: Codable, Equatable {
    let fit: Int
    let efficiency: Int
    let outcome: Int
    let flexibility: Int
    let switchingFriction: Int
    let total: Int
}

/// A citation attached to a recommendation — "show your work" data.
/// Only sourced facts carry one; the engine's own heuristics never do.
struct SourceCitation: Codable, Equatable, Hashable {
    let label: String      // e.g. "BLS OEWS, May 2025"
    let url: String
    let vintage: String    // data year/period of the underlying source
    let recordId: String   // Datacenter record id — full traceability chain
    let caveat: String?    // required caveat for projections; nil for point facts
}

struct PathRecommendation: Identifiable, Codable, Equatable {
    let id: UUID
    let label: String
    let type: AcademicPathType
    let summary: String
    let scores: RecommendationScores
    let rationale: [String]
    let tradeoffs: [String]
    let nextSteps: [String]
    /// Citations for any sourced facts in the rationale. Empty when no
    /// approved insight matched — the engine never invents a source.
    let sources: [SourceCitation]

    init(
        id: UUID,
        label: String,
        type: AcademicPathType,
        summary: String,
        scores: RecommendationScores,
        rationale: [String],
        tradeoffs: [String],
        nextSteps: [String],
        sources: [SourceCitation] = []
    ) {
        self.id = id
        self.label = label
        self.type = type
        self.summary = summary
        self.scores = scores
        self.rationale = rationale
        self.tradeoffs = tradeoffs
        self.nextSteps = nextSteps
        self.sources = sources
    }

    // Saved scenarios predating citations decode with sources = [].
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        label = try container.decode(String.self, forKey: .label)
        type = try container.decode(AcademicPathType.self, forKey: .type)
        summary = try container.decode(String.self, forKey: .summary)
        scores = try container.decode(RecommendationScores.self, forKey: .scores)
        rationale = try container.decode([String].self, forKey: .rationale)
        tradeoffs = try container.decode([String].self, forKey: .tradeoffs)
        nextSteps = try container.decode([String].self, forKey: .nextSteps)
        sources = try container.decodeIfPresent([SourceCitation].self, forKey: .sources) ?? []
    }
}

struct ComparisonRow: Identifiable, Codable, Equatable {
    let id: UUID
    let title: String
    let currentValue: Int
    let alternateValue: Int
    let winner: String
    let lowerIsBetter: Bool
}

struct PathComparison: Codable, Equatable {
    let currentLabel: String
    let alternateLabel: String
    let winnerLabel: String
    let summary: String
    let rationale: [String]
    let rows: [ComparisonRow]
}

struct PlanAction: Identifiable, Codable, Equatable {
    let id: UUID
    let timing: String
    let title: String
    let detail: String
}

struct PathPlan: Codable, Equatable {
    let title: String
    let summary: String
    let actions: [PlanAction]
}

struct PathScenario: Codable, Equatable {
    let prompt: String
    let primaryRecommendation: PathRecommendation
    let backupRecommendation: PathRecommendation?
    let confidenceLabel: String
    let confidenceValue: Int
    let confidenceSummary: String
    let confidenceReasons: [String]
    let rationale: [String]
    let tradeoffs: [String]
    let comparison: PathComparison
    let plan: PathPlan
}

struct SavedPathScenario: Identifiable, Codable, Equatable {
    let id: UUID
    let title: String
    let primaryPathLabel: String
    let backupPathLabel: String?
    let createdAt: Date
    let scenario: PathScenario
}

struct RecommendationRun: Identifiable, Codable, Equatable {
    let id: UUID
    let engineVersion: String
    let source: RecommendationRunSource
    let startingPoint: AcademicStartingPoint?
    let currentMajor: String?
    let primaryPathLabel: String
    let backupPathLabel: String?
    let confidenceLabel: String
    let confidenceValue: Int
    let createdAt: Date
    let scenario: PathScenario?
}

struct PathScenarioEngine {
    func generateScenario(
        for profile: StudentProfile,
        availableMajors: [String],
        availablePaths: [AcademicPathOption],
        insights: [OccupationInsight] = []
    ) -> PathScenario? {
        guard profile.hasCompletedPathFinderProfile else {
            return nil
        }

        let candidates = buildCandidates(
            profile: profile,
            availableMajors: availableMajors,
            availablePaths: availablePaths
        )

        guard !candidates.isEmpty else {
            return nil
        }

        let scored = candidates
            .map { candidate in
                scoredRecommendation(for: candidate, profile: profile, insights: insights)
            }
            .sorted { lhs, rhs in
                if lhs.scores.total == rhs.scores.total {
                    return lhs.label < rhs.label
                }
                return lhs.scores.total > rhs.scores.total
            }

        guard let primary = scored.first else {
            return nil
        }

        let backup = scored.dropFirst().first
        let comparison = buildComparison(
            profile: profile,
            primary: primary,
            backup: backup,
            candidates: candidates
        )
        let confidenceValue = confidence(primary: primary, backup: backup, profile: profile)
        let scoreSpread = primary.scores.total - (backup?.scores.total ?? max(primary.scores.total - 6, 0))

        return PathScenario(
            prompt: "Given my current situation, should I stay, switch, or explore a secondary path next?",
            primaryRecommendation: primary,
            backupRecommendation: backup,
            confidenceLabel: confidenceLabel(for: confidenceValue),
            confidenceValue: confidenceValue,
            confidenceSummary: confidenceSummary(
                for: confidenceValue,
                primary: primary,
                backup: backup,
                profile: profile
            ),
            confidenceReasons: confidenceReasons(
                for: confidenceValue,
                scoreSpread: scoreSpread,
                primary: primary,
                backup: backup,
                profile: profile
            ),
            rationale: [
                "This recommendation comes from a deterministic score that weighs fit, timing efficiency, outcomes, flexibility, and switching friction together.",
                topLine(for: primary, comparedTo: backup, profile: profile),
                profile.currentMajorValue.isEmpty
                    ? "Because you did not anchor on a current major, the engine leaned more heavily on your starting point, goal, and the paths currently under consideration."
                    : "Your current major was treated as context, not as a default winner. It still had to beat the alternatives on the current rules."
            ],
            tradeoffs: primary.tradeoffs,
            comparison: comparison,
            plan: buildPlan(for: primary, profile: profile)
        )
    }

    func makeSavedScenario(from scenario: PathScenario, profile: StudentProfile) -> SavedPathScenario {
        SavedPathScenario(
            id: UUID(),
            title: [
                scenario.primaryRecommendation.label,
                profile.school.trimmingCharacters(in: .whitespacesAndNewlines)
            ]
            .filter { !$0.isEmpty }
            .joined(separator: " • "),
            primaryPathLabel: scenario.primaryRecommendation.label,
            backupPathLabel: scenario.backupRecommendation?.label,
            createdAt: .now,
            scenario: scenario
        )
    }

    private func buildCandidates(
        profile: StudentProfile,
        availableMajors: [String],
        availablePaths: [AcademicPathOption]
    ) -> [EngineCandidate] {
        var seen = Set<String>()
        var candidates: [EngineCandidate] = []

        func append(_ label: String, type: AcademicPathType, source: String) {
            let normalized = normalizedLabel(label)
            guard !normalized.displayLabel.isEmpty else {
                return
            }

            let key = "\(type.rawValue)::\(normalized.displayLabel.lowercased())"
            guard seen.insert(key).inserted else {
                return
            }

            candidates.append(
                EngineCandidate(
                    label: normalized.displayLabel,
                    subject: normalized.subject,
                    type: normalized.typeOverride ?? type,
                    source: source
                )
            )
        }

        if !profile.currentMajorValue.isEmpty {
            append(profile.currentMajorValue, type: .major, source: "current")
        }
        if !profile.alternateMajor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            append(profile.alternateMajor, type: profile.alternatePathType, source: "alternate")
        }
        for (index, path) in profile.additionalPaths.enumerated() {
            let type = index < profile.additionalPathTypes.count ? profile.additionalPathTypes[index] : .other
            append(path, type: type, source: "additional")
        }

        for fallback in goalAnchoredCandidates(profile: profile, availableMajors: availableMajors) {
            append(fallback, type: .major, source: "goal-fallback")
        }

        for option in availablePaths.prefix(8) where candidates.count < 6 {
            append(option.label, type: option.type, source: "catalog")
        }

        return Array(candidates.prefix(6))
    }

    private func goalAnchoredCandidates(profile: StudentProfile, availableMajors: [String]) -> [String] {
        let orderedMajors = availableMajors.isEmpty ? OnboardingOptions.majors : availableMajors
        let goalKeywords = goalKeywords(for: profile.primaryGoal)

        let matches = orderedMajors.filter { major in
            let lowered = major.lowercased()
            return goalKeywords.contains { lowered.contains($0) }
        }

        if !matches.isEmpty {
            return Array(matches.prefix(4))
        }

        switch profile.primaryGoal {
        case "Maximize salary":
            return ["Computer Science", "Finance", "Mechanical Engineering", "Data Science"]
        case "Improve job stability":
            return ["Nursing", "Accounting", "Teacher Education", "Public Health"]
        case "Graduate on time":
            return ["Business Administration", "Psychology", "Communication", "Information Systems"]
        case "Reduce debt":
            return ["Accounting", "Information Systems", "Teacher Education", "Public Health"]
        case "Prepare for graduate school":
            return ["Biology", "Psychology", "Chemistry", "Political Science"]
        case "Keep options flexible":
            return ["Economics", "Data Science", "Information Systems", "Psychology"]
        case "Enter the workforce quickly":
            return ["Nursing", "Accounting", "Information Systems", "Supply Chain Management"]
        default:
            return ["Psychology", "Business Administration", "Public Health", "Computer Science"]
        }
    }

    private func goalKeywords(for goal: String) -> [String] {
        switch goal {
        case "Maximize salary":
            return ["computer", "software", "finance", "data", "engineering"]
        case "Improve job stability":
            return ["nursing", "accounting", "education", "health", "public"]
        case "Graduate on time":
            return ["business", "communication", "psychology", "information"]
        case "Reduce debt":
            return ["accounting", "information", "education", "health"]
        case "Prepare for graduate school":
            return ["biology", "chemistry", "psychology", "political"]
        case "Keep options flexible":
            return ["economics", "data", "information", "business"]
        case "Enter the workforce quickly":
            return ["nursing", "accounting", "information", "supply"]
        default:
            return ["psychology", "business", "health", "computer"]
        }
    }

    private func scoredRecommendation(
        for candidate: EngineCandidate,
        profile: StudentProfile,
        insights: [OccupationInsight] = []
    ) -> PathRecommendation {
        let attributes = attributes(for: candidate)
        let fit = fitScore(for: candidate, profile: profile, attributes: attributes)
        let efficiency = efficiencyScore(for: candidate, profile: profile, attributes: attributes)
        let outcome = outcomeScore(for: candidate, profile: profile, attributes: attributes)
        let flexibility = flexibilityScore(for: candidate, profile: profile, attributes: attributes)
        let friction = switchingFriction(for: candidate, profile: profile, attributes: attributes)
        let total = min(
            100,
            max(
                0,
                Int(
                    Double(fit) * 0.30 +
                    Double(efficiency) * 0.25 +
                    Double(outcome) * 0.20 +
                    Double(flexibility) * 0.15 +
                    Double(100 - friction) * 0.10
                )
            )
        )

        // "Show your work": attach sourced market context when an approved
        // Datacenter insight matches this candidate's subject. Fail closed —
        // no matching insight means no number and no citation; the heuristic
        // rationale below is visibly the model's reasoning, not sourced data.
        var sourcedRationale: [String] = []
        var sourcedTradeoffs: [String] = []
        var citations: [SourceCitation] = []
        if let insight = OccupationInsightService.match(subject: candidate.label, in: insights),
           let topOccupation = insight.occupations.first {
            if let wage = topOccupation.medianWage {
                sourcedRationale.append(
                    "Sourced market context: the largest related occupation, \(topOccupation.title), had a median annual wage of $\(Int(wage.value).formatted()) (\(wage.sourceLabel))."
                )
                citations.append(
                    SourceCitation(label: wage.sourceLabel, url: wage.sourceUrl, vintage: wage.vintage, recordId: wage.recordId, caveat: nil)
                )
            }
            if let projection = topOccupation.projection, let growth = projection.growthPct {
                sourcedRationale.append(
                    "Sourced outlook: \(topOccupation.title) employment is projected to change \(growth >= 0 ? "+" : "")\(growth)% over \(projection.period) (\(projection.sourceLabel))."
                )
                sourcedTradeoffs.append(projection.requiredCaveat)
                citations.append(
                    SourceCitation(
                        label: projection.sourceLabel,
                        url: projection.sourceUrl,
                        vintage: projection.vintage,
                        recordId: projection.recordId,
                        caveat: projection.requiredCaveat
                    )
                )
            }
        }

        return PathRecommendation(
            id: UUID(),
            label: candidate.label,
            type: candidate.type,
            summary: summary(for: candidate, profile: profile, total: total),
            scores: RecommendationScores(
                fit: fit,
                efficiency: efficiency,
                outcome: outcome,
                flexibility: flexibility,
                switchingFriction: friction,
                total: total
            ),
            rationale: rationale(for: candidate, profile: profile, attributes: attributes, total: total) + sourcedRationale,
            tradeoffs: tradeoffs(for: candidate, profile: profile, attributes: attributes) + sourcedTradeoffs,
            nextSteps: nextSteps(for: candidate, profile: profile),
            sources: citations
        )
    }

    private func buildComparison(
        profile: StudentProfile,
        primary: PathRecommendation,
        backup: PathRecommendation?,
        candidates: [EngineCandidate]
    ) -> PathComparison {
        let currentCandidate = candidates.first { $0.source == "current" }
        let alternateCandidate = candidates.first { $0.source == "alternate" }

        let left = currentCandidate.map { scoredRecommendation(for: $0, profile: profile) } ?? primary
        let right = alternateCandidate.map { scoredRecommendation(for: $0, profile: profile) } ?? backup ?? primary
        let winner = left.scores.total >= right.scores.total ? left.label : right.label

        let rows = [
            ComparisonRow(
                id: UUID(),
                title: "Fit",
                currentValue: left.scores.fit,
                alternateValue: right.scores.fit,
                winner: left.scores.fit >= right.scores.fit ? left.label : right.label,
                lowerIsBetter: false
            ),
            ComparisonRow(
                id: UUID(),
                title: "Efficiency",
                currentValue: left.scores.efficiency,
                alternateValue: right.scores.efficiency,
                winner: left.scores.efficiency >= right.scores.efficiency ? left.label : right.label,
                lowerIsBetter: false
            ),
            ComparisonRow(
                id: UUID(),
                title: "Outcome",
                currentValue: left.scores.outcome,
                alternateValue: right.scores.outcome,
                winner: left.scores.outcome >= right.scores.outcome ? left.label : right.label,
                lowerIsBetter: false
            ),
            ComparisonRow(
                id: UUID(),
                title: "Flexibility",
                currentValue: left.scores.flexibility,
                alternateValue: right.scores.flexibility,
                winner: left.scores.flexibility >= right.scores.flexibility ? left.label : right.label,
                lowerIsBetter: false
            ),
            ComparisonRow(
                id: UUID(),
                title: "Switching friction",
                currentValue: left.scores.switchingFriction,
                alternateValue: right.scores.switchingFriction,
                winner: left.scores.switchingFriction <= right.scores.switchingFriction ? left.label : right.label,
                lowerIsBetter: true
            )
        ]

        return PathComparison(
            currentLabel: left.label,
            alternateLabel: right.label,
            winnerLabel: winner,
            summary: comparisonSummary(
                winner: winner,
                left: left,
                right: right,
                profile: profile
            ),
            rationale: [
                comparisonLeadRationale(winner: winner, left: left, right: right),
                "Treat this as a tradeoff readout, not a life verdict. Lower switching friction is better, while higher scores are better on the other dimensions."
            ],
            rows: rows
        )
    }

    private func buildPlan(for recommendation: PathRecommendation, profile: StudentProfile) -> PathPlan {
        let title = "Next steps for \(recommendation.label)"

        let actions: [PlanAction]
        let summary: String
        switch profile.academicStartingPoint {
        case .switchingMajor:
            summary = "Start by proving the switch is worth the disruption, then only commit harder once the credit map, workload, and signal still make sense."
            actions = [
                PlanAction(id: UUID(), timing: "This week", title: "Map the real switch cost", detail: "Meet with advising and map which completed credits still count if you move toward \(recommendation.label), so the disruption is measured instead of guessed."),
                PlanAction(id: UUID(), timing: "Before registration", title: "Test the path with one controlled move", detail: "Choose one course or experience that validates the switch without overcommitting the whole semester."),
                PlanAction(id: UUID(), timing: "This semester", title: "Earn proof that the switch is paying off", detail: "Add one project, club, lab, or internship signal that makes the move toward \(recommendation.label) visible and useful.")
            ]
        case .addingSecondaryPath:
            summary = "Start by proving the add-on path fits cleanly beside your current direction, then only invest more once it is clearly expanding your option set."
            actions = [
                PlanAction(id: UUID(), timing: "This week", title: "Prove it fits cleanly", detail: "Confirm that \(recommendation.label) fits alongside your primary path without creating avoidable delay or overload."),
                PlanAction(id: UUID(), timing: "Before registration", title: "Take one real entry step", detail: "Add one minor, certificate, or elective course that moves the secondary path from idea to reality."),
                PlanAction(id: UUID(), timing: "This semester", title: "Show that it changes your options", detail: "Use one resume line, project, or portfolio signal to prove why the added path matters.")
            ]
        case .undecided:
            summary = "Start by pressure-testing the top option, then use one real signal to cut weaker paths instead of waiting for certainty to appear on its own."
            actions = [
                PlanAction(id: UUID(), timing: "This week", title: "Pressure-test the leading option", detail: "Talk to one advisor, mentor, or upperclassman about what \(recommendation.label) actually looks like in practice."),
                PlanAction(id: UUID(), timing: "Before registration", title: "Sample without locking yourself in", detail: "Choose one course or experience that gives you a real signal on fit before you make a bigger commitment."),
                PlanAction(id: UUID(), timing: "This semester", title: "Cut weak options with evidence", detail: "Use grades, workload, and energy level to decide whether to stay, switch, or move another backup higher.")
            ]
        default:
            summary = "Start by verifying that the recommendation still fits your goal and timeline, then turn it into visible forward motion instead of passive agreement."
            actions = [
                PlanAction(id: UUID(), timing: "This week", title: "Verify the path is still worth backing", detail: "Confirm that \(recommendation.label) still supports your goal, timeline, and current constraints."),
                PlanAction(id: UUID(), timing: "Before registration", title: "Turn the recommendation into a schedule", detail: "Choose the next two courses or experiences that most directly move this path forward."),
                PlanAction(id: UUID(), timing: "This semester", title: "Create visible traction", detail: "Build one project, internship lead, or faculty connection that makes this direction stronger and easier to defend.")
            ]
        }

        return PathPlan(
            title: title,
            summary: summary,
            actions: actions
        )
    }

    private func confidence(primary: PathRecommendation, backup: PathRecommendation?, profile: StudentProfile) -> Int {
        let spread = primary.scores.total - (backup?.scores.total ?? max(primary.scores.total - 6, 0))
        let base = 58 + min(max(spread, 0), 18)
        let completenessBonus = profile.currentMajorValue.isEmpty ? 0 : 6
        return min(88, max(52, base + completenessBonus))
    }

    private func confidenceLabel(for value: Int) -> String {
        switch value {
        case 80...:
            return "High confidence"
        case 68...:
            return "Moderate confidence"
        default:
            return "Directional confidence"
        }
    }

    private func confidenceSummary(
        for value: Int,
        primary: PathRecommendation,
        backup: PathRecommendation?,
        profile: StudentProfile
    ) -> String {
        let backupLabel = backup?.label ?? "the next-best option"
        switch value {
        case 80...:
            return "\(primary.label) has a clear lead over \(backupLabel), and your current profile gives the model enough signal to treat the recommendation as relatively stable."
        case 68...:
            return "\(primary.label) is still leading, but the edge is meaningful rather than overwhelming. The recommendation is solid, though new information could still move the ranking."
        default:
            return "\(primary.label) is a directional call, not a locked answer. The model sees a lead, but your profile still leaves enough uncertainty that the recommendation should be pressure-tested."
        }
    }

    private func confidenceReasons(
        for value: Int,
        scoreSpread: Int,
        primary: PathRecommendation,
        backup: PathRecommendation?,
        profile: StudentProfile
    ) -> [String] {
        var reasons: [String] = []

        if scoreSpread >= 10 {
            reasons.append("\(primary.label) has a clear score margin over \(backup?.label ?? "the backup path"), which makes the lead harder to overturn with small changes.")
        } else if scoreSpread >= 5 {
            reasons.append("The recommendation has a real score edge, but it is still close enough that one new constraint or datapoint could narrow the gap.")
        } else {
            reasons.append("The recommendation is leading by a narrow margin, so the comparison should be treated as directional rather than settled.")
        }

        if profile.currentMajorValue.isEmpty {
            reasons.append("Because there is no current-major anchor, the model is relying more heavily on your starting point, goal, and option set than on existing path momentum.")
        } else {
            reasons.append("Your current major adds useful context, which makes switching friction and path continuity easier to judge.")
        }

        switch profile.academicStartingPoint {
        case .undecided:
            reasons.append("An undecided starting point naturally lowers certainty because the model is comparing exploratory options instead of a fully committed baseline.")
        case .switchingMajor:
            reasons.append("Because a switch is on the table, the model is explicitly balancing upside against disruption instead of simply rewarding higher upside.")
        case .addingSecondaryPath:
            reasons.append("Secondary paths are usually easier to test, which strengthens confidence when the recommendation wins without demanding a full reset.")
        case .declaredMajor:
            reasons.append("A declared-major starting point gives the engine a stronger baseline for judging whether staying put or changing course is actually worth it.")
        case .none:
            break
        }

        if value < 68 {
            reasons.append("This is the kind of recommendation that should be validated with one course, advising conversation, or real-world signal before heavier commitment.")
        }

        return Array(reasons.prefix(3))
    }

    private func topLine(for primary: PathRecommendation, comparedTo backup: PathRecommendation?, profile: StudentProfile) -> String {
        if let backup {
            return "\(primary.label) came out ahead of \(backup.label) once your goal, timing, and switching friction were weighed together."
        }

        if profile.currentMajorValue.isEmpty {
            return "\(primary.label) is the strongest first path to test from where you are right now."
        }

        return "\(primary.label) is the strongest next move for your current profile."
    }

    private func fitScore(for candidate: EngineCandidate, profile: StudentProfile, attributes: PathAttributes) -> Int {
        var score = 52

        if profile.currentMajorValue.caseInsensitiveCompare(candidate.label) == .orderedSame {
            score += 18
        }
        if profile.alternateMajor.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(candidate.label) == .orderedSame {
            score += 16
        }

        switch profile.academicStartingPoint {
        case .declaredMajor:
            if candidate.source == "current" { score += 12 }
        case .switchingMajor:
            if candidate.source == "alternate" { score += 14 }
        case .addingSecondaryPath:
            if candidate.type != .major { score += 18 }
        case .undecided:
            if attributes.flexibility >= 70 { score += 12 }
        case .none:
            break
        }

        switch profile.primaryGoal {
        case "Maximize salary":
            score += attributes.outcome / 10
        case "Improve job stability":
            score += attributes.stability / 10
        case "Prepare for graduate school":
            score += attributes.gradPrep / 10
        case "Keep options flexible":
            score += attributes.flexibility / 10
        default:
            score += 6
        }

        return min(100, max(30, score))
    }

    private func efficiencyScore(for candidate: EngineCandidate, profile: StudentProfile, attributes: PathAttributes) -> Int {
        var score = 58 + attributes.speed / 6

        if candidate.source == "current" {
            score += 22
        } else if candidate.type != .major {
            score += 16
        }

        if profile.standing.contains("Senior") || profile.standing.contains("Fifth-year") {
            if candidate.type == .major && candidate.source != "current" {
                score -= 20
            }
        } else if profile.standing.contains("First year") || profile.standing.contains("Sophomore") {
            if candidate.type == .major && candidate.source != "current" {
                score += 6
            }
        }

        if profile.costSensitivity == .high {
            score += candidate.type == .major && candidate.source != "current" ? -10 : 8
        }

        return min(100, max(25, score))
    }

    private func outcomeScore(for candidate: EngineCandidate, profile: StudentProfile, attributes: PathAttributes) -> Int {
        var score = 48 + attributes.outcome / 5

        switch profile.primaryGoal {
        case "Maximize salary":
            score += attributes.outcome / 6
        case "Improve job stability":
            score += attributes.stability / 6
        case "Enter the workforce quickly":
            score += attributes.speed / 6
        case "Prepare for graduate school":
            score += attributes.gradPrep / 6
        default:
            score += attributes.flexibility / 8
        }

        return min(100, max(30, score))
    }

    private func flexibilityScore(for candidate: EngineCandidate, profile: StudentProfile, attributes: PathAttributes) -> Int {
        var score = 46 + attributes.flexibility / 4
        if profile.primaryGoal == "Keep options flexible" {
            score += 12
        }
        if candidate.type != .major {
            score += 10
        }
        if profile.isOpenToAnywhereInUS {
            score += attributes.locationFlexibility / 10
        }
        // willingToRelocate adjustment: location flexibility is a signal, not certainty.
        // Open to relocating → geographic optionality amplifies paths with broad market reach.
        // Not willing to relocate → paths with strong local availability rank higher;
        //   paths concentrated in specific metros carry hidden risk for local-only searchers.
        switch profile.willingToRelocate {
        case .yes:
            score += attributes.locationFlexibility / 14
        case .no:
            if attributes.locationFlexibility >= 78 {
                score += 5
            } else if attributes.locationFlexibility < 65 {
                score -= 4
            }
        case .maybe, .none:
            break
        }
        return min(100, max(25, score))
    }

    private func switchingFriction(for candidate: EngineCandidate, profile: StudentProfile, attributes: PathAttributes) -> Int {
        var friction = 38

        if candidate.source == "current" {
            friction = 8
        } else if candidate.type != .major {
            friction = 22
        } else {
            friction += max(0, 30 - attributes.speed / 3)
        }

        if profile.standing.contains("Senior") || profile.standing.contains("Fifth-year") {
            friction += candidate.type == .major && candidate.source != "current" ? 18 : 4
        }

        if profile.costSensitivity == .high && candidate.source != "current" {
            friction += 8
        }

        return min(95, max(5, friction))
    }

    private func summary(for candidate: EngineCandidate, profile: StudentProfile, total: Int) -> String {
        switch profile.academicStartingPoint {
        case .switchingMajor:
            return "\(candidate.label) is leading because it preserves more upside without making the switch cost disproportionate to the gain."
        case .addingSecondaryPath:
            return "\(candidate.label) is leading because it adds useful upside without forcing a full reset of your primary path."
        case .undecided:
            return "\(candidate.label) is the strongest first path to test because it stays credible on fit, flexibility, and manageable next steps."
        default:
            return "\(candidate.label) is the strongest current move because it is creating the best overall balance across the scoring model right now."
        }
    }

    private func rationale(for candidate: EngineCandidate, profile: StudentProfile, attributes: PathAttributes, total: Int) -> [String] {
        var bullets = [
            "\(candidate.label) finished with an overall score of \(total) after fit, timing efficiency, outcomes, flexibility, and switching friction were blended together.",
            strongestDimensionReadout(for: candidate, attributes: attributes)
        ]

        switch profile.primaryGoal {
        case "Maximize salary":
            bullets.append("Because your goal emphasizes upside, the engine is giving extra weight to paths with stronger outcome potential and room to scale.")
        case "Graduate on time":
            bullets.append("Because your goal emphasizes graduating on time, the engine is rewarding lower-disruption moves and penalizing paths that add avoidable drag.")
        case "Keep options flexible":
            bullets.append("Because your goal emphasizes optionality, broader and more transferable paths are gaining weight over narrower bets.")
        case "Reduce debt":
            bullets.append("Because cost pressure matters here, the engine is discounting options that are likely to add credits, delay, or unnecessary reset risk.")
        case "Enter the workforce quickly":
            bullets.append("Because speed matters here, the engine is rewarding options that can create faster traction without needing a full rebuild.")
        default:
            bullets.append("Your goal still matters, but the engine is also protecting against timing drag and path friction.")
        }

        return bullets
    }

    private func tradeoffs(for candidate: EngineCandidate, profile: StudentProfile, attributes: PathAttributes) -> [String] {
        var bullets: [String] = []

        if attributes.workload >= 75 {
            bullets.append("The upside here likely comes with a heavier workload than your lower-friction options, so this is not a free upgrade.")
        }
        if candidate.type == .major && candidate.source != "current" {
            bullets.append("A full major shift creates more advising, sequencing, and timing risk than either staying put or testing a smaller secondary move.")
        }
        if candidate.type != .major {
            bullets.append("A secondary path is easier to test and usually less disruptive, but the upside can be narrower than a full major move.")
        }
        if profile.costSensitivity == .high {
            bullets.append("Because cost sensitivity is high, any added credits, delay, or reset cost counts more heavily against this option.")
        }

        if profile.willingToRelocate == .no && attributes.locationFlexibility < 65 {
            bullets.append("Because you are not planning to relocate, paths where job opportunities tend to concentrate in specific cities carry more execution risk for you specifically.")
        }

        if bullets.isEmpty {
            bullets.append("The main tradeoff here is whether the extra upside is strong enough to justify the extra complexity it introduces.")
        }

        return bullets
    }

    private func nextSteps(for candidate: EngineCandidate, profile: StudentProfile) -> [String] {
        switch profile.academicStartingPoint {
        case .switchingMajor:
            return [
                "Map exactly which completed credits still count if you move toward \(candidate.label), so the switch cost stops being hypothetical.",
                "Take one course, project, or experience that pressure-tests the switch before you commit the full academic plan.",
                "Ask one advisor or mentor where the usual friction points show up so you can separate real drag from imagined drag."
            ]
        case .addingSecondaryPath:
            return [
                "Confirm that the add-on path fits your current degree map without creating avoidable delay or overload.",
                "Reserve one minor, certificate, or elective step tied to \(candidate.label) so the path becomes real instead of theoretical.",
                "Use one project or experience to prove the added path actually changes your option set."
            ]
        case .undecided:
            return [
                "Treat \(candidate.label) as the first path to pressure-test, not as a permanent identity decision.",
                "Take one course, conversation, or experience that gives you a real signal on fit instead of another abstract opinion.",
                "Reassess after one real datapoint so you are cutting weak options with evidence, not vibes."
            ]
        default:
            return [
                "Confirm next-term sequencing for \(candidate.label) before registration closes so the recommendation can actually be executed cleanly.",
                "Choose one class and one experience that reinforce the recommendation instead of scattering effort across too many directions.",
                "Check again at the next real semester checkpoint to confirm the path is still supporting your goal."
            ]
        }
    }

    private func comparisonSummary(
        winner: String,
        left: PathRecommendation,
        right: PathRecommendation,
        profile: StudentProfile
    ) -> String {
        let loser = winner == left.label ? right.label : left.label

        switch profile.academicStartingPoint {
        case .switchingMajor:
            return "\(winner) is leading because the expected upside currently looks worth more than the added switch friction compared with \(loser)."
        case .addingSecondaryPath:
            return "\(winner) is leading because it adds more useful upside with less disruption than \(loser)."
        case .undecided:
            return "\(winner) is leading because it looks like the stronger path to test first without closing off as much flexibility as \(loser)."
        default:
            return "\(winner) is leading because it currently creates the stronger overall balance of fit, timing, and outcome tradeoffs than \(loser)."
        }
    }

    private func comparisonLeadRationale(
        winner: String,
        left: PathRecommendation,
        right: PathRecommendation
    ) -> String {
        let loser = winner == left.label ? right.label : left.label
        let winnerScores = winner == left.label ? left.scores : right.scores

        return "\(winner) is ahead because it is currently converting your priorities into a stronger mix of fit (\(winnerScores.fit)), efficiency (\(winnerScores.efficiency)), and outcome strength (\(winnerScores.outcome)) than \(loser)."
    }

    private func strongestDimensionReadout(
        for candidate: EngineCandidate,
        attributes: PathAttributes
    ) -> String {
        let ranked = [
            ("outcome potential", attributes.outcome),
            ("flexibility", attributes.flexibility),
            ("stability", attributes.stability),
            ("graduate-school readiness", attributes.gradPrep),
            ("speed to traction", attributes.speed)
        ]
        .sorted { $0.1 > $1.1 }

        let strongest = ranked[0]
        let second = ranked[1]
        return "Its strongest support is coming from \(strongest.0) (\(strongest.1)) and \(second.0) (\(second.1)) under the current rules."
    }

    private func attributes(for candidate: EngineCandidate) -> PathAttributes {
        let subject = candidate.subject.lowercased()

        if subject.contains("computer") || subject.contains("software") || subject.contains("cyber") || subject.contains("data") || subject.contains("artificial intelligence") {
            return PathAttributes(outcome: 90, flexibility: 82, workload: 82, speed: 60, stability: 78, gradPrep: 70, locationFlexibility: 88)
        }
        if subject.contains("finance") || subject.contains("accounting") || subject.contains("business") || subject.contains("marketing") || subject.contains("supply chain") || subject.contains("information systems") {
            return PathAttributes(outcome: 82, flexibility: 80, workload: 65, speed: 76, stability: 76, gradPrep: 60, locationFlexibility: 84)
        }
        if subject.contains("nursing") || subject.contains("public health") || subject.contains("health") || subject.contains("medicine") || subject.contains("biology") {
            return PathAttributes(outcome: 78, flexibility: 62, workload: 80, speed: 58, stability: 88, gradPrep: 82, locationFlexibility: 70)
        }
        if subject.contains("engineering") {
            return PathAttributes(outcome: 88, flexibility: 72, workload: 84, speed: 56, stability: 82, gradPrep: 72, locationFlexibility: 78)
        }
        if subject.contains("psychology") || subject.contains("political") || subject.contains("public policy") || subject.contains("communication") || subject.contains("education") {
            return PathAttributes(outcome: 64, flexibility: 74, workload: 58, speed: 74, stability: 72, gradPrep: 76, locationFlexibility: 68)
        }
        if subject.contains("design") || subject.contains("art") || subject.contains("music") || subject.contains("journalism") || subject.contains("media") {
            return PathAttributes(outcome: 58, flexibility: 68, workload: 66, speed: 72, stability: 52, gradPrep: 58, locationFlexibility: 60)
        }
        if candidate.type == .minor || candidate.type == .certificate {
            return PathAttributes(outcome: 60, flexibility: 82, workload: 46, speed: 86, stability: 64, gradPrep: 56, locationFlexibility: 72)
        }

        return PathAttributes(outcome: 66, flexibility: 70, workload: 62, speed: 72, stability: 66, gradPrep: 60, locationFlexibility: 68)
    }

    private func normalizedLabel(_ label: String) -> (displayLabel: String, subject: String, typeOverride: AcademicPathType?) {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowered = trimmed.lowercased()

        let prefixes: [(String, AcademicPathType?)] = [
            ("alternative major in ", .major),
            ("double major in ", .major),
            ("minor in ", .minor),
            ("certificate in ", .certificate),
            ("concentration in ", .concentration),
            ("graduate path in ", .graduate)
        ]

        for (prefix, type) in prefixes {
            if lowered.hasPrefix(prefix) {
                let index = trimmed.index(trimmed.startIndex, offsetBy: prefix.count)
                let subject = String(trimmed[index...]).trimmingCharacters(in: .whitespacesAndNewlines)
                return (trimmed, subject, type)
            }
        }

        if lowered == "pre-law track" {
            return (trimmed, "Law", .preProfessional)
        }
        if lowered == "pre-med track" {
            return (trimmed, "Medicine", .preProfessional)
        }

        return (trimmed, trimmed, nil)
    }
}

private struct EngineCandidate {
    let label: String
    let subject: String
    let type: AcademicPathType
    let source: String
}

private struct PathAttributes {
    let outcome: Int
    let flexibility: Int
    let workload: Int
    let speed: Int
    let stability: Int
    let gradPrep: Int
    let locationFlexibility: Int
}

// MARK: - My Path scoring (simulator remodel S1, plan §4)
//
// EXTENDS the deterministic core above — it is not replaced or wrapped. The
// five inherited dimensions are computed by the same private methods; three new
// dimensions (strengths-fit, risk-resilience, constraint-fit) are added here.
// All hand-authored rules: no randomness, no dates, no LLM anywhere. Fail-
// closed: missing data yields a neutral dimension, never an invented number,
// and citations attach only where a real approved insight matched.
extension PathScenarioEngine {

    /// Score a single candidate path across all eight dimensions and compute
    /// the weighted match % + tier from the interview's goal weight vector.
    func evaluateMyPath(
        candidate: MyPathCandidate,
        profile: StudentProfile,
        interview: MyPathInterviewData,
        insights: [OccupationInsight] = []
    ) -> MyPathMatch {
        let normalized = normalizedLabel(candidate.label)
        let engineCandidate = EngineCandidate(
            label: normalized.displayLabel,
            subject: normalized.subject,
            type: normalized.typeOverride ?? candidate.type,
            source: candidate.source
        )
        let attrs = attributes(for: engineCandidate)

        // Five inherited dimensions — the untouched deterministic core.
        let fit = fitScore(for: engineCandidate, profile: profile, attributes: attrs)
        let efficiency = efficiencyScore(for: engineCandidate, profile: profile, attributes: attrs)
        let outcome = outcomeScore(for: engineCandidate, profile: profile, attributes: attrs)
        let flexibility = flexibilityScore(for: engineCandidate, profile: profile, attributes: attrs)
        let friction = switchingFriction(for: engineCandidate, profile: profile, attributes: attrs)

        // Three new dimensions.
        let cluster = MajorTaxonomy.cluster(for: engineCandidate.subject, insights: insights)
        let strengthsFit = strengthsFitScore(cluster: cluster, interview: interview)
        let riskResilience = riskResilienceScore(cluster: cluster, interview: interview)
        let constraintFit = constraintFitScore(
            candidate: engineCandidate,
            attributes: attrs,
            profile: profile,
            interview: interview
        )

        let dimensions = MyPathDimensionScores(
            fit: fit,
            efficiency: efficiency,
            outcome: outcome,
            flexibility: flexibility,
            switchingFriction: friction,
            strengthsFit: strengthsFit,
            riskResilience: riskResilience,
            constraintFit: constraintFit
        )

        let weights = MyPathWeighting.weightVector(
            goals: interview.goalSelections,
            primary: interview.primaryGoal
        )
        let matchPercent = weights.match(for: dimensions)
        let tier = MatchTier(percent: matchPercent)

        let sourced = myPathSourcedContext(subject: engineCandidate.label, insights: insights)

        return MyPathMatch(
            label: engineCandidate.label,
            type: engineCandidate.type,
            cluster: cluster,
            dimensions: dimensions,
            weights: weights,
            matchPercent: matchPercent,
            tier: tier,
            rationale: myPathRationale(
                candidate: engineCandidate,
                dimensions: dimensions,
                cluster: cluster,
                interview: interview
            ) + sourced.rationale,
            tradeoffs: myPathTradeoffs(dimensions: dimensions) + sourced.tradeoffs,
            sources: sourced.citations
        )
    }

    /// Widen-then-honest resolution (plan §3, §4). Scores the anchor; if it
    /// can't clear Strong, widens to adjacent paths hunting for a genuine strong
    /// match. The anchor always carries its TRUE tier — never inflated. If
    /// nothing clears the bar after widening, the best-available read stands
    /// with `strongMatchFound == false`. The user is never stalled or looped.
    func resolveMyPathRead(
        profile: StudentProfile,
        interview: MyPathInterviewData,
        anchor: MyPathCandidate,
        providedAlternatives: [MyPathCandidate] = [],
        insights: [OccupationInsight] = []
    ) -> MyPathRead {
        let anchorMatch = evaluateMyPath(
            candidate: anchor,
            profile: profile,
            interview: interview,
            insights: insights
        )

        var alternativeMatches = providedAlternatives.map {
            evaluateMyPath(candidate: $0, profile: profile, interview: interview, insights: insights)
        }

        var widened = false
        if anchorMatch.tier != .strong, let cluster = anchorMatch.cluster {
            widened = true
            let anchorKey = OccupationInsightService.normalize(anchor.label)
            let adjacent = ClusterAdjacency.adjacentCandidates(for: cluster)
                .filter { OccupationInsightService.normalize($0.label) != anchorKey }
                .map { evaluateMyPath(candidate: $0, profile: profile, interview: interview, insights: insights) }
            alternativeMatches.append(contentsOf: adjacent)
        }

        // Deduplicate by normalized label, exclude the anchor, rank
        // deterministically (match desc, then label asc for stable ties).
        var seen: Set<String> = [OccupationInsightService.normalize(anchor.label)]
        var ranked: [MyPathMatch] = []
        let ordered = alternativeMatches.sorted { lhs, rhs in
            if lhs.matchPercent == rhs.matchPercent {
                return lhs.label < rhs.label
            }
            return lhs.matchPercent > rhs.matchPercent
        }
        for match in ordered {
            let key = OccupationInsightService.normalize(match.label)
            if seen.insert(key).inserted {
                ranked.append(match)
            }
        }

        let strongMatchFound = anchorMatch.tier == .strong || ranked.contains { $0.tier == .strong }

        return MyPathRead(
            anchor: anchorMatch,
            alternatives: ranked,
            strongMatchFound: strongMatchFound,
            widened: widened
        )
    }

    // MARK: New dimension scoring

    /// Strengths-fit — mean weight of the user's selected strength traits
    /// against the candidate's cluster profile. Fail-closed neutral (50) when
    /// the cluster is unresolved or the user selected no strengths. The bundled
    /// insights export has no skill descriptors, so this is grounded on cluster
    /// trait tables only — never on invented per-path skill data.
    private func strengthsFitScore(cluster: FeedInterestCluster?, interview: MyPathInterviewData) -> Int {
        guard let cluster, !interview.strengthSelections.isEmpty else { return 50 }
        let weights = interview.strengthSelections.map { ClusterStrengthProfile.weight($0, in: cluster) }
        let mean = Double(weights.reduce(0, +)) / Double(weights.count)
        return min(100, max(0, Int(mean.rounded())))
    }

    /// Risk-resilience — mean weight of the user's selected resilience traits
    /// against how much the candidate's field leans on them. Framed as
    /// resilience, never doom. Fail-closed neutral (50) when unresolved/empty.
    private func riskResilienceScore(cluster: FeedInterestCluster?, interview: MyPathInterviewData) -> Int {
        guard let cluster, !interview.resilienceSelections.isEmpty else { return 50 }
        let weights = interview.resilienceSelections.map { ClusterResilienceProfile.weight($0, in: cluster) }
        let mean = Double(weights.reduce(0, +)) / Double(weights.count)
        return min(100, max(0, Int(mean.rounded())))
    }

    /// Constraint-fit — starts at a neutral-positive baseline and subtracts
    /// where the path's demands conflict with the user's cost / relocation /
    /// time constraints. Absent constraints ⇒ no penalty (plan §2: neutral when
    /// absent). Interview answers take precedence over the profile's values.
    private func constraintFitScore(
        candidate: EngineCandidate,
        attributes: PathAttributes,
        profile: StudentProfile,
        interview: MyPathInterviewData
    ) -> Int {
        var score = 80

        let cost = interview.constraints.costSensitivity ?? profile.costSensitivity
        let relocate = interview.constraints.willingToRelocate ?? profile.willingToRelocate
        let isStay = candidate.source == "anchor" || candidate.source == "current"
        let isMajorSwitch = candidate.type == .major && !isStay

        switch cost {
        case .high:
            if isMajorSwitch { score -= 25 }
            if isStay { score += 5 }                       // staying is the cheap move
            if attributes.gradPrep >= 78 { score -= 8 }    // grad-heavy paths add cost
        case .medium:
            if isMajorSwitch { score -= 12 }
        case .low, .none:
            break
        }

        if relocate == .no {
            if attributes.locationFlexibility < 65 {
                score -= 20
            } else if attributes.locationFlexibility < 78 {
                score -= 8
            }
        }

        if interview.constraints.timeConstrained == true && attributes.workload >= 78 {
            score -= 18
        }
        if interview.constraints.worksWhileStudying == true && attributes.workload >= 78 {
            score -= 12
        }

        return min(100, max(20, score))
    }

    // MARK: Rationale / tradeoffs (the engine's own reasoning — never cited)

    private func myPathRationale(
        candidate: EngineCandidate,
        dimensions: MyPathDimensionScores,
        cluster: FeedInterestCluster?,
        interview: MyPathInterviewData
    ) -> [String] {
        var lines: [String] = [
            "This read blends eight deterministic dimensions weighted by the goals you told us mattered most."
        ]

        let ranked: [(String, Int)] = [
            ("fit", dimensions.fit),
            ("timing efficiency", dimensions.efficiency),
            ("outcomes", dimensions.outcome),
            ("flexibility", dimensions.flexibility),
            ("low switching friction", dimensions.switchingEase),
            ("strengths-fit", dimensions.strengthsFit),
            ("risk-resilience", dimensions.riskResilience),
            ("constraint-fit", dimensions.constraintFit)
        ].sorted { $0.1 > $1.1 }

        lines.append(
            "\(candidate.label) draws its strongest support from \(ranked[0].0) (\(ranked[0].1)) and \(ranked[1].0) (\(ranked[1].1))."
        )

        if !interview.strengthSelections.isEmpty, cluster != nil {
            lines.append(
                "Your selected strengths were scored against what this field actually leans on, which is what moves strengths-fit."
            )
        }

        return lines
    }

    private func myPathTradeoffs(dimensions: MyPathDimensionScores) -> [String] {
        var lines: [String] = []
        let weakest: [(String, Int)] = [
            ("strengths-fit", dimensions.strengthsFit),
            ("risk-resilience", dimensions.riskResilience),
            ("constraint-fit", dimensions.constraintFit),
            ("switching friction", dimensions.switchingEase)
        ].sorted { $0.1 < $1.1 }

        if weakest[0].1 < 50 {
            lines.append(
                "The main thing holding this read back is \(weakest[0].0) (\(weakest[0].1)) — that is where it would most need to strengthen."
            )
        } else {
            lines.append(
                "No single dimension is dragging this read down; the tradeoff is whether the upside justifies the effort."
            )
        }
        return lines
    }

    // MARK: Citations (reuses the fail-closed insight match; never fabricated)

    private func myPathSourcedContext(
        subject: String,
        insights: [OccupationInsight]
    ) -> (rationale: [String], tradeoffs: [String], citations: [SourceCitation]) {
        var rationale: [String] = []
        var tradeoffs: [String] = []
        var citations: [SourceCitation] = []

        guard let insight = OccupationInsightService.match(subject: subject, in: insights),
              let topOccupation = insight.occupations.first else {
            return (rationale, tradeoffs, citations)
        }

        if let wage = topOccupation.medianWage {
            rationale.append(
                "Sourced market context: the largest related occupation, \(topOccupation.title), had a median annual wage of $\(Int(wage.value).formatted()) (\(wage.sourceLabel))."
            )
            citations.append(
                SourceCitation(label: wage.sourceLabel, url: wage.sourceUrl, vintage: wage.vintage, recordId: wage.recordId, caveat: nil)
            )
        }
        if let projection = topOccupation.projection, let growth = projection.growthPct {
            rationale.append(
                "Sourced outlook: \(topOccupation.title) employment is projected to change \(growth >= 0 ? "+" : "")\(growth)% over \(projection.period) (\(projection.sourceLabel))."
            )
            tradeoffs.append(projection.requiredCaveat)
            citations.append(
                SourceCitation(
                    label: projection.sourceLabel,
                    url: projection.sourceUrl,
                    vintage: projection.vintage,
                    recordId: projection.recordId,
                    caveat: projection.requiredCaveat
                )
            )
        }

        return (rationale, tradeoffs, citations)
    }
}
