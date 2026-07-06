import SwiftUI
import StoreKit

/// Pathivon Plus paywall — the first surface composed end-to-end from the PDS
/// component library. While `PaywallConfig.purchasesEnabled` is false it
/// renders honestly in preview mode: features and layout are real, plans show
/// a "pricing not final" state, and nothing is purchasable.
struct PaywallView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var subscriptions = SubscriptionService.shared
    @State private var purchaseMessage: String?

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

            switch subscriptions.state {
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
                ForEach(subscriptions.products, id: \.id) { product in
                    Button {
                        Task {
                            let outcome = await subscriptions.purchase(product)
                            if case .failed(let message) = outcome { purchaseMessage = message }
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(product.displayName)
                                Text(product.displayPrice)
                                    .font(PDS.TypeScale.callout)
                                    .opacity(0.85)
                            }
                            Spacer()
                        }
                    }
                    .pdsButton(.primary)
                }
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

    private var footnotes: some View {
        Text("Subscriptions renew automatically until cancelled in your App Store settings. Pathivon's recommendations stay data-grounded on every tier — paying never changes what the engine tells you.")
            .font(.footnote)
            .foregroundStyle(.tertiary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
