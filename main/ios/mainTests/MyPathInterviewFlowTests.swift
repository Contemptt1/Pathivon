import XCTest
@testable import main

/// Simulator remodel S3 — the interview planner is deterministic and bounded
/// (plan §5·g): same answers → same sequence, follow-ups fill gaps largest-first,
/// and the 25-question ceiling always holds.
final class MyPathInterviewFlowTests: XCTestCase {

    private func makePlanner() throws -> MyPathInterviewPlanner {
        let pool = try MyPathQuestionPool.load()
        return MyPathInterviewPlanner(pool: pool, engine: PathScenarioEngine(), insights: [])
    }

    // MARK: Base-arc conditionals

    func testDeclaredMajorSkipsAlternateQuestion() throws {
        let planner = try makePlanner()
        var session = MyPathDebugFixtures.baseSession()
        session.startingPoint = .declaredMajor
        let ids = planner.baseSequence(for: session).map(\.id)
        XCTAssertTrue(ids.contains("anchor_current_major"))
        XCTAssertFalse(ids.contains("anchor_alternative"))
    }

    func testSwitchingIncludesAlternateQuestion() throws {
        let planner = try makePlanner()
        var session = MyPathDebugFixtures.baseSession()
        session.startingPoint = .switchingMajor
        let ids = planner.baseSequence(for: session).map(\.id)
        XCTAssertTrue(ids.contains("anchor_alternative"))
    }

    func testUndecidedSkipsCurrentMajorQuestion() throws {
        let planner = try makePlanner()
        var session = MyPathDebugFixtures.baseSession()
        session.startingPoint = .undecided
        let ids = planner.baseSequence(for: session).map(\.id)
        XCTAssertFalse(ids.contains("anchor_current_major"))
        XCTAssertFalse(ids.contains("anchor_alternative"))
    }

    func testBaseSequenceIsOrdered() throws {
        let planner = try makePlanner()
        let session = MyPathDebugFixtures.filledSession(strong: true)
        let base = planner.baseSequence(for: session)
        let orders = base.map(\.order)
        XCTAssertEqual(orders, orders.sorted(), "Base arc must be in ascending order")
    }

    // MARK: Determinism (the contract)

    /// Play out the follow-up sequence deterministically from a fixed answer set.
    private func followUpSequence(planner: MyPathInterviewPlanner, from filled: MyPathInterviewSession) -> [String] {
        var session = filled
        var produced: [String] = []
        var guardCount = 0
        while let next = planner.nextFollowUp(session: session, askedCount: session.askedQuestionIDs.count) {
            produced.append(next.id)
            session.askedQuestionIDs.append(next.id)
            guardCount += 1
            if guardCount > 40 { break }   // safety: the planner must terminate
        }
        return produced
    }

    func testSameAnswersProduceSameSequence() throws {
        let planner = try makePlanner()
        let filled = MyPathDebugFixtures.filledSession(strong: false) // low scores → follow-ups fire
        let first = followUpSequence(planner: planner, from: filled)
        let second = followUpSequence(planner: planner, from: filled)
        XCTAssertEqual(first, second, "Identical answers must produce an identical follow-up sequence")
    }

    func testFollowUpsNeverRepeat() throws {
        let planner = try makePlanner()
        let filled = MyPathDebugFixtures.filledSession(strong: false)
        let sequence = followUpSequence(planner: planner, from: filled)
        XCTAssertEqual(Set(sequence).count, sequence.count, "A follow-up must not be asked twice")
    }

    // MARK: Ceiling

    func testCeilingIsNeverExceeded() throws {
        let planner = try makePlanner()
        var session = MyPathDebugFixtures.filledSession(strong: false)
        let followUps = followUpSequence(planner: planner, from: session)
        session.askedQuestionIDs.append(contentsOf: followUps)
        XCTAssertLessThanOrEqual(session.askedQuestionIDs.count, MyPathInterviewLimits.questionCeiling)
    }

    func testNoFollowUpAtCeiling() throws {
        let planner = try makePlanner()
        let session = MyPathDebugFixtures.filledSession(strong: false)
        // Pretend we've already asked 25 questions.
        var atCeiling = session
        atCeiling.askedQuestionIDs = (0..<MyPathInterviewLimits.questionCeiling).map { "q\($0)" }
        XCTAssertNil(planner.nextFollowUp(session: atCeiling, askedCount: atCeiling.askedQuestionIDs.count))
    }

    func testStrongAnswersFireFewerFollowUps() throws {
        let planner = try makePlanner()
        let strong = MyPathDebugFixtures.filledSession(strong: true)
        let weak = MyPathDebugFixtures.filledSession(strong: false)
        let strongFollowUps = followUpSequence(planner: planner, from: strong)
        let weakFollowUps = followUpSequence(planner: planner, from: weak)
        XCTAssertLessThanOrEqual(strongFollowUps.count, weakFollowUps.count,
            "A well-aligned answer set should need no more follow-ups than a weak one")
    }
}
