import XCTest
@testable import main

/// Simulator remodel S3 — the question-pool loader + coverage contract
/// (plan §5·i). The pool is the single reviewable authored surface; these tests
/// keep it schema-valid, exhaustive, and fail-closed (no unmapped traits, every
/// cluster resolvable).
final class MyPathQuestionPoolTests: XCTestCase {

    private func loadPool() throws -> MyPathQuestionPool {
        try MyPathQuestionPool.load()
    }

    func testPoolLoadsFromBundle() throws {
        let pool = try loadPool()
        XCTAssertEqual(pool.schemaVersion, 1)
        XCTAssertFalse(pool.poolVersion.isEmpty)
        XCTAssertFalse(pool.questions.isEmpty)
    }

    func testPoolValidatesClean() throws {
        let pool = try loadPool()
        let problems = pool.validate()
        XCTAssertTrue(problems.isEmpty, "Pool validation problems:\n" + problems.joined(separator: "\n"))
    }

    func testEveryClusterHasFullStrengthAndResilienceSets() throws {
        let pool = try loadPool()
        for cluster in FeedInterestCluster.allCases {
            let strengths = pool.strengthSets[cluster.rawValue] ?? []
            let resilience = pool.resilienceSets[cluster.rawValue] ?? []
            XCTAssertGreaterThanOrEqual(strengths.count, 8, "\(cluster.rawValue) strengths")
            XCTAssertGreaterThanOrEqual(resilience.count, 6, "\(cluster.rawValue) resilience")
        }
        // The general fallback (13th set) exists.
        XCTAssertGreaterThanOrEqual((pool.strengthSets["general"] ?? []).count, 8)
        XCTAssertGreaterThanOrEqual((pool.resilienceSets["general"] ?? []).count, 6)
    }

    func testEveryStrengthOptionMapsToRealTrait() throws {
        let pool = try loadPool()
        let valid = Set(StrengthTrait.allCases.map(\.rawValue))
        for (_, set) in pool.strengthSets {
            for option in set {
                XCTAssertFalse(option.traits.isEmpty, "\(option.id) has no traits")
                for trait in option.traits {
                    XCTAssertTrue(valid.contains(trait), "\(option.id) → unknown strength trait \(trait)")
                }
            }
        }
    }

    func testEveryResilienceOptionMapsToRealTrait() throws {
        let pool = try loadPool()
        let valid = Set(ResilienceTrait.allCases.map(\.rawValue))
        for (_, set) in pool.resilienceSets {
            for option in set {
                XCTAssertFalse(option.traits.isEmpty, "\(option.id) has no traits")
                for trait in option.traits {
                    XCTAssertTrue(valid.contains(trait), "\(option.id) → unknown resilience trait \(trait)")
                }
            }
        }
    }

    /// Coverage: every cluster resolves to a non-empty option set (the general
    /// fallback guarantees this even for nil), so no cluster is ever unresolvable.
    func testEveryClusterResolvesToOptions() throws {
        let pool = try loadPool()
        for cluster in FeedInterestCluster.allCases {
            XCTAssertFalse(pool.strengthOptions(for: cluster).isEmpty)
            XCTAssertFalse(pool.resilienceOptions(for: cluster).isEmpty)
        }
        // Unresolved cluster (nil) → general set, never empty (fail-closed).
        XCTAssertFalse(pool.strengthOptions(for: nil).isEmpty)
        XCTAssertFalse(pool.resilienceOptions(for: nil).isEmpty)
    }

    /// Coverage: every major the app ships resolves to a cluster that has a set.
    func testEveryAppMajorResolvesToACoveredCluster() throws {
        let pool = try loadPool()
        for major in OnboardingOptions.majors {
            let cluster = MajorTaxonomy.cluster(for: major)
            // nil is allowed (→ general set); any resolved cluster must have a set.
            if let cluster {
                XCTAssertNotNil(pool.strengthSets[cluster.rawValue], "\(major) → \(cluster.rawValue) missing strengths")
                XCTAssertNotNil(pool.resilienceSets[cluster.rawValue], "\(major) → \(cluster.rawValue) missing resilience")
            }
            // Either way, options resolve non-empty.
            XCTAssertFalse(pool.strengthOptions(for: cluster).isEmpty, "\(major) strengths empty")
        }
    }

    func testBranchRulesReferenceRealFollowUps() throws {
        let pool = try loadPool()
        XCTAssertFalse(pool.branchRules.isEmpty)
        for rule in pool.branchRules {
            let followUp = pool.question(id: rule.followUpID)
            XCTAssertNotNil(followUp, "rule \(rule.id) missing follow-up")
            XCTAssertEqual(followUp?.isFollowUp, true, "rule \(rule.id) follow-up not phase followup")
        }
    }

    func testTimeWorkOptionsMapToConstraintPseudoTraits() throws {
        let pool = try loadPool()
        let ids = Set(pool.timeWorkOptions.flatMap(\.traits))
        XCTAssertTrue(ids.isSubset(of: ["timeConstrained", "worksWhileStudying"]))
    }
}
