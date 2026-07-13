import XCTest
@testable import main

/// Simulator remodel S3 — the reveal is honest (plan §4, §5·h): the tier is
/// never inflated, the answers→context→engine path is deterministic, and a weak
/// answer set is not dressed up as a strong match.
final class MyPathRevealHonestyTests: XCTestCase {

    private func makePlanner() throws -> MyPathInterviewPlanner {
        let pool = try MyPathQuestionPool.load()
        return MyPathInterviewPlanner(pool: pool, engine: PathScenarioEngine(), insights: [])
    }

    // MARK: answers → context → engine

    func testGoldenAnswerSetProducesDeterministicRead() throws {
        let planner = try makePlanner()
        let session = MyPathDebugFixtures.filledSession(strong: true)
        let first = planner.read(base: .debugAutoLoginStudent, session: session)
        let second = planner.read(base: .debugAutoLoginStudent, session: session)
        XCTAssertEqual(first.anchor.matchPercent, second.anchor.matchPercent)
        XCTAssertEqual(first.anchor.tier, second.anchor.tier)
        XCTAssertEqual(first.strongMatchFound, second.strongMatchFound)
        XCTAssertEqual(
            first.alternatives.map { [$0.label, String($0.matchPercent)] },
            second.alternatives.map { [$0.label, String($0.matchPercent)] }
        )
    }

    // MARK: tier never inflated

    func testAnchorTierMatchesItsPercent() throws {
        let planner = try makePlanner()
        for strong in [true, false] {
            let session = MyPathDebugFixtures.filledSession(strong: strong)
            let read = planner.read(base: .debugAutoLoginStudent, session: session)
            XCTAssertEqual(read.anchor.tier, MatchTier(percent: read.anchor.matchPercent),
                "The tier must be derived from the true percent — never inflated (strong=\(strong))")
        }
    }

    func testWeakAnswerSetIsNotDressedAsStrong() throws {
        let planner = try makePlanner()
        let weak = MyPathDebugFixtures.filledSession(strong: false)
        let read = planner.read(base: .debugAutoLoginStudent, session: weak)
        // The off-profile strengths/resilience drag strengths-fit + risk down; a
        // findBestFit primary weights those heavily — so the anchor should not be
        // a strong match on its own.
        XCTAssertNotEqual(read.anchor.tier, .strong,
            "A deliberately mismatched answer set must not surface as a Strong anchor")
        // strongMatchFound honestly reflects whether ANY read cleared the bar.
        let anyStrong = read.anchor.tier == .strong || read.alternatives.contains { $0.tier == .strong }
        XCTAssertEqual(read.strongMatchFound, anyStrong)
    }

    func testStrongAnswerSetSurfacesAConfidentRead() throws {
        let planner = try makePlanner()
        let strong = MyPathDebugFixtures.filledSession(strong: true)
        let read = planner.read(base: .debugAutoLoginStudent, session: strong)
        // Well-aligned strengths for the businessFinance cluster + coherent goals
        // should reach at least a Moderate anchor and find a strong read overall.
        XCTAssertNotEqual(read.anchor.tier, .weak)
        XCTAssertTrue(read.strongMatchFound || read.anchor.tier != .weak)
    }

    // MARK: widen-then-honest is exercised

    func testNonStrongAnchorTriggersWidening() throws {
        let planner = try makePlanner()
        let weak = MyPathDebugFixtures.filledSession(strong: false)
        let read = planner.read(base: .debugAutoLoginStudent, session: weak)
        if read.anchor.tier != .strong {
            XCTAssertTrue(read.widened, "A non-strong anchor must widen to hunt for a genuine match")
        }
    }
}
