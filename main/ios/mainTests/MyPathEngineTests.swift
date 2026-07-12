import XCTest
@testable import main

/// Simulator remodel S1 — extended My Path scoring (plan §4).
/// The determinism tests are the contract: identical inputs → identical scores.
/// Fail-closed everywhere data is missing; honest tiers on the fallback.
final class MyPathEngineTests: XCTestCase {

    private let engine = PathScenarioEngine()

    private var profile: StudentProfile { .debugAutoLoginStudent }

    /// A fully specified golden interview fixture.
    private var goldenInterview: MyPathInterviewData {
        MyPathInterviewData(
            confidence: 65,
            reasonSelections: ["It pays well"],
            customReason: nil,
            goalSelections: [.findBestFit, .maximizeSalary],
            primaryGoal: .findBestFit,
            strengthSelections: [.quantitativeReasoning, .analyticalProblemSolving, .communication],
            resilienceSelections: [.adaptability, .soundJudgment],
            constraints: MyPathConstraints(
                costSensitivity: .medium,
                willingToRelocate: .yes,
                timeConstrained: false,
                worksWhileStudying: false
            )
        )
    }

    private func financeAnchor() -> MyPathCandidate {
        MyPathCandidate(label: "Finance", type: .major, source: "anchor")
    }

    // MARK: - Determinism (the contract)

    func testEvaluateMyPathIsDeterministic() {
        let a = engine.evaluateMyPath(candidate: financeAnchor(), profile: profile, interview: goldenInterview)
        let b = engine.evaluateMyPath(candidate: financeAnchor(), profile: profile, interview: goldenInterview)

        XCTAssertEqual(a.dimensions, b.dimensions)
        XCTAssertEqual(a.matchPercent, b.matchPercent)
        XCTAssertEqual(a.tier, b.tier)
        XCTAssertEqual(a.weights, b.weights)
        XCTAssertEqual(a.rationale, b.rationale)
        XCTAssertEqual(a.tradeoffs, b.tradeoffs)
        XCTAssertEqual(a.cluster, b.cluster)
    }

    func testGoldenReadIsDeterministicRunToRun() {
        let first = engine.resolveMyPathRead(
            profile: profile, interview: goldenInterview, anchor: financeAnchor()
        )
        let second = engine.resolveMyPathRead(
            profile: profile, interview: goldenInterview, anchor: financeAnchor()
        )

        XCTAssertEqual(first.anchor.matchPercent, second.anchor.matchPercent)
        XCTAssertEqual(first.anchor.dimensions, second.anchor.dimensions)
        XCTAssertEqual(first.anchor.tier, second.anchor.tier)
        XCTAssertEqual(first.strongMatchFound, second.strongMatchFound)
        XCTAssertEqual(first.widened, second.widened)
        XCTAssertEqual(
            first.alternatives.map { [$0.label, String($0.matchPercent), $0.tier.rawValue] },
            second.alternatives.map { [$0.label, String($0.matchPercent), $0.tier.rawValue] },
            "Widened alternative ranking must be identical run-to-run"
        )
    }

    func testAllDimensionsAreInRange() {
        let match = engine.evaluateMyPath(candidate: financeAnchor(), profile: profile, interview: goldenInterview)
        let d = match.dimensions
        for value in [d.fit, d.efficiency, d.outcome, d.flexibility, d.switchingFriction, d.strengthsFit, d.riskResilience, d.constraintFit] {
            XCTAssertTrue((0...100).contains(value))
        }
        XCTAssertTrue((0...100).contains(match.matchPercent))
    }

    // MARK: - Weight mapping table

    func testWeightVectorSumsToOne() {
        let w = MyPathWeighting.weightVector(goals: [.maximizeSalary, .keepOptionsFlexible], primary: .maximizeSalary)
        let sum = w.fit + w.efficiency + w.outcome + w.flexibility + w.switchingEase + w.strengthsFit + w.riskResilience + w.constraintFit
        XCTAssertEqual(sum, 1.0, accuracy: 0.0001)
    }

    func testEmptyGoalsProduceUniformBaselineWeights() {
        let w = MyPathWeighting.weightVector(goals: [], primary: nil)
        // Every dimension gets the same base share when no goals are selected.
        XCTAssertEqual(w.fit, w.outcome, accuracy: 0.0001)
        XCTAssertEqual(w.outcome, w.constraintFit, accuracy: 0.0001)
        XCTAssertEqual(w.fit, 1.0 / 8.0, accuracy: 0.0001)
    }

    func testGoalShiftsWeightTowardItsDimension() {
        let salary = MyPathWeighting.weightVector(goals: [.maximizeSalary], primary: nil)
        let flexible = MyPathWeighting.weightVector(goals: [.keepOptionsFlexible], primary: nil)
        XCTAssertGreaterThan(salary.outcome, flexible.outcome, "Maximize salary must weight outcome more")
        XCTAssertGreaterThan(flexible.flexibility, salary.flexibility, "Keep options flexible must weight flexibility more")
        XCTAssertGreaterThan(salary.outcome, 1.0 / 8.0, "The emphasized dimension must exceed the uniform baseline")
    }

    func testPrimaryGoalCountsMoreThanASecondaryGoal() {
        let primarySalary = MyPathWeighting.weightVector(goals: [.maximizeSalary, .reduceDebt], primary: .maximizeSalary)
        let primaryDebt = MyPathWeighting.weightVector(goals: [.maximizeSalary, .reduceDebt], primary: .reduceDebt)
        XCTAssertGreaterThan(primarySalary.outcome, primaryDebt.outcome)
        XCTAssertGreaterThan(primaryDebt.constraintFit, primarySalary.constraintFit)
    }

    // MARK: - Strengths-fit (fail-closed, grounded on cluster tables)

    func testStrengthsFitIsNeutralWhenNoStrengthsSelected() {
        var interview = goldenInterview
        interview.strengthSelections = []
        let match = engine.evaluateMyPath(candidate: financeAnchor(), profile: profile, interview: interview)
        XCTAssertEqual(match.dimensions.strengthsFit, 50, "No strengths selected → neutral, never invented")
    }

    func testStrengthsFitIsNeutralWhenClusterUnresolved() {
        let unknown = MyPathCandidate(label: "Underwater Basket Weaving", type: .major, source: "anchor")
        let match = engine.evaluateMyPath(candidate: unknown, profile: profile, interview: goldenInterview)
        XCTAssertNil(match.cluster)
        XCTAssertEqual(match.dimensions.strengthsFit, 50, "Unresolved cluster fails closed to neutral")
    }

    func testStrengthsFitDiscriminatesAcrossFields() {
        // Quantitative/analytical strengths fit finance better than graphic design.
        var interview = goldenInterview
        interview.strengthSelections = [.quantitativeReasoning, .analyticalProblemSolving]

        let finance = engine.evaluateMyPath(
            candidate: MyPathCandidate(label: "Finance"), profile: profile, interview: interview
        )
        let art = engine.evaluateMyPath(
            candidate: MyPathCandidate(label: "Graphic Design"), profile: profile, interview: interview
        )
        XCTAssertGreaterThan(finance.dimensions.strengthsFit, art.dimensions.strengthsFit)
    }

    func testRiskResilienceIsNeutralWhenNoResilienceSelected() {
        var interview = goldenInterview
        interview.resilienceSelections = []
        let match = engine.evaluateMyPath(candidate: financeAnchor(), profile: profile, interview: interview)
        XCTAssertEqual(match.dimensions.riskResilience, 50)
    }

    // MARK: - Constraint-fit

    func testConstraintFitPenalizesHighCostMajorSwitch() {
        var interview = goldenInterview
        interview.constraints.costSensitivity = .high

        let stay = engine.evaluateMyPath(
            candidate: MyPathCandidate(label: "Finance", source: "anchor"),
            profile: profile, interview: interview
        )
        let switchAway = engine.evaluateMyPath(
            candidate: MyPathCandidate(label: "Computer Science", source: "adjacent"),
            profile: profile, interview: interview
        )
        XCTAssertGreaterThan(
            stay.dimensions.constraintFit,
            switchAway.dimensions.constraintFit,
            "Under high cost sensitivity, staying should beat an expensive switch on constraint-fit"
        )
    }

    func testConstraintFitNeutralWhenNoConstraintsGiven() {
        var interview = goldenInterview
        interview.constraints = MyPathConstraints()   // all nil
        let clean = StudentProfile.sample            // no profile constraints either
        let match = engine.evaluateMyPath(
            candidate: MyPathCandidate(label: "Finance", source: "adjacent"),
            profile: clean, interview: interview
        )
        // No conflicts can be detected → the neutral-positive baseline stands.
        XCTAssertEqual(match.dimensions.constraintFit, 80)
    }

    // MARK: - Adjacency widening + honest fallback

    func testTierAlwaysMatchesPercentNeverInflated() {
        let read = engine.resolveMyPathRead(profile: profile, interview: goldenInterview, anchor: financeAnchor())
        XCTAssertEqual(read.anchor.tier, MatchTier(percent: read.anchor.matchPercent))
        for alt in read.alternatives {
            XCTAssertEqual(alt.tier, MatchTier(percent: alt.matchPercent))
        }
    }

    func testStrongAnchorSkipsWidening() {
        // Find an interview that lets the anchor clear Strong. A confident,
        // best-fit + salary profile on the finance anchor typically clears 70;
        // if it does, widening must be skipped.
        let read = engine.resolveMyPathRead(profile: profile, interview: goldenInterview, anchor: financeAnchor())
        if read.anchor.tier == .strong {
            XCTAssertFalse(read.widened, "A strong anchor must not trigger widening")
            XCTAssertTrue(read.strongMatchFound)
        }
    }

    func testWeakAnchorWidensAndReportsHonestly() {
        // Force a non-strong anchor: weight everything onto dimensions the path
        // scores low on and strip supporting signal. Regardless of the exact
        // number, the fallback contract must hold.
        var interview = goldenInterview
        interview.goalSelections = [.keepOptionsFlexible]
        interview.primaryGoal = .keepOptionsFlexible
        interview.strengthSelections = []
        interview.resilienceSelections = []

        // A narrow, location-locked, low-flexibility anchor.
        let anchor = MyPathCandidate(label: "Nursing", type: .major, source: "anchor")
        let read = engine.resolveMyPathRead(profile: profile, interview: interview, anchor: anchor)

        if read.anchor.tier != .strong {
            XCTAssertTrue(read.widened, "A non-strong anchor must widen to adjacent paths")
            XCTAssertFalse(read.alternatives.isEmpty, "Widening must surface candidate alternatives")
        }
        // strongMatchFound is honest: true iff the anchor or some alternative truly clears Strong.
        let anyStrong = read.anchor.tier == .strong || read.alternatives.contains { $0.tier == .strong }
        XCTAssertEqual(read.strongMatchFound, anyStrong)
    }

    func testWidenedAlternativesExcludeTheAnchorAndAreRankedDescending() {
        var interview = goldenInterview
        interview.goalSelections = [.keepOptionsFlexible]
        interview.primaryGoal = .keepOptionsFlexible
        let anchor = MyPathCandidate(label: "Nursing", type: .major, source: "anchor")
        let read = engine.resolveMyPathRead(profile: profile, interview: interview, anchor: anchor)

        XCTAssertFalse(read.alternatives.contains { $0.label.caseInsensitiveCompare("Nursing") == .orderedSame })
        let percents = read.alternatives.map(\.matchPercent)
        XCTAssertEqual(percents, percents.sorted(by: >), "Alternatives must be ranked by match descending")
    }

    // MARK: - Citations (fail-closed, never fabricated)

    private var financeInsight: OccupationInsight {
        OccupationInsight(
            cipCode: "52.0801",
            cipTitle: "Finance",
            occupations: [
                InsightOccupation(
                    socCode: "13-2051",
                    title: "Financial and Investment Analysts",
                    employment: 300_000,
                    medianWage: InsightWageCitation(
                        value: 99_890,
                        vintage: "2025",
                        sourceId: "bls-oews",
                        sourceLabel: "BLS OEWS, May 2025",
                        sourceUrl: "https://www.bls.gov/oes/",
                        recordId: "wage.bls-oews.13-2051.national-median-annual.2025"
                    ),
                    projection: InsightProjection(
                        growthPct: 9.0,
                        period: "2024-34",
                        vintage: "2024",
                        sourceId: "bls-ooh",
                        sourceLabel: "BLS Employment Projections, 2024-34",
                        sourceUrl: "https://www.bls.gov/emp/",
                        recordId: "projection.bls-ooh.13-2051.2024-34",
                        requiredCaveat: "Projections are national trends, not guarantees of any individual outcome."
                    )
                )
            ]
        )
    }

    func testMatchingInsightAttachesCitations() {
        let match = engine.evaluateMyPath(
            candidate: financeAnchor(), profile: profile, interview: goldenInterview, insights: [financeInsight]
        )
        XCTAssertEqual(match.sources.count, 2, "Wage + projection citations expected")
        XCTAssertTrue(match.rationale.contains { $0.contains("99,890") && $0.contains("BLS OEWS, May 2025") })
        XCTAssertTrue(match.tradeoffs.contains { $0.contains("not guarantees") })
    }

    func testNoInsightMeansNoCitationsAndNoNumbers() {
        let match = engine.evaluateMyPath(
            candidate: financeAnchor(), profile: profile, interview: goldenInterview, insights: []
        )
        XCTAssertTrue(match.sources.isEmpty)
        XCTAssertFalse(match.rationale.contains { $0.contains("Sourced market context") })
    }
}
