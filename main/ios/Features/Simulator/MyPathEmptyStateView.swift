import SwiftUI

/// Simulator remodel (S2) — the honest empty-state placeholder for the Simulator
/// tab while My Path is in its `empty` lifecycle state (plan §3, `MyPathModels`).
/// The run-based simulator surfaces (overview, compare, plan) were archived in
/// S2; the guided interview (S3) and living dashboard (S4) replace them. No CTA,
/// no teaser, no fake lock — a calm, truthful statement of what this space will
/// become. PDS-styled throughout.
struct MyPathEmptyStateView: View {
    var topContentInset: CGFloat = 56

    var body: some View {
        VStack {
            Spacer(minLength: 0)

            VStack(spacing: PDS.Space.lg) {
                Image(systemName: "point.bottomleft.forward.to.point.topright.scurvepath")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(AppPalette.navy)
                    .accessibilityHidden(true)

                VStack(spacing: PDS.Space.sm) {
                    Text("My Path")
                        .font(PDS.TypeScale.screenTitle)
                        .foregroundStyle(AppPalette.ink)

                    Text("Your personalized path context will be built here.")
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, PDS.Space.screenH)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, topContentInset)
        .screenBackground()
        .accessibilityElement(children: .combine)
    }
}
