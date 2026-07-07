import XCTest
@testable import main

// Unit tests for the pure catalog helpers behind Explore "Paths" (D10).
// These cover matching, formatting, and the trust invariants (only cited
// figures render; projections always carry a caveat).

final class ExplorePathsCatalogTests: XCTestCase {

    // MARK: Fixtures

    private func wage(_ value: Double, label: String = "BLS OEWS, May 2025") -> InsightWageCitation {
        InsightWageCitation(
            value: value,
            vintage: "2025",
            sourceId: "bls-oews",
            sourceLabel: label,
            sourceUrl: "https://www.bls.gov/oes/",
            recordId: "wage.\(value)"
        )
    }

    private func projection(_ growth: Double?, caveat: String = "Not a guarantee of any individual outcome.") -> InsightProjection {
        InsightProjection(
            growthPct: growth,
            period: "2024-34",
            vintage: "2024",
            sourceId: "bls-ep",
            sourceLabel: "BLS Employment Projections, 2024-34",
            sourceUrl: "https://www.bls.gov/emp/",
            recordId: "proj.\(growth ?? -999)",
            requiredCaveat: caveat
        )
    }

    private func occupation(
        _ title: String,
        soc: String,
        employment: Double?,
        wageValue: Double?,
        growth: Double?
    ) -> InsightOccupation {
        InsightOccupation(
            socCode: soc,
            title: title,
            employment: employment,
            medianWage: wageValue.map { wage($0) },
            projection: growth == nil ? nil : projection(growth)
        )
    }

    private func csInsight() -> OccupationInsight {
        OccupationInsight(
            cipCode: "11.0701",
            cipTitle: "Computer Science",
            occupations: [
                occupation("Software Developers", soc: "15-1252", employment: 1_692_100, wageValue: 132_270, growth: 17.9),
                occupation("Web Developers", soc: "15-1254", employment: 92_700, wageValue: 84_960, growth: 8.2),
                occupation("Uncited Role", soc: "15-9999", employment: 5_000, wageValue: nil, growth: nil)
            ]
        )
    }

    // MARK: Search

    func testSearchMatchesFieldTitle() {
        let results = ExplorePathsCatalog.search("computer", in: [csInsight()])
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.cipCode, "11.0701")
    }

    func testSearchMatchesOccupationTitle() {
        let results = ExplorePathsCatalog.search("web developer", in: [csInsight()])
        XCTAssertEqual(results.first?.cipCode, "11.0701")
    }

    func testEmptyQueryReturnsNothing() {
        XCTAssertTrue(ExplorePathsCatalog.search("   ", in: [csInsight()]).isEmpty)
    }

    func testSearchRespectsLimit() {
        let many = (0..<40).map { i in
            OccupationInsight(cipCode: "50.\(i)", cipTitle: "Design Field \(i)", occupations: [])
        }
        let results = ExplorePathsCatalog.search("design", in: many, limit: 25)
        XCTAssertEqual(results.count, 25)
    }

    // MARK: Related fields (same 2-digit CIP family)

    func testRelatedSharesFamilyExcludesAnchor() {
        let anchor = csInsight()
        let sibling = OccupationInsight(cipCode: "11.0801", cipTitle: "Web Development", occupations: [])
        let unrelated = OccupationInsight(cipCode: "26.0101", cipTitle: "Biology", occupations: [])

        let related = ExplorePathsCatalog.related(to: anchor, in: [anchor, sibling, unrelated])
        XCTAssertEqual(related.map(\.cipCode), ["11.0801"])
    }

    // MARK: Display occupations — trust invariant: only cited figures render

    func testDisplayOccupationsDropsUncitedAndSortsByEmployment() {
        let display = ExplorePathsCatalog.displayOccupations(for: csInsight())
        XCTAssertEqual(display.map(\.title), ["Software Developers", "Web Developers"])
        XCTAssertFalse(display.contains { $0.title == "Uncited Role" })
    }

    // MARK: Formatting

    func testWageFormatIsUSDNoCents() {
        XCTAssertEqual(ExplorePathsCatalog.formattedWage(132_270), "$132,270")
    }

    func testGrowthFormatCarriesSign() {
        XCTAssertEqual(ExplorePathsCatalog.formattedGrowth(17.9), "+17.9%")
        XCTAssertEqual(ExplorePathsCatalog.formattedGrowth(-14.6), "-14.6%")
        XCTAssertNil(ExplorePathsCatalog.formattedGrowth(nil))
    }

    func testSourceLineCombinesWageAndProjection() {
        let occ = occupation("Software Developers", soc: "15-1252", employment: 1, wageValue: 132_270, growth: 17.9)
        XCTAssertEqual(
            ExplorePathsCatalog.sourceLine(for: occ),
            "BLS OEWS, May 2025 · BLS Employment Projections, 2024-34"
        )
    }

    func testSourceLineOmitsProjectionWhenGrowthMissing() {
        let occ = occupation("Role", soc: "x", employment: 1, wageValue: 50_000, growth: nil)
        XCTAssertEqual(ExplorePathsCatalog.sourceLine(for: occ), "BLS OEWS, May 2025")
    }

    // MARK: Trust invariant — every projection carries a caveat

    func testCaveatsAreDeduplicatedAndPresent() {
        let caveats = ExplorePathsCatalog.caveats(for: csInsight())
        XCTAssertEqual(caveats.count, 1, "Standardized caveat should dedupe to one")
        XCTAssertFalse(caveats[0].isEmpty)
    }

    func testSourcePairsAreDistinct() {
        let pairs = ExplorePathsCatalog.sourcePairs(for: csInsight())
        let labels = pairs.map(\.label)
        XCTAssertEqual(Set(labels).count, labels.count, "No duplicate source labels")
        XCTAssertTrue(labels.contains("BLS OEWS, May 2025"))
        XCTAssertTrue(labels.contains("BLS Employment Projections, 2024-34"))
    }
}
