import XCTest
@testable import main

/// Simulator remodel S4-D — the trend line (module 3), the check-in card
/// visibility gate, and the micro-interview → `applyCheckIn` wiring (plan §6·3,
/// §6·4, §8).
///
/// Honest-psychology invariants under test:
///  - the trend line is HIDDEN below 2 confidence-bearing points (no fake chart),
///  - at 1 point it's an honest single state, at ≥2 the chart,
///  - the check-in card surfaces ONLY inside an open, unanswered window,
///  - a completed check-in appends (never overwrites) and marks the window done,
///  - the trend gains exactly one point per window even on a re-check-in,
///  - the check-in reuses the SAME confidence scale as the interview.
final class MyPathDashboardModuleTests: XCTestCase {

    private func checkIn(
        window: String,
        confidence: Int?,
        secondsFromEpoch: TimeInterval = 1_700_000_000
    ) -> MyPathCheckIn {
        MyPathCheckIn(windowID: window, takenAt: Date(timeIntervalSince1970: secondsFromEpoch), confidence: confidence)
    }

    // MARK: - Trend visibility threshold (plan §6·3)

    func testTrendHiddenWithNoPoints() {
        XCTAssertEqual(MyPathTrendLineModule.presentation(for: []), .hidden)
    }

    func testTrendHiddenWithOnlyAConfidencelessPoint() {
        // A check-in that skipped confidence is not a plottable trend point, so
        // the confidence trend stays hidden — never a fake single dot.
        let series = [checkIn(window: "semester-start-fall-2026", confidence: nil)]
        XCTAssertEqual(MyPathTrendLineModule.presentation(for: series), .hidden)
    }

    func testTrendSingleStateWithOnePoint() {
        let point = checkIn(window: "semester-start-fall-2026", confidence: 40)
        guard case .single(let shown) = MyPathTrendLineModule.presentation(for: [point]) else {
            return XCTFail("One confidence point must yield the honest single state, not a chart")
        }
        XCTAssertEqual(shown.id, point.id)
    }

    func testTrendChartAppearsAtTwoPoints() {
        let series = [
            checkIn(window: "semester-start-fall-2026", confidence: 40, secondsFromEpoch: 1_700_000_000),
            checkIn(window: "registration-fall-2026", confidence: 60, secondsFromEpoch: 1_700_100_000)
        ]
        guard case .chart(let points) = MyPathTrendLineModule.presentation(for: series) else {
            return XCTFail("Two confidence points must render the chart")
        }
        XCTAssertEqual(points.count, 2)
    }

    func testTrendChartIgnoresConfidencelessPointsInThreshold() {
        // One real point + one skipped-confidence point is still only ONE
        // plottable point → the honest single state, not a chart.
        let series = [
            checkIn(window: "semester-start-fall-2026", confidence: 50),
            checkIn(window: "registration-fall-2026", confidence: nil)
        ]
        guard case .single = MyPathTrendLineModule.presentation(for: series) else {
            return XCTFail("A lone confidence-bearing point must not be charted")
        }
    }

    // MARK: - Window short labels (trend x-axis)

    func testWindowShortLabelResolvesFromID() {
        XCTAssertEqual(MyPathMilestoneWindow.shortLabel(forWindowID: "semester-start-fall-2026"), "Fall start")
        XCTAssertEqual(MyPathMilestoneWindow.shortLabel(forWindowID: "registration-spring-2027"), "Spring reg.")
        XCTAssertEqual(MyPathMilestoneWindow.shortLabel(forWindowID: "summer-midpoint-2026"), "Summer")
        // Semester-end must not be mistaken for semester-start (slug-prefix guard).
        XCTAssertEqual(MyPathMilestoneWindow.kind(forWindowID: "semester-end-fall-2026"), .semesterEndFall)
        // An unrecognized id falls back neutrally, never crashes.
        XCTAssertEqual(MyPathMilestoneWindow.shortLabel(forWindowID: "not-a-window"), "Check-in")
    }

    // MARK: - Check-in card visibility (plan §6·4)
    //
    // The card's real gate is: an open window exists AND it hasn't been answered.
    // These exercise that predicate through the AppSession API the card calls.

    @MainActor
    private func makeActiveSession() -> AppSession {
        let suite = "MyPathDashboardModuleTests.\(UUID().uuidString)"
        let session = AppSession(defaults: UserDefaults(suiteName: suite)!)
        session.myPath = MyPathContext(
            lifecycleState: .active,
            anchor: MyPathAnchor(label: "Finance", type: .major, cluster: .businessFinance),
            interview: MyPathInterviewData(
                confidence: 60,
                goalSelections: [.findBestFit, .maximizeSalary],
                primaryGoal: .findBestFit,
                strengthSelections: [.quantitativeReasoning, .analyticalProblemSolving]
            )
        )
        return session
    }

    private func fixedCalendar() -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ cal: Calendar) -> Date {
        var comps = DateComponents(); comps.year = y; comps.month = m; comps.day = d; comps.hour = 12
        return cal.date(from: comps)!
    }

    @MainActor
    func testCardHasWindowButNotYetAnsweredWhenInsideOpenWindow() {
        let session = makeActiveSession()
        let inWindow = date(2026, 9, 1, fixedCalendar())
        let window = session.currentOpenMilestoneWindow(on: inWindow)
        XCTAssertNotNil(window, "A date inside the semester-start window must open a window")
        XCTAssertFalse(session.hasCheckedIn(in: window!), "A fresh account has not answered — the card should surface")
    }

    @MainActor
    func testCardHiddenBetweenWindows() {
        let session = makeActiveSession()
        // Mid-January: after fall end, before spring registration.
        let between = date(2027, 1, 10, fixedCalendar())
        XCTAssertNil(session.currentOpenMilestoneWindow(on: between), "No open window ⇒ no card")
    }

    @MainActor
    func testCardResolvesAfterCheckIn() {
        let session = makeActiveSession()
        let inWindow = date(2026, 9, 1, fixedCalendar())
        let window = session.currentOpenMilestoneWindow(on: inWindow)!

        session.applyCheckIn(MyPathCheckIn(windowID: window.windowID, takenAt: inWindow, confidence: 70, concern: .rightFit))

        XCTAssertTrue(session.hasCheckedIn(in: window), "Once answered, the window reads as done — the card resolves")
    }

    // MARK: - Micro-interview submit → applyCheckIn wiring (plan §8)

    @MainActor
    func testMicroInterviewSubmitAppendsPointAndMarksWindow() {
        let session = makeActiveSession()
        XCTAssertTrue(session.myPathTrendSeries.isEmpty)

        // The check-in a completed micro-interview constructs (confidence +
        // concern required; change optional).
        let submitted = MyPathCheckIn(
            windowID: "registration-fall-2026",
            takenAt: Date(timeIntervalSince1970: 1_700_000_000),
            confidence: 65,
            concern: .jobOutlook,
            change: .fieldOrJobNews
        )
        session.applyCheckIn(submitted)

        XCTAssertEqual(session.myPathCheckIns.count, 1, "Submit appends exactly one check-in")
        XCTAssertEqual(session.myPathTrendSeries.count, 1, "The trend gains one point")
        XCTAssertEqual(session.myPathTrendSeries.first?.confidence, 65)
    }

    @MainActor
    func testReCheckInSameWindowKeepsHistoryButOneTrendPoint() {
        let session = makeActiveSession()
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        session.applyCheckIn(MyPathCheckIn(windowID: "registration-fall-2026", takenAt: base, confidence: 30, concern: .rightFit))
        session.applyCheckIn(MyPathCheckIn(windowID: "registration-fall-2026", takenAt: base.addingTimeInterval(600), confidence: 85, concern: .noneRightNow))

        XCTAssertEqual(session.myPathCheckIns.count, 2, "History is append-only — both survive")
        XCTAssertEqual(session.myPathTrendSeries.count, 1, "The trend shows one point per window")
        XCTAssertEqual(session.myPathTrendSeries.first?.confidence, 85, "Newest represents the window")
    }

    // MARK: - Confidence scale parity with the interview (plan §8)

    func testCheckInFallbackScaleMatchesInterviewConfidenceScale() {
        // The fallback the card uses when the pool is unavailable must mirror the
        // interview's `confidence_level` scale so trend points stay comparable.
        let fallback = MyPathCheckInCard.defaultConfidenceScale
        XCTAssertEqual(fallback.min, 0)
        XCTAssertEqual(fallback.max, 100)
        XCTAssertEqual(fallback.step, 25)
    }
}
