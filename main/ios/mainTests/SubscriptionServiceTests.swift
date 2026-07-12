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

/// The free/paid seam (blueprint §3.16, approved 2026-07-02 pricing memo).
/// Limits must be inert while purchases are disabled — the app never locks
/// anything the user has no way to unlock. The scenario-save cap and
/// Compare-depth gate retired with the archived run-based surfaces (S2 §10);
/// what remains is the general limits gate.
final class PlusGateTests: XCTestCase {

    func testLimitsAreInertWhilePurchasesAreDisabled() {
        // Test process runs without the -PathivonDebugSimulatePlusLimits arg,
        // so this asserts the real shipping condition.
        XCTAssertFalse(
            PlusGate.limitsActive,
            "Limits must not enforce while PaywallConfig.purchasesEnabled is false"
        )
    }
}
