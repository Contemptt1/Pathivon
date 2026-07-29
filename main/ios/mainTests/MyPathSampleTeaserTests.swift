import XCTest
@testable import main

/// The free-tier sample teaser's cast (simulator remodel S5-B, plan §7·a).
///
/// The teaser's honesty rests on two structural facts these tests pin down:
/// every interest cluster resolves to a fictional persona (so nobody ever sees
/// an empty or wrong-field sample), and the sample's numbers are COMPUTED by
/// the real engine from the persona's inputs rather than hardcoded.
final class MyPathSampleCastTests: XCTestCase {

    func testEveryClusterHasAPersona() {
        for cluster in FeedInterestCluster.allCases {
            XCTAssertNotNil(
                MyPathSampleCast.all[cluster],
                "Missing sample persona for \(cluster.rawValue) — the teaser must have a same-field sample for every interest area (plan §7·a)"
            )
        }
    }

    func testPersonaMatchesTheRequestedCluster() {
        for cluster in FeedInterestCluster.allCases {
            XCTAssertEqual(
                MyPathSampleCast.persona(for: cluster).cluster,
                cluster,
                "persona(for:) must return the persona cast for that cluster, not a neighbour's"
            )
        }
    }

    func testUnknownClusterFallsBackToDefaultPersona() {
        XCTAssertEqual(
            MyPathSampleCast.persona(for: nil).cluster,
            MyPathSampleCast.defaultCluster,
            "A viewer who skipped the interest capture must still get the default sample (plan §7·a)"
        )
        XCTAssertEqual(MyPathSampleCast.persona(for: nil), MyPathSampleCast.maya)
    }

    func testDefaultClusterIsActuallyCast() {
        XCTAssertNotNil(
            MyPathSampleCast.all[MyPathSampleCast.defaultCluster],
            "The fallback cluster must exist in the cast, or persona(for:) degrades to its last-resort branch"
        )
    }

    func testPersonasAreDistinctAndNamed() {
        let names = Set(MyPathSampleCast.all.values.map(\.name))
        XCTAssertEqual(
            names.count, MyPathSampleCast.all.count,
            "Each sample student should be a distinct person — a repeated name across fields reads as a template, not a sample"
        )
        for persona in MyPathSampleCast.all.values {
            XCTAssertFalse(persona.name.isEmpty, "A sample with no name can't be labelled as a sample")
            XCTAssertFalse(persona.fieldLabel.isEmpty)
            XCTAssertFalse(persona.standing.isEmpty)
        }
    }

    // MARK: Viewer → cluster resolution

    func testSeededInterestWins() {
        let seed = FeedInterestSeed(clusters: [.healthMedicine, .artsDesignMedia])
        XCTAssertEqual(
            MyPathSampleCast.cluster(forSeed: seed, profile: .sample),
            .healthMedicine,
            "The onboarding interest capture is the explicit signal and takes priority"
        )
    }

    func testFallsBackToTheViewersDeclaredMajor() {
        var profile = StudentProfile.sample
        profile.currentMajor = "Computer Science"
        XCTAssertEqual(
            MyPathSampleCast.cluster(forSeed: nil, profile: profile),
            .technologyComputing,
            "No interest capture → their declared major is still their own area"
        )
    }

    func testEmptySeedAndNoMajorResolvesNil() {
        XCTAssertNil(
            MyPathSampleCast.cluster(forSeed: FeedInterestSeed(), profile: .sample),
            "Nothing known → nil, which persona(for:) turns into the default sample"
        )
    }

    // MARK: The sample read is computed, not fabricated

    func testSampleReadIsProducedByTheRealEngine() {
        let engine = PathScenarioEngine()
        for cluster in FeedInterestCluster.allCases {
            let persona = MyPathSampleCast.persona(for: cluster)
            let read = persona.read(engine: engine)

            XCTAssertEqual(
                read.anchor.label, persona.anchorMajor,
                "The sample read must be anchored on the persona's own field"
            )
            XCTAssertTrue(
                (0...100).contains(read.anchor.matchPercent),
                "\(persona.name)'s match must be a real engine score in range, not a placeholder"
            )
            XCTAssertFalse(
                read.anchor.rationale.isEmpty,
                "A worked sample must show its work — the engine's rationale lines are the point"
            )
        }
    }

    func testSampleReadIsDeterministicForTheSamePersona() {
        let engine = PathScenarioEngine()
        let persona = MyPathSampleCast.maya
        XCTAssertEqual(
            persona.read(engine: engine).anchor.matchPercent,
            persona.read(engine: engine).anchor.matchPercent,
            "Same inputs, same score — the teaser must not shift under the viewer"
        )
    }

    func testDifferentPersonasScoreDifferently() {
        let engine = PathScenarioEngine()
        let scores = Set(
            FeedInterestCluster.allCases.map {
                MyPathSampleCast.persona(for: $0).read(engine: engine).anchor.matchPercent
            }
        )
        XCTAssertGreaterThan(
            scores.count, 1,
            "If every sample scored identically the number would be decorative, not computed"
        )
    }

    /// The persona's answers must actually reach the engine's scoring surface —
    /// otherwise the sample would be a real read of nothing.
    func testPersonaInterviewInputsAreCarried() {
        let persona = MyPathSampleCast.maya
        XCTAssertEqual(persona.interview.confidence, persona.confidence)
        XCTAssertEqual(persona.interview.primaryGoal, persona.primaryGoal)
        XCTAssertEqual(persona.interview.strengthSelections, persona.strengths)
        XCTAssertEqual(persona.profile.currentMajorValue, persona.anchorMajor)
        XCTAssertEqual(persona.profile.alternateMajor, persona.alternateMajor)
    }
}

/// The routing contract S5-B adds on top of S5-A's gate: `.teaser` is the state
/// `MyPathRootView` renders the sample against, and it must stay unreachable
/// for real accounts while the gate is off.
final class MyPathTeaserRoutingTests: XCTestCase {

    func testTeaserBranchIsUnreachableWhileTheGateIsOff() {
        XCTAssertFalse(
            MyPathAccess.gateActive,
            "Gate must stay off until purchases exist — see MyPathAccess"
        )
        for plus in [true, false] {
            for grant in [true, false] {
                XCTAssertEqual(
                    MyPathAccess.accessState(plusEntitlement: plus, simAccessFlag: grant),
                    .granted,
                    "No real account may be routed to the teaser today (plus:\(plus) grant:\(grant))"
                )
            }
        }
    }

    func testTeaserIsWhatAnUngrantedAccountGetsOnceTheGateIsOn() {
        // Mirrors what MyPathRootView.emptyEntry branches on, using the same
        // test-only override S5-A exposes.
        let ungranted = MyPathAccess.isInterviewEntryEnabled(
            plusEntitlement: false, simAccessFlag: false, gateActiveOverride: true
        )
        XCTAssertFalse(ungranted, "Gate on + no entitlement + no grant → no interview entry")

        let granted = MyPathAccess.isInterviewEntryEnabled(
            plusEntitlement: false, simAccessFlag: true, gateActiveOverride: true
        )
        XCTAssertTrue(granted, "An Ops grant keeps the real entry point, not the teaser")
    }
}
