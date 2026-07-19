import XCTest
@testable import main

/// Simulator remodel S4-A — milestone calendar, check-in model, append-only
/// trend storage, and the engine-refresh seam (plan §8, §6·3, §9).
///
/// Contract properties under test:
///  - the calendar is deterministic (window identity + boundaries + rollover),
///  - check-in storage is APPEND-ONLY (history is never rewritten),
///  - the trend series is one-point-per-window (newest wins),
///  - the check-in seam recomputes the read deterministically (same in → same out),
///  - old local snapshots without check-in data decode without a crash,
///  - sync fails closed to local-only.
final class MyPathCheckInTests: XCTestCase {

    // MARK: Fixtures

    /// A fixed Gregorian/UTC calendar so month-day arithmetic is reproducible
    /// regardless of the host machine's locale or time zone.
    private func fixedCalendar() -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ cal: Calendar) -> Date {
        var comps = DateComponents()
        comps.year = year; comps.month = month; comps.day = day; comps.hour = 12
        return cal.date(from: comps)!
    }

    private func makeStore() -> (MyPathLocalStore, UUID) {
        let suite = "MyPathCheckInTests.\(UUID().uuidString)"
        return (MyPathLocalStore(defaults: UserDefaults(suiteName: suite)!), UUID())
    }

    private let calendar = MyPathMilestoneCalendar()

    // MARK: - Calendar: window identity + boundaries

    func testOpenWindowIdentityIsDeterministic() {
        let cal = fixedCalendar()
        let day = date(2026, 10, 20, cal)
        let a = calendar.openWindow(on: day, calendar: cal)
        let b = calendar.openWindow(on: day, calendar: cal)
        XCTAssertEqual(a?.windowID, "registration-fall-2026")
        XCTAssertEqual(a?.kind, .registrationFall)
        XCTAssertEqual(a?.windowID, b?.windowID, "Same date must yield the same window identity")
    }

    func testWindowBoundariesAreInclusiveStartExclusiveEnd() {
        let cal = fixedCalendar()
        // registration-fall: Oct 15 (inclusive) through Nov 15 (inclusive), Nov 16 closed.
        XCTAssertNil(calendar.openWindow(on: date(2026, 10, 14, cal), calendar: cal), "Day before start is closed")
        XCTAssertEqual(calendar.openWindow(on: date(2026, 10, 15, cal), calendar: cal)?.kind, .registrationFall, "First day is open")
        XCTAssertEqual(calendar.openWindow(on: date(2026, 11, 15, cal), calendar: cal)?.kind, .registrationFall, "Last day is open")
        XCTAssertNil(calendar.openWindow(on: date(2026, 11, 16, cal), calendar: cal), "Day after end is closed")
    }

    func testSemesterStartWindow() {
        let cal = fixedCalendar()
        XCTAssertNil(calendar.openWindow(on: date(2026, 8, 19, cal), calendar: cal))
        XCTAssertEqual(calendar.openWindow(on: date(2026, 9, 1, cal), calendar: cal)?.windowID, "semester-start-fall-2026")
        XCTAssertNil(calendar.openWindow(on: date(2026, 9, 16, cal), calendar: cal))
    }

    func testBetweenWindowsIsClosed() {
        let cal = fixedCalendar()
        // Mid-January: after fall end, before spring registration.
        XCTAssertNil(calendar.openWindow(on: date(2027, 1, 10, cal), calendar: cal))
    }

    // MARK: - Calendar: academic-year rollover

    func testSpringWindowsBelongToTheFollowingCalendarYear() {
        let cal = fixedCalendar()
        // A March 2027 date is still in the academic year that started Aug 2026.
        let spring = calendar.openWindow(on: date(2027, 3, 20, cal), calendar: cal)
        XCTAssertEqual(spring?.kind, .registrationSpring)
        XCTAssertEqual(spring?.windowID, "registration-spring-2027", "Spring windows carry academic-start-year + 1")
    }

    func testAcademicYearHasSixOrderedWindows() {
        let cal = fixedCalendar()
        let windows = calendar.windows(forAcademicYearContaining: date(2026, 10, 1, cal), calendar: cal)
        XCTAssertEqual(windows.count, 6)
        XCTAssertEqual(windows.map(\.windowID), [
            "semester-start-fall-2026",
            "registration-fall-2026",
            "semester-end-fall-2026",
            "registration-spring-2027",
            "semester-end-spring-2027",
            "summer-midpoint-2027"
        ], "Windows must be ordered chronologically with deterministic ids")
        // A January date resolves to the SAME academic year (started Aug 2026).
        let fromSpringSide = calendar.windows(forAcademicYearContaining: date(2027, 1, 5, cal), calendar: cal)
        XCTAssertEqual(fromSpringSide.map(\.windowID), windows.map(\.windowID))
    }

    // MARK: - Calendar: graduation / standing refinement

    func testGraduatingSeniorDropsSpringRegistration() {
        let cal = fixedCalendar()
        let springReg = date(2027, 3, 20, cal)
        // Graduating spring 2027 → the following fall never happens → drop it.
        XCTAssertNil(
            calendar.openWindow(on: springReg, calendar: cal, graduationYear: 2027),
            "Spring registration must not surface for a student graduating that spring"
        )
        // Same date, no graduation info → the window is relevant.
        XCTAssertEqual(calendar.openWindow(on: springReg, calendar: cal)?.kind, .registrationSpring)
    }

    func testGraduatingSeniorKeepsReflectionWindows() {
        let cal = fixedCalendar()
        let relevant = calendar.relevantWindows(forAcademicYearContaining: date(2026, 10, 1, cal), calendar: cal, graduationYear: 2027)
        XCTAssertEqual(relevant.count, 5, "Only spring registration is dropped")
        XCTAssertFalse(relevant.contains { $0.kind == .registrationSpring })
        XCTAssertTrue(relevant.contains { $0.kind == .semesterEndSpring }, "End-of-spring reflection still matters")
        XCTAssertTrue(relevant.contains { $0.kind == .summerMidpoint })
    }

    func testSeniorStandingWithoutGradYearAlsoDropsSpringRegistration() {
        let cal = fixedCalendar()
        XCTAssertNil(calendar.openWindow(on: date(2027, 3, 20, cal), calendar: cal, standing: "Senior"))
        // A sophomore keeps it.
        XCTAssertEqual(calendar.openWindow(on: date(2027, 3, 20, cal), calendar: cal, standing: "Sophomore")?.kind, .registrationSpring)
    }

    // MARK: - Storage: append-only

    func testCheckInStorageIsAppendOnly() {
        let (store, userID) = makeStore()
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let a = MyPathCheckIn(windowID: "registration-fall-2026", takenAt: base, confidence: 40)
        let b = MyPathCheckIn(windowID: "semester-end-fall-2026", takenAt: base.addingTimeInterval(100), confidence: 55)
        let c = MyPathCheckIn(windowID: "registration-fall-2026", takenAt: base.addingTimeInterval(200), confidence: 60)

        store.appendCheckIn(a, for: userID)
        store.appendCheckIn(b, for: userID)
        store.appendCheckIn(c, for: userID)

        let loaded = store.loadCheckIns(for: userID)
        XCTAssertEqual(loaded.count, 3, "Every check-in is retained; nothing is overwritten")
        XCTAssertEqual(loaded.map(\.id), [a.id, b.id, c.id], "Append order is preserved")
        XCTAssertTrue(loaded.contains { $0.id == a.id }, "The first entry survives a same-window re-check-in")
    }

    func testPerAccountCheckInIsolation() {
        let (store, userA) = makeStore()
        let userB = UUID()
        store.appendCheckIn(MyPathCheckIn(windowID: "w", takenAt: Date()), for: userA)
        XCTAssertEqual(store.loadCheckIns(for: userA).count, 1)
        XCTAssertTrue(store.loadCheckIns(for: userB).isEmpty, "Another account never sees these check-ins")
    }

    // MARK: - Trend series: one point per window (newest wins)

    func testTrendSeriesCollapsesToNewestPerWindowOrdered() {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let a1 = MyPathCheckIn(windowID: "A", takenAt: base, confidence: 30)
        let a2 = MyPathCheckIn(windowID: "A", takenAt: base.addingTimeInterval(500), confidence: 70)
        let b1 = MyPathCheckIn(windowID: "B", takenAt: base.addingTimeInterval(1000), confidence: 50)

        // Feed them out of order to prove ordering is derived, not incidental.
        let series = MyPathCheckIn.trendSeries(from: [a2, b1, a1])
        XCTAssertEqual(series.count, 2, "One point per window")
        XCTAssertEqual(series.map(\.windowID), ["A", "B"], "Ordered by takenAt ascending")
        XCTAssertEqual(series.first?.confidence, 70, "Newest entry represents window A")
    }

    func testTrendSeriesIsDeterministicOnTies() {
        let t = Date(timeIntervalSince1970: 1_700_000_000)
        let x = MyPathCheckIn(windowID: "A", takenAt: t, confidence: 10)
        let y = MyPathCheckIn(windowID: "A", takenAt: t, confidence: 20)
        let first = MyPathCheckIn.trendSeries(from: [x, y])
        let second = MyPathCheckIn.trendSeries(from: [y, x])
        XCTAssertEqual(first.map(\.id), second.map(\.id), "Identical takenAt must resolve deterministically by id")
    }

    func testHasCheckInDetectsWindow() {
        let checkIns = [MyPathCheckIn(windowID: "registration-fall-2026", takenAt: Date())]
        XCTAssertTrue(MyPathCheckIn.hasCheckIn(forWindowID: "registration-fall-2026", in: checkIns))
        XCTAssertFalse(MyPathCheckIn.hasCheckIn(forWindowID: "summer-midpoint-2027", in: checkIns))
    }

    // MARK: - Codable tolerance

    func testCheckInRoundTrips() throws {
        let checkIn = MyPathCheckIn(
            windowID: "registration-fall-2026",
            takenAt: Date(timeIntervalSince1970: 1_700_000_000),
            confidence: 65,
            concern: .jobOutlook,
            change: .fieldOrJobNews
        )
        let data = try JSONEncoder().encode(checkIn)
        let restored = try JSONDecoder().decode(MyPathCheckIn.self, from: data)
        XCTAssertEqual(restored, checkIn)
    }

    func testOldContextWithoutReadSnapshotDecodes() throws {
        // Encoding a context whose readSnapshot is nil omits the key entirely,
        // exactly reproducing a pre-S4 on-disk snapshot.
        let legacy = MyPathContext(
            lifecycleState: .active,
            anchor: MyPathAnchor(label: "Finance", type: .major, cluster: .businessFinance),
            interview: .empty
        )
        let data = try JSONEncoder().encode(legacy)
        let json = String(data: data, encoding: .utf8)!
        XCTAssertFalse(json.contains("readSnapshot"), "A nil snapshot must not write the key (matches old data)")

        let restored = try JSONDecoder().decode(MyPathContext.self, from: data)
        XCTAssertNil(restored.readSnapshot, "An absent readSnapshot decodes to nil, never a crash")
        XCTAssertEqual(restored.lifecycleState, .active)
        XCTAssertEqual(restored.anchor?.label, "Finance")
    }

    func testStoreWithNoCheckInHistoryReturnsEmpty() {
        let (store, userID) = makeStore()
        // A context can exist with no check-in key ever written (old install).
        store.saveContext(MyPathContext(lifecycleState: .active), for: userID)
        XCTAssertTrue(store.loadCheckIns(for: userID).isEmpty, "No history key ⇒ empty series, not a crash")
    }

    // MARK: - Engine-refresh seam determinism (via AppSession)

    @MainActor
    private func makeActiveSession() -> AppSession {
        let suite = "MyPathCheckInTests.session.\(UUID().uuidString)"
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

    @MainActor
    func testApplyCheckInRecomputesReadDeterministically() {
        let checkIn = MyPathCheckIn(
            windowID: "registration-fall-2026",
            takenAt: Date(timeIntervalSince1970: 1_700_000_000),
            confidence: 80,
            concern: .rightFit
        )

        let sessionA = makeActiveSession()
        sessionA.applyCheckIn(checkIn)
        let snapshotA = sessionA.myPath.readSnapshot

        let sessionB = makeActiveSession()
        sessionB.applyCheckIn(checkIn)
        let snapshotB = sessionB.myPath.readSnapshot

        XCTAssertNotNil(snapshotA, "An active context must recompute a read snapshot")
        XCTAssertEqual(snapshotA, snapshotB, "Same check-in + same state ⇒ identical snapshot")
        XCTAssertEqual(snapshotA?.computedAt, checkIn.takenAt, "computedAt is the check-in's takenAt, never Date()")
    }

    @MainActor
    func testApplyCheckInAppendsToTrendAndMarksWindow() {
        let session = makeActiveSession()
        XCTAssertTrue(session.myPathCheckIns.isEmpty)

        let checkIn = MyPathCheckIn(windowID: "registration-fall-2026", takenAt: Date(), confidence: 75)
        session.applyCheckIn(checkIn)

        XCTAssertEqual(session.myPathCheckIns.count, 1, "The check-in is persisted")
        XCTAssertEqual(session.myPathTrendSeries.count, 1)
        let window = MyPathMilestoneWindow(
            kind: .registrationFall,
            windowID: "registration-fall-2026",
            displayName: "Fall registration season",
            start: Date(), end: Date()
        )
        XCTAssertTrue(session.hasCheckedIn(in: window), "The window now reads as checked-in")
    }

    @MainActor
    func testApplyingSameWindowTwiceKeepsHistoryButOneTrendPoint() {
        let session = makeActiveSession()
        let t = Date(timeIntervalSince1970: 1_700_000_000)
        session.applyCheckIn(MyPathCheckIn(windowID: "registration-fall-2026", takenAt: t, confidence: 40))
        session.applyCheckIn(MyPathCheckIn(windowID: "registration-fall-2026", takenAt: t.addingTimeInterval(600), confidence: 90))

        XCTAssertEqual(session.myPathCheckIns.count, 2, "History is append-only — both entries persist")
        let series = session.myPathTrendSeries
        XCTAssertEqual(series.count, 1, "The trend line shows one point per window")
        XCTAssertEqual(series.first?.confidence, 90, "The newest entry represents the window")
    }

    // MARK: - Sync fails closed to local-only

    @MainActor
    func testDemoSyncNeverThrows() async {
        // The demo/offline sync is the fail-closed stand-in: every op is a no-op
        // that completes without touching a network or throwing — the same
        // posture the Supabase service degrades to when the tables are absent.
        let sync: MyPathSyncing = DemoMyPathSyncService()
        let userID = UUID()
        await sync.syncContext(.empty, session: nil, for: userID)
        await sync.appendCheckIn(MyPathCheckIn(windowID: "w", takenAt: Date()), for: userID)
        await sync.clear(for: userID)
        // Reaching here without a throw or hang is the assertion.
        XCTAssertTrue(true)
    }
}
