import XCTest
@testable import main

// Verifies the occupation-insights export is actually shipped inside the app
// bundle, so Explore "Paths" renders on Release/device/TestFlight builds — not
// only in the simulator via the DEBUG hardcoded developer path.
//
// `mainTests` is a hosted test target (TEST_HOST → main.app), so `Bundle.main`
// here is the *app* bundle. If the export is missing from the app target's
// Resources build phase, `bundledInsightsFileURL()` returns nil and these
// tests fail — which is exactly the release blocker they guard against.
final class OccupationInsightBundleTests: XCTestCase {

    func testInsightsExportIsBundledInAppBundle() {
        let url = OccupationInsightService.bundledInsightsFileURL()
        XCTAssertNotNil(
            url,
            "The insights export is not in the app bundle. Add data/product_app_bridge/insights/latest.json to the main target's Resources build phase — otherwise Explore Paths is empty on device/TestFlight."
        )
    }

    func testBundledInsightsLoadFromBundleWithoutDebugPathOrLaunchArg() {
        // Prove the *bundle* copy is complete and gate-valid on its own,
        // independent of the DEBUG developer path or -PathivonInsightsFile.
        guard let url = OccupationInsightService.bundledInsightsFileURL() else {
            return XCTFail("No bundled insights resource to load — see testInsightsExportIsBundledInAppBundle.")
        }

        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            return XCTFail("Failed to read bundled insights at \(url.path): \(error)")
        }

        let file: InsightExportFile
        do {
            file = try JSONDecoder().decode(InsightExportFile.self, from: data)
        } catch {
            return XCTFail("Bundled insights failed to decode: \(error)")
        }

        // Same gates the app applies at runtime — a bundled-but-rejected file
        // would still leave Paths empty, so assert it passes cleanly.
        let diagnostics = OccupationInsightService.validate(file: file)
        XCTAssertEqual(diagnostics, [], "Bundled insights export failed validation: \(diagnostics)")
        XCTAssertFalse(file.insights.isEmpty, "Bundled insights export decoded to zero insights.")
        XCTAssertEqual(
            file.insights.count,
            file.exportMetadata.insightCount,
            "Bundled insight count does not match export metadata."
        )
        XCTAssertTrue(
            file.exportMetadata.approvedForProduct,
            "Bundled export must be founder-approved (approved_for_product = true)."
        )
        XCTAssertFalse(
            file.exportMetadata.liveInProduction,
            "Bundled export must stay staged (live_in_production = false)."
        )
    }

    // MARK: - Subject matching (fail-closed)
    //
    // Preserved from the archived PathScenarioEngineTests (simulator remodel S2):
    // OccupationInsightService.match survives as the citation trail's lookup, so
    // it must resolve real subjects (case-insensitively) and refuse unknown or
    // empty ones — no fuzzy match means no fabricated citation.
    func testInsightSubjectMatchingIsFailClosed() {
        let insights = [
            OccupationInsight(
                cipCode: "11.0701",
                cipTitle: "Computer Science",
                occupations: [
                    InsightOccupation(
                        socCode: "15-1252",
                        title: "Software Developers",
                        employment: 1_866_720,
                        medianWage: nil,
                        projection: nil
                    )
                ]
            )
        ]
        XCTAssertNotNil(OccupationInsightService.match(subject: "Computer Science", in: insights))
        XCTAssertNotNil(OccupationInsightService.match(subject: "computer science", in: insights))
        XCTAssertNil(OccupationInsightService.match(subject: "Underwater Basket Weaving", in: insights))
        XCTAssertNil(OccupationInsightService.match(subject: "", in: insights))
    }
}
