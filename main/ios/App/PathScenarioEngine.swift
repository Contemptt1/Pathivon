import Foundation

struct RecommendationScores: Codable, Equatable {
    let fit: Int
    let efficiency: Int
    let outcome: Int
    let flexibility: Int
    let switchingFriction: Int
    let total: Int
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

struct PathScenarioEngine {
    func generateScenario(
        for profile: StudentProfile,
        availableMajors: [String],
        availablePaths: [AcademicPathOption]
    ) -> PathScenario? {
        guard profile.hasCompletedOnboarding else {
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
                scoredRecommendation(for: candidate, profile: profile)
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

        return PathScenario(
            prompt: "Given my current situation, should I stay, switch, or explore a secondary path next?",
            primaryRecommendation: primary,
            backupRecommendation: backup,
            confidenceLabel: confidenceLabel(for: confidenceValue),
            confidenceValue: confidenceValue,
            rationale: [
                "Pathivon is using a deterministic score built from fit, efficiency, outcome, flexibility, and switching friction.",
                topLine(for: primary, comparedTo: backup, profile: profile),
                profile.currentMajorValue.isEmpty
                    ? "No current major was assumed, so the engine leaned on your starting point, goal, and path options."
                    : "Your current major was treated as context, not as an automatic winner."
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
        profile: StudentProfile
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
            rationale: rationale(for: candidate, profile: profile, attributes: attributes, total: total),
            tradeoffs: tradeoffs(for: candidate, profile: profile, attributes: attributes),
            nextSteps: nextSteps(for: candidate, profile: profile)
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
            summary: "\(winner) is the stronger path under the current rule set.",
            rationale: [
                "\(winner) wins because its combined fit, efficiency, and outcome score is stronger for your current inputs.",
                "The comparison is deterministic. Lower switching friction is better; higher scores are better for the other dimensions."
            ],
            rows: rows
        )
    }

    private func buildPlan(for recommendation: PathRecommendation, profile: StudentProfile) -> PathPlan {
        let title = "Next steps for \(recommendation.label)"

        let actions: [PlanAction]
        switch profile.academicStartingPoint {
        case .switchingMajor:
            actions = [
                PlanAction(id: UUID(), timing: "This week", title: "Audit switch friction", detail: "Meet with advising and map which completed credits still count if you move toward \(recommendation.label)."),
                PlanAction(id: UUID(), timing: "Before registration", title: "Lock one test course", detail: "Choose one course that validates the switch without overcommitting the whole semester."),
                PlanAction(id: UUID(), timing: "This semester", title: "Build proof of fit", detail: "Add one project, club, lab, or internship signal that matches \(recommendation.label).")
            ]
        case .addingSecondaryPath:
            actions = [
                PlanAction(id: UUID(), timing: "This week", title: "Check compatibility", detail: "Confirm that \(recommendation.label) fits alongside your primary path without delaying graduation."),
                PlanAction(id: UUID(), timing: "Before registration", title: "Reserve one entry step", detail: "Add one minor, certificate, or elective course that moves the secondary path forward."),
                PlanAction(id: UUID(), timing: "This semester", title: "Connect it to outcomes", detail: "Use one resume line or portfolio asset to show why the added path matters.")
            ]
        case .undecided:
            actions = [
                PlanAction(id: UUID(), timing: "This week", title: "Pressure-test the top option", detail: "Talk to one advisor or upperclassman about what \(recommendation.label) actually looks like in practice."),
                PlanAction(id: UUID(), timing: "Before registration", title: "Sample without locking in", detail: "Choose one class or experience that gives signal on fit before making a full commitment."),
                PlanAction(id: UUID(), timing: "This semester", title: "Track what feels strong", detail: "Use grades, workload, and energy level to decide whether to stay, switch, or explore another backup.")
            ]
        default:
            actions = [
                PlanAction(id: UUID(), timing: "This week", title: "Validate the recommendation", detail: "Confirm that \(recommendation.label) still supports your goal and timeline."),
                PlanAction(id: UUID(), timing: "Before registration", title: "Sequence the next term", detail: "Choose the next two courses or experiences that most directly advance this path."),
                PlanAction(id: UUID(), timing: "This semester", title: "Create one advantage signal", detail: "Build one project, internship lead, or faculty connection that strengthens this direction.")
            ]
        }

        return PathPlan(
            title: title,
            summary: "The plan converts the recommendation into one manageable semester of validation and forward motion.",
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
            return "High confidence for v1"
        case 68...:
            return "Moderate confidence"
        default:
            return "Directional confidence"
        }
    }

    private func topLine(for primary: PathRecommendation, comparedTo backup: PathRecommendation?, profile: StudentProfile) -> String {
        if let backup {
            return "\(primary.label) outranked \(backup.label) under your current goal, timing, and switching-cost assumptions."
        }

        if profile.currentMajorValue.isEmpty {
            return "\(primary.label) is the best first path to test from your current profile."
        }

        return "\(primary.label) is the strongest next move under your current profile."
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
            return "\(candidate.label) balances fit and switching cost better than the other paths currently in play."
        case .addingSecondaryPath:
            return "\(candidate.label) adds usable optionality without demanding a full path reset."
        case .undecided:
            return "\(candidate.label) is a strong first path to test because it scores well on fit and flexibility."
        default:
            return "\(candidate.label) is the strongest path under the current rules with a total score of \(total)."
        }
    }

    private func rationale(for candidate: EngineCandidate, profile: StudentProfile, attributes: PathAttributes, total: Int) -> [String] {
        var bullets = [
            "Total score: \(total) from fit, efficiency, outcome, flexibility, and switching friction.",
            "This path scores \(attributes.outcome) on outcome potential and \(attributes.flexibility) on flexibility under the current v1 rules."
        ]

        switch profile.primaryGoal {
        case "Maximize salary":
            bullets.append("Your goal emphasizes upside, so higher-earning and scalable paths get more weight.")
        case "Graduate on time":
            bullets.append("Your goal emphasizes path efficiency, so lower-disruption options are favored.")
        case "Keep options flexible":
            bullets.append("Your goal emphasizes optionality, so broad and transferable paths gain weight.")
        default:
            bullets.append("Your goal still matters, but the engine is also protecting for timing and friction.")
        }

        return bullets
    }

    private func tradeoffs(for candidate: EngineCandidate, profile: StudentProfile, attributes: PathAttributes) -> [String] {
        var bullets: [String] = []

        if attributes.workload >= 75 {
            bullets.append("This path likely carries a heavier course-load or execution burden than your lower-friction options.")
        }
        if candidate.type == .major && candidate.source != "current" {
            bullets.append("A full major shift creates more timing and advising risk than staying put or adding a secondary path.")
        }
        if candidate.type != .major {
            bullets.append("A secondary path is easier to test, but its upside may be narrower than a full major switch.")
        }
        if profile.costSensitivity == .high {
            bullets.append("Because cost sensitivity is high, any delay or added credits count more heavily against the path.")
        }

        if bullets.isEmpty {
            bullets.append("The main tradeoff is balancing momentum now against optional upside later.")
        }

        return bullets
    }

    private func nextSteps(for candidate: EngineCandidate, profile: StudentProfile) -> [String] {
        switch profile.academicStartingPoint {
        case .switchingMajor:
            return [
                "Map which credits still apply if you move toward \(candidate.label).",
                "Take one course or project that tests the switch before overcommitting.",
                "Ask one advisor or mentor where the main friction points usually appear."
            ]
        case .addingSecondaryPath:
            return [
                "Confirm the add-on path fits your current degree map.",
                "Reserve one minor, certificate, or elective step tied to \(candidate.label).",
                "Use one project or experience to prove the secondary path adds value."
            ]
        case .undecided:
            return [
                "Treat \(candidate.label) as the first path to pressure-test, not as a final identity.",
                "Take one signal-building course, conversation, or experience.",
                "Review fit again after you get one real datapoint."
            ]
        default:
            return [
                "Confirm next-term sequencing for \(candidate.label).",
                "Choose one class and one experience that reinforce the recommendation.",
                "Track whether the path still supports your goal after the next semester checkpoint."
            ]
        }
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
