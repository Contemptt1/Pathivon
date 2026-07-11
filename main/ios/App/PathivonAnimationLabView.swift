import SwiftUI

#if DEBUG
/// Isolated demo screen for the triangle mark + intro/spinner animations
/// (animation plan §8). `#if DEBUG` only, never shipped. Reachable via
/// `-PathivonDebugAnimationLab` (see `RootView`) or Xcode `#Preview`s.
struct PathivonAnimationLabView: View {
    @State private var forceReducedMotion = false
    @State private var isPresentingIntro = false

    /// Forwarded to `PathivonSpinner`/`PathivonIntroTransitionView` — the
    /// system `accessibilityReduceMotion` environment key isn't overridable,
    /// so forcing the toggle needs an explicit override param instead.
    private var reduceMotionOverride: Bool? {
        forceReducedMotion ? true : nil
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                PDSSectionHeader(title: "Animation lab", eyebrow: "Debug")

                Toggle("Reduce Motion preview", isOn: $forceReducedMotion)
                    .font(PDS.TypeScale.bodyStrong)
                    .tint(AppPalette.navy)

                markSection
                spinnerSection
                introSection
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, PDS.Space.lg)
            .padding(.bottom, PDS.Space.bottomChrome)
        }
        .screenBackground()
        .fullScreenCover(isPresented: $isPresentingIntro) {
            PathivonIntroTransitionView(
                canStartAnimation: true,
                destination: { introDestination },
                onFinished: { isPresentingIntro = false },
                reduceMotionOverride: reduceMotionOverride
            )
        }
    }

    private var introDestination: some View {
        ZStack {
            AppBackdrop()
            Text("Destination")
                .font(PDS.TypeScale.sectionTitle)
                .foregroundStyle(AppPalette.ink)
        }
    }

    private var markSection: some View {
        VStack(alignment: .leading, spacing: PDS.Space.lg) {
            PDSSectionHeader(title: "Static mark — light / dark")
            HStack(spacing: PDS.Space.xl) {
                PathivonLogoMark(size: 96, colorOverride: AppPalette.navy)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, PDS.Space.xl)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: PDS.Radius.md))

                PathivonLogoMark(size: 96, colorOverride: .white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, PDS.Space.xl)
                    .background(AppPalette.authHeroNavy)
                    .clipShape(RoundedRectangle(cornerRadius: PDS.Radius.md))
            }
        }
    }

    private var spinnerSection: some View {
        VStack(alignment: .leading, spacing: PDS.Space.lg) {
            PDSSectionHeader(title: "Spinner — sizes")
            HStack(alignment: .top, spacing: PDS.Space.xxl) {
                spinnerSwatch(label: "Small · 16pt") {
                    PathivonSpinner(size: .small, reduceMotionOverride: reduceMotionOverride)
                }
                spinnerSwatch(label: "Regular · 28pt") {
                    PathivonSpinner(size: .regular, reduceMotionOverride: reduceMotionOverride)
                }
                spinnerSwatch(label: "Large · 44pt") {
                    PathivonSpinner(size: .large, reduceMotionOverride: reduceMotionOverride)
                }
                spinnerSwatch(label: "Loading · 96pt") {
                    PathivonSpinner(diameter: 96, reduceMotionOverride: reduceMotionOverride)
                }
            }
        }
    }

    private func spinnerSwatch<Content: View>(label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: PDS.Space.sm) {
            content()
            Text(label)
                .font(PDS.TypeScale.label)
                .foregroundStyle(.secondary)
        }
    }

    private var introSection: some View {
        VStack(alignment: .leading, spacing: PDS.Space.lg) {
            PDSSectionHeader(title: "Intro")
            Button("Replay intro") {
                isPresentingIntro = true
            }
            .pdsButton(.primary, fullWidth: false)
        }
    }
}

#Preview("Animation Lab") {
    PathivonAnimationLabView()
}

#Preview("Animation Lab — Dark") {
    PathivonAnimationLabView()
        .preferredColorScheme(.dark)
}
#endif
