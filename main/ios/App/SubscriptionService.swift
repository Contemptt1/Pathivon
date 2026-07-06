import Foundation
import StoreKit

// MARK: — Paywall configuration
//
// Monetization is founder-gated: pricing and the free/paid split are open
// decisions (see the pricing decision memo in the vault). This scaffold makes
// flipping the switch trivial WITHOUT shipping anything purchasable now:
//   1. Luke approves pricing (vault approval record).
//   2. Products are created in App Store Connect (external action, approval-gated).
//   3. `purchasesEnabled` flips to true and the placeholder IDs are replaced.
// Until then the service is inert and the paywall renders in preview mode.

enum PaywallConfig {
    /// HARD GATE. False until pricing is approved and products exist in
    /// App Store Connect. Nothing can be purchased while false.
    static let purchasesEnabled = false

    /// Placeholder identifiers — final IDs are set with the pricing decision.
    static let monthlyProductID = "com.projectgrad.main.plus.monthly.placeholder"
    static let annualProductID = "com.projectgrad.main.plus.annual.placeholder"

    static var allProductIDs: [String] { [monthlyProductID, annualProductID] }
}

// MARK: — Free / paid seam (approved 2026-07-02 pricing memo)
//
// Free = engine + recommendation + 3 saved scenarios + basic compare.
// Plus = full compare depth, unlimited saves/history, full evidence trail.
// These constants ARE the seam: call sites gate through `PlusGate`, so the
// eventual flag flip changes behavior without touching any surface.

enum PlusEntitlements {
    /// Saved scenarios a free account can keep.
    static let freeSavedScenarioLimit = 3
    /// The full dimension-by-dimension compare breakdown is Plus depth;
    /// free keeps the summary, decision gap, and gain/give-up readouts.
    static let compareDepthRequiresPlus = true
    /// The deep per-figure evidence trail is Plus. Base citations on every
    /// sourced figure stay free on every tier — provenance is positioning,
    /// never a lock. (No deep-trail surface exists yet; nothing to gate.)
    static let deepEvidenceTrailRequiresPlus = true
}

/// Pure gating decisions for the free/paid seam. Honest by construction:
/// limits never enforce while purchases are disabled — the app must not lock
/// anything the user has no way to unlock.
enum PlusGate {
    /// True when free-tier limits actually apply.
    static var limitsActive: Bool {
        #if DEBUG
        // Screenshot/verification hook (same convention as the other
        // -PathivonDebug* args). Never ships: DEBUG-only.
        if ProcessInfo.processInfo.arguments.contains("-PathivonDebugSimulatePlusLimits") {
            return true
        }
        #endif
        return PaywallConfig.purchasesEnabled
    }

    static func canSaveNewScenario(currentCount: Int, hasPlus: Bool) -> Bool {
        guard limitsActive, !hasPlus else { return true }
        return currentCount < PlusEntitlements.freeSavedScenarioLimit
    }

    static func compareDepthUnlocked(hasPlus: Bool) -> Bool {
        guard limitsActive, PlusEntitlements.compareDepthRequiresPlus else { return true }
        return hasPlus
    }
}

// MARK: — Subscription state

enum SubscriptionState: Equatable {
    /// Purchases are disabled by configuration (pre-pricing-decision).
    case disabled
    /// Products are loading from the App Store.
    case loading
    /// Products loaded; user has no active entitlement.
    case notSubscribed
    /// Active Plus entitlement.
    case subscribed
    /// Product load or purchase failed (message is user-safe).
    case failed(String)
}

// MARK: — Service

/// StoreKit 2 wrapper for the Pathivon Plus subscription.
/// Honest by construction: when `PaywallConfig.purchasesEnabled` is false the
/// service reports `.disabled`, never fakes products, and refuses purchases.
@MainActor
final class SubscriptionService: ObservableObject {
    /// One app-wide instance so limit-prompt call sites and the paywall see
    /// the same entitlement state (and only one transaction listener runs).
    static let shared = SubscriptionService()

    @Published private(set) var state: SubscriptionState = PaywallConfig.purchasesEnabled ? .loading : .disabled
    @Published private(set) var products: [Product] = []

    private var transactionListener: Task<Void, Never>?

    var hasPlus: Bool { state == .subscribed }

    init() {
        guard PaywallConfig.purchasesEnabled else { return }
        transactionListener = listenForTransactions()
        Task { await refresh() }
    }

    deinit {
        transactionListener?.cancel()
    }

    // MARK: Loading

    func refresh() async {
        guard PaywallConfig.purchasesEnabled else {
            state = .disabled
            return
        }
        state = .loading
        do {
            let loaded = try await Product.products(for: PaywallConfig.allProductIDs)
            products = loaded.sorted { $0.price < $1.price }
            state = await currentEntitlementExists() ? .subscribed : .notSubscribed
        } catch {
            state = .failed("The App Store is unavailable right now. Plans will appear when it reconnects.")
        }
    }

    // MARK: Purchase

    enum PurchaseOutcome {
        case success
        case pending
        case cancelled
        case refusedDisabled
        case failed(String)
    }

    func purchase(_ product: Product) async -> PurchaseOutcome {
        guard PaywallConfig.purchasesEnabled else { return .refusedDisabled }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    return .failed("The purchase could not be verified.")
                }
                await transaction.finish()
                state = .subscribed
                return .success
            case .pending:
                return .pending
            case .userCancelled:
                return .cancelled
            @unknown default:
                return .failed("Unknown purchase result.")
            }
        } catch {
            return .failed("The purchase could not be completed.")
        }
    }

    func restorePurchases() async {
        guard PaywallConfig.purchasesEnabled else { return }
        try? await AppStore.sync()
        state = await currentEntitlementExists() ? .subscribed : .notSubscribed
    }

    // MARK: Entitlements

    private func currentEntitlementExists() async -> Bool {
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement,
               PaywallConfig.allProductIDs.contains(transaction.productID) {
                return true
            }
        }
        return false
    }

    private func listenForTransactions() -> Task<Void, Never> {
        Task { [weak self] in
            for await update in Transaction.updates {
                guard case .verified(let transaction) = update else { continue }
                await transaction.finish()
                await self?.refresh()
            }
        }
    }
}
