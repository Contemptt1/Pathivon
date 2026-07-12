import Foundation

/// A citation attached to a recommendation — "show your work" data.
/// Only sourced facts carry one; the engine's own heuristics never do.
struct SourceCitation: Codable, Equatable, Hashable {
    let label: String      // e.g. "BLS OEWS, May 2025"
    let url: String
    let vintage: String    // data year/period of the underlying source
    let recordId: String   // Datacenter record id — full traceability chain
    let caveat: String?    // required caveat for projections; nil for point facts
}

struct PathScenarioEngine {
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
