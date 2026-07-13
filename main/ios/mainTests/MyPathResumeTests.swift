import XCTest
@testable import main

/// Simulator remodel S3 — resume + persistence (plan §5, §9). Every answer
/// persists immediately; killing the app mid-interview restores exactly where
/// the user left off. Storage is per-account (no cross-account leakage).
final class MyPathResumeTests: XCTestCase {

    private func makeStore() -> (MyPathLocalStore, UserDefaults) {
        let suite = "MyPathResumeTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        return (MyPathLocalStore(defaults: defaults), defaults)
    }

    private func midInterviewSession() -> MyPathInterviewSession {
        var session = MyPathInterviewSession.seed(from: .debugAutoLoginStudent)
        session.interview.confidence = 50
        session.interview.goalSelections = [.findBestFit, .reduceDebt]
        session.interview.primaryGoal = .findBestFit
        session.interview.strengthSelections = [.quantitativeReasoning, .communication]
        session.askedQuestionIDs = ["anchor_first_name", "anchor_school", "anchor_standing", "confidence_level"]
        session.currentIndex = 3
        return session
    }

    func testSessionRoundTrips() {
        let (store, _) = makeStore()
        let userID = UUID()
        let session = midInterviewSession()
        store.saveSession(session, for: userID)

        let restored = store.loadSession(for: userID)
        XCTAssertEqual(restored, session, "The in-progress interview must restore byte-for-byte")
        XCTAssertEqual(restored?.currentIndex, 3)
        XCTAssertEqual(restored?.askedQuestionIDs.last, "confidence_level")
    }

    func testContextRoundTrips() {
        let (store, _) = makeStore()
        let userID = UUID()
        let context = MyPathContext(
            lifecycleState: .interviewing,
            anchor: MyPathAnchor(label: "Finance", type: .major, cluster: .businessFinance),
            interview: midInterviewSession().interview
        )
        store.saveContext(context, for: userID)
        let restored = store.loadContext(for: userID)
        XCTAssertEqual(restored?.lifecycleState, .interviewing)
        XCTAssertEqual(restored?.anchor?.label, "Finance")
        XCTAssertEqual(restored?.anchor?.cluster, .businessFinance)
    }

    func testPerAccountNamespacingIsolatesSessions() {
        let (store, _) = makeStore()
        let userA = UUID()
        let userB = UUID()
        store.saveSession(midInterviewSession(), for: userA)

        XCTAssertNotNil(store.loadSession(for: userA))
        XCTAssertNil(store.loadSession(for: userB), "A different account must not see account A's interview")
    }

    func testClearSessionRemovesIt() {
        let (store, _) = makeStore()
        let userID = UUID()
        store.saveSession(midInterviewSession(), for: userID)
        store.clearSession(for: userID)
        XCTAssertNil(store.loadSession(for: userID))
    }

    @MainActor
    func testResumeLandsAtSameQuestionViaViewModel() throws {
        let pool = try MyPathQuestionPool.load()
        let session = midInterviewSession()
        let vm = MyPathInterviewViewModel(
            pool: pool,
            engine: PathScenarioEngine(),
            insights: [],
            baseProfile: .debugAutoLoginStudent,
            existingSession: session,
            appSession: nil
        )
        XCTAssertEqual(vm.stage, .question, "Resuming a mid-interview session opens on the question, not the disclosure")
        XCTAssertEqual(vm.currentQuestion?.id, "confidence_level")
    }
}
