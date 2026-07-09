import SwiftUI
import StoreKit

/// Plain display model for a plan choice — `StoreKit.Product` has no public
/// initializer, so this is what both the real path (from `subscriptions.products`)
/// and the DEBUG preview path (sample data) populate, letting the plan-card
/// layout be verified via screenshot without any real product existing yet.
private struct PaywallPlanOption: Identifiable {
    let id: String
    let title: String
    let priceText: String
    let periodLabel: String
    var isBestValue: Bool = false
    var savingsLine: String? = nil
}

/// Pathivon Plus paywall — the first surface composed end-to-end from the PDS
/// component library. While `PaywallConfig.purchasesEnabled` is false it
/// renders honestly in preview mode: features and layout are real, plans show
/// a "pricing not final" state, and nothing is purchasable.
struct PaywallView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var subscriptions = SubscriptionService.shared
    @State private var purchaseMessage: String?

    /// Screenshot-only hook so the plan-card redesign (below) can be verified
    /// before real pricing exists. Same convention as
    /// `-PathivonDebugSimulatePlusLimits` in SubscriptionService — never
    /// touches `PaywallConfig` or the real state machine, and never ships
    /// (DEBUG-gated).
    private var isDebugPlanPreview: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-PathivonDebugPaywallPlanPreview")
        #else
        return false
        #endif
    }

    #if DEBUG
    private static let samplePlanOptions: [PaywallPlanOption] = [
        PaywallPlanOption(id: "debug.monthly", title: "Monthly", priceText: "$4.99", periodLabel: "per month"),
        PaywallPlanOption(
            id: "debug.annual", title: "Annual", priceText: "$29.99", periodLabel: "per year",
            isBestValue: true, savingsLine: "Save 50% vs. monthly"
        )
    ]
    #endif

    /// Honest math only: the savings line is computed directly from the real
    /// `Product.price` decimals whenever both products have loaded — never a
    /// fake or rounded-up anchor.
    private var realPlanOptions: [PaywallPlanOption] {
        guard
            let monthly = subscriptions.products.first(where: { $0.id == PaywallConfig.monthlyProductID }),
            let annual = subscriptions.products.first(where: { $0.id == PaywallConfig.annualProductID })
        else {
            return subscriptions.products.map {
                PaywallPlanOption(id: $0.id, title: $0.displayName, priceText: $0.displayPrice, periodLabel: "")
            }
        }

        let monthlyAnnualCost = monthly.price * 12
        let savingsFraction = monthlyAnnualCost > 0 ? (monthlyAnnualCost - annual.price) / monthlyAnnualCost : 0
        let savingsPercent = Int(NSDecimalNumber(decimal: savingsFraction * 100).doubleValue.rounded())

        return [
            PaywallPlanOption(id: monthly.id, title: "Monthly", priceText: monthly.displayPrice, periodLabel: "per month"),
            PaywallPlanOption(
                id: annual.id, title: "Annual", priceText: annual.displayPrice, periodLabel: "per year",
                isBestValue: true,
                savingsLine: savingsPercent > 0 ? "Save \(savingsPercent)% vs. monthly" : nil
            )
        ]
    }

    private var paywallPlanOptions: [PaywallPlanOption] {
        #if DEBUG
        if isDebugPlanPreview { return Self.samplePlanOptions }
        #endif
        return realPlanOptions
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                header
                featureList
                planSection
                footnotes
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, PDS.Space.lg)
            .padding(.bottom, PDS.Space.huge)
        }
        .navigationBarBackButtonHidden()
        .enablesInteractivePopGesture()
        .directoryBackButton(color: AppPalette.ink) { dismiss() }
        .screenBackground()
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: PDS.Space.sm) {
            Text("PATHIVON PLUS")
                .font(PDS.TypeScale.label)
                .tracking(PDS.TypeScale.eyebrowTracking)
                .foregroundStyle(.secondary)
            Text("Go deeper on every decision")
                .font(PDS.TypeScale.display)
                .foregroundStyle(AppPalette.ink)
            Text("The recommendation engine stays free. Plus unlocks the layers around it — deeper comparisons, more saved scenarios, and the full evidence trail.")
                .font(PDS.TypeScale.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var featureList: some View {
        VStack(spacing: 0) {
            PDSDataRow(
                title: "Richer compare mode",
                subtitle: "Full tradeoff breakdowns between your primary and alternate paths.",
                systemImage: "arrow.left.arrow.right"
            )
            PDSDivider(inset: 40)
            PDSDataRow(
                title: "Expanded saved history",
                subtitle: "Keep every scenario, save, and snapshot — not just the latest.",
                systemImage: "clock.arrow.circlepath"
            )
            PDSDivider(inset: 40)
            PDSDataRow(
                title: "Full evidence trail",
                subtitle: "Every sourced figure with its citation, vintage, and caveats.",
                systemImage: "checkmark.seal"
            )
            PDSDivider(inset: 40)
            PDSDataRow(
                title: "Unlimited simulator runs",
                subtitle: "Test as many path scenarios as you want, whenever plans shift.",
                systemImage: "slider.horizontal.3"
            )
        }
    }

    @ViewBuilder
    private var planSection: some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            PDSSectionHeader(title: "Plans", eyebrow: "Membership")

            switch isDebugPlanPreview ? .notSubscribed : subscriptions.state {
            case .disabled:
                PDSCard {
                    VStack(alignment: .leading, spacing: PDS.Space.sm) {
                        PDSStatusBadge(label: "Pricing not final", tone: .warning)
                        Text("Plus pricing hasn't been announced yet. Everything in Pathivon is free while we get it right — you'll see plans here first.")
                            .font(PDS.TypeScale.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            case .loading:
                PDSSkeletonRows(count: 2)
            case .failed(let message):
                PDSErrorState(message: message) {
                    Task { await subscriptions.refresh() }
                }
            case .subscribed:
                PDSCard {
                    HStack {
                        PDSStatusBadge(label: "Plus active", tone: .positive)
                        Spacer()
                    }
                }
            case .notSubscribed:
                VStack(spacing: PDS.Space.md) {
                    ForEach(paywallPlanOptions) { option in
                        planCard(option)
                    }
                }
                Text("Priced against the compare depth and evidence trail you've already seen in Explore Paths and Compare.")
                    .font(PDS.TypeScale.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Restore purchases") {
                    Task { await subscriptions.restorePurchases() }
                }
                .pdsButton(.ghost)
            }

            if let purchaseMessage {
                Text(purchaseMessage)
                    .font(PDS.TypeScale.callout)
                    .foregroundStyle(PDS.Semantic.negative)
            }
        }
    }

    @ViewBuilder
    private func planCard(_ option: PaywallPlanOption) -> some View {
        PDSCard {
            VStack(alignment: .leading, spacing: PDS.Space.sm) {
                HStack(alignment: .firstTextBaseline) {
                    Text(option.title)
                        .font(PDS.TypeScale.bodyStrong)
                        .foregroundStyle(AppPalette.ink)
                    Spacer()
                    if option.isBestValue {
                        PDSStatusBadge(label: "Best value", tone: .positive)
                    }
                }
                PDSDataRow(title: option.priceText, subtitle: option.periodLabel.isEmpty ? nil : option.periodLabel)
                if let savingsLine = option.savingsLine {
                    Text(savingsLine)
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                }
                Button("Choose \(option.title)") {
                    guard let product = subscriptions.products.first(where: { $0.id == option.id }) else { return }
                    Task {
                        let outcome = await subscriptions.purchase(product)
                        if case .failed(let message) = outcome { purchaseMessage = message }
                    }
                }
                .pdsButton(option.isBestValue ? .primary : .secondary)
                .disabled(isDebugPlanPreview)
            }
        }
    }

    private var footnotes: some View {
        Text("Subscriptions renew automatically until cancelled in your App Store settings. Pathivon's recommendations stay data-grounded on every tier — paying never changes what the engine tells you.")
            .font(.footnote)
            .foregroundStyle(.tertiary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
