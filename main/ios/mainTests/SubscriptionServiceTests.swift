import XCTest
@testable import main

/// The paywall scaffold's hard gate: while pricing is undecided, nothing can
/// be purchasable and the service must report itself disabled — honestly.
final class SubscriptionServiceTests: XCTestCase {

    func testPurchasesAreDisabledUntilPricingIsApproved() {
        XCTAssertFalse(
            PaywallConfig.purchasesEnabled,
            "purchasesEnabled must stay false until the pricing decision memo is approved and real App Store Connect products exist"
        )
    }

    func testProductIDsAreStillPlaceholders() {
        for id in PaywallConfig.allProductIDs {
            XCTAssertTrue(
                id.hasSuffix(".placeholder"),
                "Product ID \(id) lost its placeholder suffix — that change belongs with the approved pricing decision, not before it"
            )
        }
        XCTAssertTrue(PaywallConfig.allProductIDs.allSatisfy { $0.hasPrefix("com.projectgrad.main.") },
                      "Product IDs stay under the internal `main` bundle namespace")
    }

    @MainActor
    func testServiceReportsDisabledAndRefusesWork() async {
        let service = SubscriptionService()
        XCTAssertEqual(service.state, .disabled)
        XCTAssertTrue(service.products.isEmpty)
        XCTAssertFalse(service.hasPlus)

        await service.refresh()
        XCTAssertEqual(service.state, .disabled, "refresh() must not fake a storefront while disabled")
        XCTAssertTrue(service.products.isEmpty)
    }
}
