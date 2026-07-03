import SwiftUI
import UIKit

private enum PathivonLoadingLayout {
    static let logoWidth: CGFloat = 188
    static let logoHeight: CGFloat = 36
    static let verticalSpacing: CGFloat = 18
}

private enum PathivonIntroTiming {
    static let initialPause = 1.5
    static let panelSplitDuration = 0.62
    static let backingLayerHoldDuration = 0.08
    static let backingLayerFadeDuration = 0.12
    static let hideDuration = 0.3
}

private struct SplashDiagonalPanelShape: Shape {
    enum Half {
        case topRight
        case bottomLeft
    }

    let half: Half

    func path(in rect: CGRect) -> Path {
        var path = Path()

        switch half {
        case .topRight:
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        case .bottomLeft:
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        }

        path.closeSubpath()
        return path
    }
}

struct PathivonLoadingView: View {
    var message: String?
    var showsProgress: Bool = false

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                AppPalette.authHeroNavy

                VStack(spacing: PathivonLoadingLayout.verticalSpacing) {
                    introWordmark(in: geometry.size)

                    if showsProgress {
                        ProgressView()
                            .tint(.white.opacity(0.9))
                            .controlSize(.regular)
                    }

                    if let message, !message.isEmpty, showsProgress {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.72))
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
            .foregroundStyle(.white)
            .tracking(0.2)
            .minimumScaleFactor(0.85)
            .lineLimit(1)
    }

    private func introWordmark(in size: CGSize) -> some View {
        Group {
            if usesBrandLogoAsset {
                Image("BrandLogo")
                    .resizable()
                    .renderingMode(.original)
                    .scaledToFit()
                    // The splash canvas is fixed navy in both system schemes —
                    // always use the white (dark-appearance) wordmark variant.
                    .environment(\.colorScheme, .dark)
            } else {
                fallbackWordmark
                    .foregroundStyle(.white)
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

    let canStartAnimation: Bool
    let onFinished: (() -> Void)?
    private let destination: Destination

    @State private var showSplash = true
    @State private var hasStartedAnimation = false
    @State private var startSplit = false
    @State private var showBackingLayer = true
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

    private func introOverlay(in size: CGSize) -> some View {
        ZStack {
            if showBackingLayer {
                AppPalette.authHeroNavy
                    .ignoresSafeArea()
            }

            splitPanel(for: .topRight, size: size)
                .offset(
                    x: startSplit ? size.width * 0.5 : 0,
                    y: startSplit ? -size.height * 0.5 : 0
                )

            splitPanel(for: .bottomLeft, size: size)
                .offset(
                    x: startSplit ? -size.width * 0.5 : 0,
                    y: startSplit ? size.height * 0.5 : 0
                )
        }
    }

    private func splitPanel(
        for half: SplashDiagonalPanelShape.Half,
        size: CGSize
    ) -> some View {
        AppPalette.authHeroNavy
            .overlay {
                introWordmark(in: size)
            }
            .frame(width: size.width, height: size.height)
            .clipShape(SplashDiagonalPanelShape(half: half))
    }

    private func introWordmark(in size: CGSize) -> some View {
        return Group {
            if UIImage(named: "BrandLogo") != nil {
                Image("BrandLogo")
                    .resizable()
                    .renderingMode(.original)
                    .scaledToFit()
                    // Same fixed-navy canvas as the loading view above.
                    .environment(\.colorScheme, .dark)
            } else {
                Text("Pathivon")
                    .font(.system(size: 48, weight: .regular))
                    .foregroundStyle(.white)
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
        showBackingLayer = true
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

            withAnimation(.timingCurve(0.32, 0.0, 0.12, 1.0, duration: PathivonIntroTiming.panelSplitDuration)) {
                startSplit = true
            }

            try? await Task.sleep(for: .seconds(PathivonIntroTiming.backingLayerHoldDuration))
            guard !Task.isCancelled, showSplash else { return }

            withAnimation(.easeOut(duration: PathivonIntroTiming.backingLayerFadeDuration)) {
                showBackingLayer = false
            }

            try? await Task.sleep(
                for: .seconds(
                    PathivonIntroTiming.panelSplitDuration
                    - PathivonIntroTiming.backingLayerHoldDuration
                )
            )
            guard !Task.isCancelled, showSplash else { return }

            withAnimation(.easeOut(duration: PathivonIntroTiming.hideDuration)) {
                showSplash = false
            }

            try? await Task.sleep(for: .seconds(PathivonIntroTiming.hideDuration))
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
