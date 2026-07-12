import XCTest
@testable import main

/// Simulator remodel S1 — cluster taxonomy (plan §5·i).
/// The CIP→cluster mapping must be exhaustive and every app major must resolve;
/// no silent unmapped majors, no crashes, no invented clusters.
final class MyPathTaxonomyTests: XCTestCase {

    // MARK: - CIP family → cluster table

    func testEveryMappedFamilyResolvesToACluster() {
        for (family, _) in CIPFamilyCluster.table {
            XCTAssertNotNil(
                CIPFamilyCluster.cluster(forCIPCode: family + ".0000"),
                "CIP family \(family) must resolve to a cluster"
            )
        }
    }

    func testCIPCodeUsesTwoDigitFamilyPrefix() {
        // 52.0801 (Finance) → businessFinance regardless of the sub-code.
        XCTAssertEqual(CIPFamilyCluster.cluster(forCIPCode: "52.0801"), .businessFinance)
        XCTAssertEqual(CIPFamilyCluster.cluster(forCIPCode: "11.0701"), .technologyComputing)
        XCTAssertEqual(CIPFamilyCluster.cluster(forCIPCode: "51.3801"), .healthMedicine)
    }

    func testUndefinedFamilyFailsClosedToGeneral() {
        // 99 (undefined) is intentionally absent → general fallback (nil).
        XCTAssertNil(CIPFamilyCluster.cluster(forCIPCode: "99.0000"))
    }

    // MARK: - Coverage: every app major resolves (the §5·i coverage test)

    func testAllOnboardingMajorsResolveToACluster() {
        var unresolved: [String] = []
        for major in OnboardingOptions.majors {
            // Offline path (no insights) — determinism must not depend on the export.
            if MajorTaxonomy.cluster(for: major, insights: []) == nil {
                unresolved.append(major)
            }
        }
        XCTAssertTrue(
            unresolved.isEmpty,
            "Every app major must resolve to a cluster; unresolved: \(unresolved)"
        )
    }

    func testMajorResolutionIsSpecificWhereItMatters() {
        // Compound majors must not mis-route on a generic token.
        XCTAssertEqual(MajorTaxonomy.cluster(for: "Software Engineering"), .technologyComputing)
        XCTAssertEqual(MajorTaxonomy.cluster(for: "Computer Engineering"), .engineeringManufacturing)
        XCTAssertEqual(MajorTaxonomy.cluster(for: "Music Business"), .businessFinance)
        XCTAssertEqual(MajorTaxonomy.cluster(for: "Music Education"), .educationHumanServices)
        XCTAssertEqual(MajorTaxonomy.cluster(for: "Finance"), .businessFinance)
        XCTAssertEqual(MajorTaxonomy.cluster(for: "Nursing"), .healthMedicine)
        XCTAssertEqual(MajorTaxonomy.cluster(for: "Graphic Design"), .artsDesignMedia)
        XCTAssertEqual(MajorTaxonomy.cluster(for: "Construction Management"), .tradesSkilledLabor)
    }

    func testUnknownMajorFailsClosed() {
        XCTAssertNil(MajorTaxonomy.cluster(for: "Underwater Basket Weaving", insights: []))
        XCTAssertNil(MajorTaxonomy.cluster(for: "", insights: []))
    }

    // MARK: - Adjacency

    func testAdjacencyNeighboursCoverAllClusters() {
        for cluster in FeedInterestCluster.allCases {
            let neighbours = ClusterAdjacency.neighbours[cluster] ?? []
            XCTAssertFalse(neighbours.isEmpty, "\(cluster) must have adjacency neighbours")
            XCTAssertFalse(neighbours.contains(cluster), "\(cluster) must not neighbour itself")
        }
    }

    func testAdjacencyCandidatesAreRealResolvableMajors() {
        let candidates = ClusterAdjacency.adjacentCandidates(for: .businessFinance)
        XCTAssertFalse(candidates.isEmpty)
        for candidate in candidates {
            XCTAssertNotNil(
                MajorTaxonomy.cluster(for: candidate.label),
                "Adjacency representative \(candidate.label) must itself resolve to a cluster"
            )
        }
    }
}
