import XCTest
@testable import main

/// Tests for the Stage-10 bridge gate checks. These gates are the app-side
/// half of the fact-traceability contract: no unapproved or uncited record
/// may enter the product.
final class ProductBridgeActivationTests: XCTestCase {

    // MARK: - Fixtures

    private func makeRecord(
        approved: Bool = true,
        sourceUrl: String = "https://catalog.example.edu/programs/cs"
    ) -> BridgedProgramRecord {
        BridgedProgramRecord(
            programRecordId: "prog-test-001",
            institutionName: "Test University",
            institutionSlug: "test-university",
            unitId: "999999",
            catalogYear: "2025-2026",
            programName: "Computer Science, B.S.",
            programType: "major",
            degreeLevel: "bachelor",
            department: "Computer Science",
            college: "College of Engineering",
            sourceUrl: sourceUrl,
            evidenceText: "Listed under Programs of Study in the official catalog.",
            approvalRecordPath: "operations/approvals/test.md",
            exportFilePath: "exports/test.json",
            importedAt: "2026-07-01",
            approvedForProduct: approved,
            notYetInProductApp: true
        )
    }

    private func makeBridgeFile(
        stage: Int = 9,
        institutionName: String = "Test University",
        recordCount: Int? = nil,
        liveInProduction: Bool = false,
        records: [BridgedProgramRecord]
    ) -> ProductBridgeFile {
        ProductBridgeFile(
            bridgeMetadata: BridgeMetadata(
                stage: stage,
                recordCount: recordCount ?? records.count,
                institutionName: institutionName,
                approvedForProduct: true,
                notYetInProductApp: true,
                bridgedButNotLive: true,
                liveInProduction: liveInProduction
            ),
            institutionMetadata: BridgeInstitutionMetadata(
                institutionName: institutionName,
                institutionSlug: "test-university",
                unitId: "999999",
                catalogUrl: "https://catalog.example.edu",
                catalogYear: "2025-2026"
            ),
            records: records
        )
    }

    // MARK: - Happy path

    func testValidBridgeFilePassesAllGates() {
        let file = makeBridgeFile(records: [makeRecord(), makeRecord()])
        XCTAssertTrue(
            ProductBridgeActivationService.validate(bridgeFile: file).isEmpty,
            "A fully valid Stage-9 file must produce zero diagnostics"
        )
    }

    // MARK: - Gates fail closed

    func testWrongStageIsRejected() {
        let file = makeBridgeFile(stage: 8, records: [makeRecord()])
        XCTAssertFalse(ProductBridgeActivationService.validate(bridgeFile: file).isEmpty)
    }

    func testEmptyInstitutionNameIsRejected() {
        let file = makeBridgeFile(institutionName: "   ", records: [makeRecord()])
        XCTAssertFalse(ProductBridgeActivationService.validate(bridgeFile: file).isEmpty)
    }

    func testEmptyRecordsAreRejected() {
        let file = makeBridgeFile(records: [])
        let diagnostics = ProductBridgeActivationService.validate(bridgeFile: file)
        XCTAssertFalse(diagnostics.isEmpty, "An empty records array must be flagged")
    }

    func testRecordCountMismatchIsRejected() {
        let file = makeBridgeFile(recordCount: 5, records: [makeRecord()])
        XCTAssertFalse(ProductBridgeActivationService.validate(bridgeFile: file).isEmpty)
    }

    func testLiveInProductionFlagIsRejected() {
        let file = makeBridgeFile(liveInProduction: true, records: [makeRecord()])
        XCTAssertFalse(
            ProductBridgeActivationService.validate(bridgeFile: file).isEmpty,
            "Staged data must never be treated as production-live"
        )
    }

    func testUnapprovedRecordIsRejected() {
        let file = makeBridgeFile(records: [makeRecord(), makeRecord(approved: false)])
        let diagnostics = ProductBridgeActivationService.validate(bridgeFile: file)
        XCTAssertTrue(
            diagnostics.contains { $0.contains("approved_for_product") },
            "An unapproved record must produce a specific diagnostic"
        )
    }

    func testMissingSourceUrlIsRejected() {
        let file = makeBridgeFile(records: [makeRecord(sourceUrl: "  ")])
        let diagnostics = ProductBridgeActivationService.validate(bridgeFile: file)
        XCTAssertTrue(
            diagnostics.contains { $0.contains("source_url") },
            "A record without a source URL must produce a specific diagnostic — no uncited fact enters the product"
        )
    }

    // MARK: - Load failure behavior

    func testLoadBridgeForMissingSlugReturnsEmptyWithDiagnostics() {
        let result = ProductBridgeActivationService.loadBridge(slug: "definitely-not-a-real-institution")
        XCTAssertTrue(result.records.isEmpty)
        XCTAssertEqual(result.recordCount, 0)
        XCTAssertFalse(result.isLiveProduction)
        XCTAssertTrue(result.isStagedLocal)
        XCTAssertFalse(result.diagnostics.isEmpty, "Failure must be explained, never silent")
    }
}
