import SwiftUI

/// Simulator remodel (S2) — the honest empty-state placeholder for the Simulator
/// tab while My Path is in its `empty` lifecycle state (plan §3, `MyPathModels`).
/// The run-based simulator surfaces (overview, compare, plan) were archived in
/// S2; the guided interview (S3) and living dashboard (S4) replace them. No CTA,
/// no teaser, no fake lock — a calm, truthful statement of what this space will
/// become. PDS-styled throughout.
struct MyPathEmptyStateView: View {
    var topContentInset: CGFloat = 56
    /// S3: the interview entry point. When set, an honest "Get started" CTA
    /// appears. `isResuming` swaps the copy for a resumable in-progress session.
    var onStart: (() -> Void)? = nil
    var isResuming: Bool = false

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

                    Text(isResuming
                         ? "You have an interview in progress. Pick up right where you left off."
                         : "A short, guided read that builds a living companion for your path — personalized, cited, and honest.")
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let onStart {
                    Button(action: onStart) {
                        Text(isResuming ? "Continue" : "Get started")
                    }
                    .pdsButton(.primary, fullWidth: false)
                    .padding(.top, PDS.Space.sm)
                }
            }
            .padding(.horizontal, PDS.Space.screenH)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, topContentInset)
        .screenBackground()
    }
}
