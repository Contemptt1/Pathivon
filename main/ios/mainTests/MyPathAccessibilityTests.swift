import XCTest
@testable import main

/// Simulator remodel S6-A — accessibility hardening of the Path Finder surfaces.
///
/// These cover the strings a VoiceOver user hears where a sighted user reads a
/// *picture*: the hand-drawn trend polyline (invisible to the accessibility
/// tree without a synthesized label) and the sample teaser's match meter (whose
/// "SAMPLE" framing is otherwise carried only by a visual banner). Both are
/// honesty-critical, so they are pinned by tests rather than left to inspection:
///
///  - the trend summary is derived correctly from a series, names every number
///    as SELF-REPORTED confidence, and never says "match",
///  - the meter's label carries the sample framing when — and only when — it is
///    showing a fictional student's score,
///  - the interview progress bar reports progress COARSELY (plan §5 hides the
///    exact % until the reveal, so VoiceOver must not leak it),
///  - the scale control's endpoints name themselves (its glyphs are mute).
final class MyPathAccessibilityTests: XCTestCase {

    // MARK: Fixtures

    private func point(_ windowID: String, _ confidence: Int?) -> MyPathCheckIn {
        MyPathCheckIn(windowID: windowID, takenAt: Date(), confidence: confidence)
    }

    // MARK: Trend chart — the polyline's spoken/large-type representation

    func testTrendSummaryDescribesEveryPointInOrder() {
        let summary = MyPathTrendLineModule.accessibilitySummary(for: [
            point("registration-fall-2026", 60),
            point("semester-end-fall-2026", 70),
            point("semester-start-fall-2027", 75)
        ])

        XCTAssertTrue(summary.hasPrefix("3 check-ins, self-reported confidence out of 100."), summary)
        XCTAssertTrue(summary.contains("Fall registration season: 60"), summary)
        XCTAssertTrue(summary.contains("End of the fall semester: 70"), summary)
        XCTAssertTrue(summary.contains("Start of semester: 75"), summary)

        // Order is meaningful — a trend read out of sequence is a wrong trend.
        let first = summary.range(of: "Fall registration season: 60")!.lowerBound
        let last = summary.range(of: "Start of semester: 75")!.lowerBound
        XCTAssertLessThan(first, last)
    }

    func testTrendSummaryExpandsAbbreviatedWindowLabels() {
        // The in-plot labels are abbreviated to fit the lanes ("Fall reg."); a
        // screen reader pronouncing "reg." is not a label, so the spoken form
        // has to use the full milestone name.
        let summary = MyPathTrendLineModule.accessibilitySummary(for: [
            point("registration-fall-2026", 40),
            point("registration-spring-2027", 55)
        ])
        XCTAssertEqual(MyPathMilestoneWindow.shortLabel(forWindowID: "registration-fall-2026"), "Fall reg.")
        XCTAssertFalse(summary.contains("Fall reg."), summary)
        XCTAssertTrue(summary.contains("Fall registration season"), summary)
        XCTAssertTrue(summary.contains("Spring registration season"), summary)
    }

    func testTrendSummaryReportsDirectionOfTravel() {
        let up = MyPathTrendLineModule.accessibilitySummary(for: [
            point("registration-fall-2026", 40), point("semester-end-fall-2026", 65)
        ])
        XCTAssertTrue(up.contains("Up 25 since the first check-in."), up)

        let down = MyPathTrendLineModule.accessibilitySummary(for: [
            point("registration-fall-2026", 80), point("semester-end-fall-2026", 55)
        ])
        XCTAssertTrue(down.contains("Down 25 since the first check-in."), down)

        let flat = MyPathTrendLineModule.accessibilitySummary(for: [
            point("registration-fall-2026", 50), point("semester-end-fall-2026", 50)
        ])
        XCTAssertTrue(flat.contains("Unchanged since the first check-in."), flat)
    }

    /// HONESTY: a check-in moves the confidence line and NOTHING else. The
    /// spoken form of the chart must never imply it is the engine's match %.
    func testTrendSummaryNeverConflatesConfidenceWithMatch() {
        let summary = MyPathTrendLineModule.accessibilitySummary(for: [
            point("registration-fall-2026", 60), point("semester-end-fall-2026", 75)
        ])
        XCTAssertTrue(summary.lowercased().contains("self-reported confidence"), summary)
        XCTAssertFalse(summary.lowercased().contains("match"), summary)
        XCTAssertFalse(summary.contains("%"), summary)
    }

    func testTrendSummaryClampsOutOfRangeConfidence() {
        let summary = MyPathTrendLineModule.accessibilitySummary(for: [
            point("registration-fall-2026", -10), point("semester-end-fall-2026", 140)
        ])
        XCTAssertTrue(summary.contains("Fall registration season: 0"), summary)
        XCTAssertTrue(summary.contains("End of the fall semester: 100"), summary)
    }

    /// Never an empty/unlabeled element — the module hides itself below two
    /// points, but the string must still be safe if it is ever asked for.
    func testTrendSummaryIsNeverEmpty() {
        XCTAssertFalse(MyPathTrendLineModule.accessibilitySummary(for: []).isEmpty)
        XCTAssertFalse(MyPathTrendLineModule.accessibilitySummary(for: [point("registration-fall-2026", 50)]).isEmpty)
    }

    func testTrendSummaryFallsBackForUnknownWindowID() {
        let summary = MyPathTrendLineModule.accessibilitySummary(for: [
            point("not-a-real-window", 30), point("semester-end-fall-2026", 40)
        ])
        XCTAssertTrue(summary.contains("Check-in: 30"), summary)
    }

    // MARK: Match meter — the sample framing must survive into the a11y tree

    func testMatchMeterLabelIsPlainForTheViewersOwnRead() {
        let label = MyPathMatchMeter.accessibilityLabel(percent: 84, tier: .strong, sampleStudentName: nil)
        XCTAssertEqual(label, "Strong match, 84 percent")
        XCTAssertFalse(label.lowercased().contains("sample"))
    }

    /// HONESTY-CRITICAL. A blind user must not be able to reach the sample's
    /// number without being told whose it is — the same failure mode as the
    /// second-person bug caught in S5-B.
    func testMatchMeterLabelCarriesSampleFramingWithTheNumber() {
        let label = MyPathMatchMeter.accessibilityLabel(percent: 84, tier: .strong, sampleStudentName: "Maya")

        XCTAssertTrue(label.hasPrefix("Sample."), label)
        XCTAssertTrue(label.contains("Maya"), label)
        XCTAssertTrue(label.contains("made-up student"), label)
        XCTAssertTrue(label.contains("not yours"), label)
        // The score itself is still spoken — the sample is shown in full, never
        // blurred or withheld (plan §7·a).
        XCTAssertTrue(label.contains("Strong match, 84 percent"), label)
    }

    func testMatchMeterLabelIgnoresAnEmptySampleName() {
        // A blank name would produce "This is 's score", which frames nothing.
        let label = MyPathMatchMeter.accessibilityLabel(percent: 61, tier: .moderate, sampleStudentName: "")
        XCTAssertEqual(label, "Moderate match, 61 percent")
    }

    func testMatchMeterLabelCoversEveryTier() {
        for tier in [MatchTier.strong, .moderate, .weak] {
            let plain = MyPathMatchMeter.accessibilityLabel(percent: 50, tier: tier, sampleStudentName: nil)
            XCTAssertTrue(plain.contains(tier.title), plain)
            let sample = MyPathMatchMeter.accessibilityLabel(percent: 50, tier: tier, sampleStudentName: "Devon")
            XCTAssertTrue(sample.contains(tier.title), sample)
            XCTAssertTrue(sample.contains("Devon"), sample)
        }
    }

    // MARK: Interview progress — parity without leaking the hidden number

    func testProgressDescriptionIsCoarseAndNeverANumber() {
        let samples: [Double] = [-1, 0, 0.02, 0.2, 0.5, 0.8, 0.99, 1, 2]
        for value in samples {
            let description = MyPathProgressHeader.coarseProgressDescription(value)
            XCTAssertFalse(description.isEmpty)
            // Plan §5: the exact % is hidden until the reveal. The bar shows no
            // number, so VoiceOver must not speak one.
            XCTAssertFalse(description.contains("%"), description)
            XCTAssertNil(description.rangeOfCharacter(from: .decimalDigits), description)
        }
    }

    func testProgressDescriptionMovesMonotonicallyThroughItsBands() {
        XCTAssertEqual(MyPathProgressHeader.coarseProgressDescription(0), "Just started")
        XCTAssertEqual(MyPathProgressHeader.coarseProgressDescription(0.2), "Early on")
        XCTAssertEqual(MyPathProgressHeader.coarseProgressDescription(0.5), "About halfway")
        XCTAssertEqual(MyPathProgressHeader.coarseProgressDescription(0.8), "Most of the way")
        XCTAssertEqual(MyPathProgressHeader.coarseProgressDescription(1.0), "Nearly there")
        // Out-of-range input is clamped, not crashed on.
        XCTAssertEqual(MyPathProgressHeader.coarseProgressDescription(-5), "Just started")
        XCTAssertEqual(MyPathProgressHeader.coarseProgressDescription(9), "Nearly there")
    }

    // MARK: Scale control — the glyphs (○ ◔ ◑ ◕ ●) are mute to a screen reader

    func testScaleStepLabelsNameTheEndpoints() {
        let config = MyPathCheckInCard.defaultConfidenceScale

        let low = MyPathScaleControl.stepAccessibilityLabel(step: config.min, config: config)
        XCTAssertEqual(low, "0 out of 100, Not sure yet")

        let high = MyPathScaleControl.stepAccessibilityLabel(step: config.max, config: config)
        XCTAssertEqual(high, "100 out of 100, Very sure")

        // Interior steps stay terse — the endpoints are what need naming.
        XCTAssertEqual(MyPathScaleControl.stepAccessibilityLabel(step: 50, config: config), "50 out of 100")
    }
}
