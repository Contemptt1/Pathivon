import XCTest
@testable import main

/// Tests for the deterministic, rule-based recommendation engine.
/// The engine must stay deterministic: identical inputs → identical scenario.
final class PathScenarioEngineTests: XCTestCase {

    private let engine = PathScenarioEngine()

    private var onboardedProfile: StudentProfile { .debugAutoLoginStudent }

    private var samplePaths: [AcademicPathOption] {
        [
            AcademicPathOption(label: "Computer Science", type: .major, source: "test-fixture"),
            AcademicPathOption(label: "Data Science", type: .major, source: "test-fixture"),
            AcademicPathOption(label: "Business Analytics", type: .certificate, source: "test-fixture")
        ]
    }

    private var sampleMajors: [String] {
        ["Finance", "Computer Science", "Data Science", "Economics"]
    }

    // MARK: - Onboarding gate

    func testGenerateScenarioReturnsNilWithoutOnboarding() {
        let scenario = engine.generateScenario(
            for: .sample,
            availableMajors: sampleMajors,
            availablePaths: samplePaths
        )
        XCTAssertNil(scenario, "Engine must refuse to recommend for a profile that has not completed onboarding")
    }

    // MARK: - Core output shape

    func testGenerateScenarioProducesCompleteScenario() throws {
        let scenario = try XCTUnwrap(
            engine.generateScenario(
                for: onboardedProfile,
                availableMajors: sampleMajors,
                availablePaths: samplePaths
            )
        )

        XCTAssertFalse(scenario.primaryRecommendation.label.isEmpty)
        XCTAssertNotNil(scenario.backupRecommendation, "With multiple candidates a backup should exist")
        XCTAssertNotEqual(
            scenario.primaryRecommendation.label,
            scenario.backupRecommendation?.label,
            "Primary and backup must be different paths"
        )
        XCTAssertTrue((0...100).contains(scenario.confidenceValue))
        XCTAssertFalse(scenario.confidenceLabel.isEmpty)
        XCTAssertFalse(scenario.confidenceReasons.isEmpty)
        XCTAssertFalse(scenario.rationale.isEmpty, "The engine must show its work via rationale")
        XCTAssertFalse(scenario.comparison.rows.isEmpty, "Comparison rows are required by the surface contract")
        XCTAssertFalse(scenario.plan.actions.isEmpty, "A recommendation without next actions is incomplete")
    }

    func testScoresAreInternallyConsistent() throws {
        let scenario = try XCTUnwrap(
            engine.generateScenario(
                for: onboardedProfile,
                availableMajors: sampleMajors,
                availablePaths: samplePaths
            )
        )
        let primary = scenario.primaryRecommendation.scores
        if let backup = scenario.backupRecommendation?.scores {
            XCTAssertGreaterThanOrEqual(
                primary.total, backup.total,
                "Primary recommendation must never score below the backup"
            )
        }
    }

    // MARK: - Determinism (the product's core trust guarantee)

    func testEngineIsDeterministic() throws {
        // Note: PathRecommendation/ComparisonRow/PlanAction carry fresh UUID view
        // identities per run, so full Equatable comparison is intentionally avoided.
        // Determinism means the *content* — winner, scores, confidence, copy — is identical.
        let first = try XCTUnwrap(
            engine.generateScenario(for: onboardedProfile, availableMajors: sampleMajors, availablePaths: samplePaths)
        )
        let second = try XCTUnwrap(
            engine.generateScenario(for: onboardedProfile, availableMajors: sampleMajors, availablePaths: samplePaths)
        )

        XCTAssertEqual(first.primaryRecommendation.label, second.primaryRecommendation.label)
        XCTAssertEqual(first.primaryRecommendation.scores, second.primaryRecommendation.scores)
        XCTAssertEqual(first.primaryRecommendation.rationale, second.primaryRecommendation.rationale)
        XCTAssertEqual(first.backupRecommendation?.label, second.backupRecommendation?.label)
        XCTAssertEqual(first.backupRecommendation?.scores, second.backupRecommendation?.scores)
        XCTAssertEqual(first.confidenceValue, second.confidenceValue)
        XCTAssertEqual(first.confidenceLabel, second.confidenceLabel)
        XCTAssertEqual(first.confidenceReasons, second.confidenceReasons)
        XCTAssertEqual(first.rationale, second.rationale)
        XCTAssertEqual(first.tradeoffs, second.tradeoffs)
        XCTAssertEqual(first.comparison.winnerLabel, second.comparison.winnerLabel)
        XCTAssertEqual(
            first.comparison.rows.map { [$0.title, String($0.currentValue), String($0.alternateValue), $0.winner] },
            second.comparison.rows.map { [$0.title, String($0.currentValue), String($0.alternateValue), $0.winner] }
        )
        XCTAssertEqual(first.plan.actions.map(\.title), second.plan.actions.map(\.title))
        XCTAssertEqual(first.plan.actions.map(\.detail), second.plan.actions.map(\.detail))
    }

    func testCandidateOrderDoesNotChangeOutcome() throws {
        let forward = try XCTUnwrap(
            engine.generateScenario(for: onboardedProfile, availableMajors: sampleMajors, availablePaths: samplePaths)
        )
        let reversed = try XCTUnwrap(
            engine.generateScenario(
                for: onboardedProfile,
                availableMajors: sampleMajors.reversed(),
                availablePaths: samplePaths.reversed()
            )
        )
        XCTAssertEqual(
            forward.primaryRecommendation.label,
            reversed.primaryRecommendation.label,
            "Input ordering must not change the winner (ties break alphabetically by label)"
        )
    }

    // MARK: - Saved scenarios

    func testMakeSavedScenarioCarriesLabelsAndSchool() throws {
        let scenario = try XCTUnwrap(
            engine.generateScenario(for: onboardedProfile, availableMajors: sampleMajors, availablePaths: samplePaths)
        )
        let saved = engine.makeSavedScenario(from: scenario, profile: onboardedProfile)

        XCTAssertEqual(saved.primaryPathLabel, scenario.primaryRecommendation.label)
        XCTAssertEqual(saved.backupPathLabel, scenario.backupRecommendation?.label)
        XCTAssertTrue(saved.title.contains(scenario.primaryRecommendation.label))
        XCTAssertTrue(saved.title.contains(onboardedProfile.school))
        XCTAssertEqual(saved.scenario, scenario)
    }

    func testSavedScenarioIdsAreUnique() throws {
        let scenario = try XCTUnwrap(
            engine.generateScenario(for: onboardedProfile, availableMajors: sampleMajors, availablePaths: samplePaths)
        )
        let a = engine.makeSavedScenario(from: scenario, profile: onboardedProfile)
        let b = engine.makeSavedScenario(from: scenario, profile: onboardedProfile)
        XCTAssertNotEqual(a.id, b.id)
    }

    // MARK: - "Show your work" citations (Datacenter insights)

    private var csInsight: OccupationInsight {
        OccupationInsight(
            cipCode: "11.0701",
            cipTitle: "Computer Science",
            occupations: [
                InsightOccupation(
                    socCode: "15-1252",
                    title: "Software Developers",
                    employment: 1_866_720,
                    medianWage: InsightWageCitation(
                        value: 135_980,
                        vintage: "2025",
                        sourceId: "bls-oews",
                        sourceLabel: "BLS OEWS, May 2025",
                        sourceUrl: "https://www.bls.gov/oes/",
                        recordId: "wage.bls-oews.15-1252.national-median-annual.2025"
                    ),
                    projection: InsightProjection(
                        growthPct: 15.8,
                        period: "2024-34",
                        vintage: "2024",
                        sourceId: "bls-ooh",
                        sourceLabel: "BLS Employment Projections, 2024-34",
                        sourceUrl: "https://www.bls.gov/emp/",
                        recordId: "projection.bls-ooh.15-1252.2024-34",
                        requiredCaveat: "Projections are national trends, not guarantees of any individual outcome."
                    )
                ),
            ]
        )
    }

    func testMatchingInsightAttachesCitationsAndCaveat() throws {
        let scenario = try XCTUnwrap(
            engine.generateScenario(
                for: onboardedProfile,
                availableMajors: sampleMajors,
                availablePaths: samplePaths,
                insights: [csInsight]
            )
        )
        let recommendations = [scenario.primaryRecommendation, scenario.backupRecommendation].compactMap { $0 }
        let cs = try XCTUnwrap(recommendations.first { $0.label == "Computer Science" })

        XCTAssertEqual(cs.sources.count, 2, "Wage + projection citations expected")
        XCTAssertTrue(cs.rationale.contains { $0.contains("135,980") && $0.contains("BLS OEWS, May 2025") })
        XCTAssertTrue(cs.tradeoffs.contains { $0.contains("not guarantees") }, "Projection caveat must surface")
        XCTAssertTrue(cs.sources.allSatisfy { !$0.recordId.isEmpty && !$0.url.isEmpty && !$0.vintage.isEmpty })
    }

    func testNoInsightMeansNoCitationsAndNoNumbers() throws {
        let scenario = try XCTUnwrap(
            engine.generateScenario(
                for: onboardedProfile,
                availableMajors: sampleMajors,
                availablePaths: samplePaths,
                insights: [] // fail closed
            )
        )
        for rec in [scenario.primaryRecommendation, scenario.backupRecommendation].compactMap({ $0 }) {
            XCTAssertTrue(rec.sources.isEmpty)
            XCTAssertFalse(rec.rationale.contains { $0.contains("Sourced market context") })
        }
    }

    func testUnapprovedInsightsFileIsRefused() {
        let file = InsightExportFile(
            exportMetadata: InsightExportMetadata(
                exportType: "occupation-insights",
                schemaVersion: 1,
                exportedAt: "2026-07-02",
                insightCount: 1,
                approvedForProduct: false,
                approvalRecord: "",
                stagedLocalOnly: true,
                liveInProduction: false
            ),
            insights: [csInsight]
        )
        // No -PathivonAllowUnapprovedInsights launch arg in the test runner →
        // the founder gate must refuse the file.
        let diagnostics = OccupationInsightService.validate(file: file)
        XCTAssertTrue(diagnostics.contains { $0.contains("approved_for_product") })
    }

    func testInsightSubjectMatchingIsFailClosed() {
        let insights = [csInsight]
        XCTAssertNotNil(OccupationInsightService.match(subject: "Computer Science", in: insights))
        XCTAssertNotNil(OccupationInsightService.match(subject: "computer science", in: insights))
        XCTAssertNil(OccupationInsightService.match(subject: "Underwater Basket Weaving", in: insights))
        XCTAssertNil(OccupationInsightService.match(subject: "", in: insights))
    }

    // MARK: - Codable round-trip (persistence contract for user_saved_scenarios)

    func testScenarioSurvivesCodableRoundTrip() throws {
        let scenario = try XCTUnwrap(
            engine.generateScenario(for: onboardedProfile, availableMajors: sampleMajors, availablePaths: samplePaths)
        )
        let data = try JSONEncoder().encode(scenario)
        let decoded = try JSONDecoder().decode(PathScenario.self, from: data)
        XCTAssertEqual(decoded, scenario)
    }
}
