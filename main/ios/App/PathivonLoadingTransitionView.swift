import SwiftUI
import UIKit

private enum PathivonLoadingLayout {
    static let logoWidth: CGFloat = 188
    static let logoHeight: CGFloat = 36
    static let verticalSpacing: CGFloat = 18
}

// Score-ring reveal (2026-07-06): the intro draws the same circular ring the
// Home hero animates moments later, then the ring's interior becomes the
// window the app opens through. Sequence — hold → ring draws closed around
// the wordmark → wordmark fades while the interior iris-opens → ring and
// hole expand past the corners, revealing the destination.
private enum PathivonIntroTiming {
    static let initialPause = 0.5
    static let ringDrawDuration = 0.45
    static let wordmarkFadeDuration = 0.15
    static let irisOpenDuration = 0.15
    static let revealDuration = 0.5
    static let ringFadeDelay = 0.22
    static let ringFadeDuration = 0.26
    static let hideDuration = 0.15
}

struct PathivonLoadingView: View {
    var message: String?
    var showsProgress: Bool = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Founder decision 2026-07-06: light mode inverts — white
                // canvas, navy wordmark. Dark mode keeps the navy splash.
                (colorScheme == .dark ? AppPalette.authHeroNavy : AppPalette.pageBackground)

                VStack(spacing: PathivonLoadingLayout.verticalSpacing) {
                    introWordmark(in: geometry.size)

                    if showsProgress {
                        ProgressView()
                            .tint(colorScheme == .dark ? .white.opacity(0.9) : AppPalette.navy)
                            .controlSize(.regular)
                    }

                    if let message, !message.isEmpty, showsProgress {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(colorScheme == .dark ? .white.opacity(0.72) : .secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .ignoresSafeArea()
    }

    private var usesBrandLogoAsset: Bool {
        UIImage(named: "BrandLogo") != nil
    }

    private var fallbackWordmark: some View {
        Text("Pathivon")
            .font(.system(size: 30, weight: .semibold))
            .foregroundStyle(colorScheme == .dark ? .white : AppPalette.ink)
            .tracking(0.2)
            .minimumScaleFactor(0.85)
            .lineLimit(1)
    }

    private func introWordmark(in size: CGSize) -> some View {
        Group {
            if usesBrandLogoAsset {
                // The asset carries light (navy) and dark (white) variants —
                // let it follow the scheme now that the canvas inverts.
                Image("BrandLogo")
                    .resizable()
                    .renderingMode(.original)
                    .scaledToFit()
            } else {
                fallbackWordmark
            }
        }
        .frame(
            width: min(size.width * 0.5, size.width - 48),
            height: PathivonLoadingLayout.logoHeight * 3
        )
        .accessibilityHidden(true)
    }
}

struct PathivonIntroTransitionView<Destination: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    let canStartAnimation: Bool
    let onFinished: (() -> Void)?
    private let destination: Destination

    // Ring and hole are FIXED-SIZE circles animated purely via scaleEffect —
    // scale transforms composite on the GPU without per-frame layout/mask
    // re-evaluation, which is what made the first cut hitch on device.
    @State private var showSplash = true
    @State private var hasStartedAnimation = false
    @State private var ringProgress: CGFloat = 0
    @State private var ringScale: CGFloat = 1
    @State private var ringOpacity: CGFloat = 1
    @State private var holeScale: CGFloat = 0.001
    @State private var wordmarkOpacity: CGFloat = 1
    @State private var animationTask: Task<Void, Never>?

    init(
        canStartAnimation: Bool,
        @ViewBuilder destination: () -> Destination,
        onFinished: (() -> Void)? = nil
    ) {
        self.canStartAnimation = canStartAnimation
        self.destination = destination()
        self.onFinished = onFinished
    }

    var body: some View {
        ZStack {
            destination

            if showSplash {
                GeometryReader { geometry in
                    introOverlay(in: geometry.size)
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        }
        .task {
            startAnimationIfNeeded()
        }
        .onChange(of: canStartAnimation) { _, _ in
            startAnimationIfNeeded()
        }
        .onDisappear {
            animationTask?.cancel()
            animationTask = nil
        }
    }

    /// Ring size that comfortably encloses the wordmark, echoing the Home
    /// hero's composite score ring.
    private func ringBaseDiameter(in size: CGSize) -> CGFloat {
        min(size.width * 0.66, size.width - 96)
    }

    /// Hole size that clears every corner of the screen from center.
    private func revealDiameter(in size: CGSize) -> CGFloat {
        hypot(size.width, size.height) * 1.15
    }

    private func introOverlay(in size: CGSize) -> some View {
        let base = ringBaseDiameter(in: size)

        return ZStack {
            // Splash sheet with a growing circular hole punched through it —
            // the destination renders through the hole. Light mode inverts:
            // white sheet, navy ring (founder decision 2026-07-06).
            (colorScheme == .dark ? AppPalette.authHeroNavy : AppPalette.pageBackground)
                .overlay {
                    introWordmark(in: size)
                        .opacity(wordmarkOpacity)
                }
                .mask {
                    ZStack {
                        Rectangle()
                            .fill(.white)
                        Circle()
                            .frame(width: base, height: base)
                            .scaleEffect(holeScale)
                            .blendMode(.destinationOut)
                    }
                    .compositingGroup()
                }

            // The score ring: draws itself closed, then rides the hole's
            // edge outward and fades as it sweeps past the corners.
            Circle()
                .trim(from: 0, to: ringProgress)
                .stroke(
                    colorScheme == .dark ? Color.white : AppPalette.navy,
                    style: StrokeStyle(lineWidth: 4, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .frame(width: base, height: base)
                .scaleEffect(ringScale)
                .opacity(ringOpacity)
        }
        .frame(width: size.width, height: size.height)
    }

    private func introWordmark(in size: CGSize) -> some View {
        return Group {
            if UIImage(named: "BrandLogo") != nil {
                Image("BrandLogo")
                    .resizable()
                    .renderingMode(.original)
                    .scaledToFit()
            } else {
                Text("Pathivon")
                    .font(.system(size: 48, weight: .regular))
                    .foregroundStyle(colorScheme == .dark ? .white : AppPalette.ink)
                    .minimumScaleFactor(0.85)
                    .lineLimit(1)
            }
        }
        .frame(
            width: min(size.width * 0.5, size.width - 48),
            height: PathivonLoadingLayout.logoHeight * 3
        )
        .accessibilityHidden(true)
    }

    private func startAnimationIfNeeded() {
        guard canStartAnimation, !hasStartedAnimation else { return }
        hasStartedAnimation = true
        animationTask?.cancel()
        animationTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(PathivonIntroTiming.initialPause))
            guard !Task.isCancelled, showSplash else { return }

            if reduceMotion {
                withAnimation(.easeOut(duration: PathivonIntroTiming.hideDuration)) {
                    showSplash = false
                }
                try? await Task.sleep(for: .seconds(PathivonIntroTiming.hideDuration))
                finishAnimation()
                return
            }

            // 1. The ring draws itself closed around the wordmark.
            withAnimation(.easeInOut(duration: PathivonIntroTiming.ringDrawDuration)) {
                ringProgress = 1
            }
            try? await Task.sleep(for: .seconds(PathivonIntroTiming.ringDrawDuration))
            guard !Task.isCancelled, showSplash else { return }

            // 2. Wordmark fades while the ring's interior iris-opens onto
            //    the destination.
            withAnimation(.easeOut(duration: PathivonIntroTiming.wordmarkFadeDuration)) {
                wordmarkOpacity = 0
            }
            withAnimation(.easeIn(duration: PathivonIntroTiming.irisOpenDuration)) {
                holeScale = 1
            }
            try? await Task.sleep(for: .seconds(PathivonIntroTiming.irisOpenDuration))
            guard !Task.isCancelled, showSplash else { return }

            // 3. Ring and hole expand together past the corners — a pure
            //    scale transform, so the sweep never touches layout.
            let bounds = UIScreen.main.bounds.size
            let targetScale = revealDiameter(in: bounds) / ringBaseDiameter(in: bounds)
            withAnimation(.timingCurve(0.32, 0.0, 0.12, 1.0, duration: PathivonIntroTiming.revealDuration)) {
                holeScale = targetScale
                ringScale = targetScale
            }
            withAnimation(
                .easeOut(duration: PathivonIntroTiming.ringFadeDuration)
                .delay(PathivonIntroTiming.ringFadeDelay)
            ) {
                ringOpacity = 0
            }

            try? await Task.sleep(for: .seconds(PathivonIntroTiming.revealDuration))
            guard !Task.isCancelled, showSplash else { return }

            showSplash = false
            finishAnimation()
        }
    }

    private func finishAnimation() {
        animationTask?.cancel()
        animationTask = nil
        onFinished?()
    }
}

#Preview("Loading") {
    PathivonLoadingView(message: "Preparing your dashboard")
}

#Preview("Loading Dark") {
    PathivonLoadingView(message: "Preparing your dashboard")
        .preferredColorScheme(.dark)
}

#Preview("Intro") {
    PathivonIntroTransitionView(canStartAnimation: true) {
        AppBackdrop()
    }
}
