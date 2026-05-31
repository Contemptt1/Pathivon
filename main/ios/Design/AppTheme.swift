import SwiftUI
import UIKit

enum AppPalette {
    static let homeHeroNavy = Color(
        red: 13.0 / 255.0,
        green: 31.0 / 255.0,
        blue: 61.0 / 255.0
    )
    static let pageBackground = Color(
        light: UIColor.white,
        dark: UIColor(red: 13.0 / 255.0, green: 31.0 / 255.0, blue: 61.0 / 255.0, alpha: 1)
    )
    static let authHeroNavy = Color(
        red: 13.0 / 255.0,
        green: 31.0 / 255.0,
        blue: 61.0 / 255.0
    )
    static let ink = Color(
        light: UIColor(red: 7.0 / 255.0, green: 17.0 / 255.0, blue: 31.0 / 255.0, alpha: 1),
        dark: UIColor(red: 240.0 / 255.0, green: 244.0 / 255.0, blue: 250.0 / 255.0, alpha: 1)
    )
    static let navy = Color(
        light: UIColor(red: 16.0 / 255.0, green: 40.0 / 255.0, blue: 79.0 / 255.0, alpha: 1),
        dark: UIColor(red: 140.0 / 255.0, green: 174.0 / 255.0, blue: 226.0 / 255.0, alpha: 1)
    )
    static let navySoft = Color(
        light: UIColor(red: 24.0 / 255.0, green: 63.0 / 255.0, blue: 117.0 / 255.0, alpha: 1),
        dark: UIColor(red: 78.0 / 255.0, green: 108.0 / 255.0, blue: 160.0 / 255.0, alpha: 1)
    )
    static let paper = Color(
        light: UIColor(red: 246.0 / 255.0, green: 247.0 / 255.0, blue: 251.0 / 255.0, alpha: 1),
        dark: UIColor(red: 12.0 / 255.0, green: 17.0 / 255.0, blue: 27.0 / 255.0, alpha: 1)
    )
    static let mist = Color(
        light: UIColor(red: 226.0 / 255.0, green: 233.0 / 255.0, blue: 246.0 / 255.0, alpha: 1),
        dark: UIColor(red: 27.0 / 255.0, green: 39.0 / 255.0, blue: 62.0 / 255.0, alpha: 1)
    )
    static let surface = Color(
        light: UIColor.white.withAlphaComponent(0.9),
        dark: UIColor(red: 20.0 / 255.0, green: 26.0 / 255.0, blue: 38.0 / 255.0, alpha: 0.96)
    )
    static let surfaceRaised = Color(
        light: UIColor.white.withAlphaComponent(0.96),
        dark: UIColor(red: 26.0 / 255.0, green: 33.0 / 255.0, blue: 48.0 / 255.0, alpha: 0.98)
    )
    static let surfaceSolid = Color(
        light: UIColor.white,
        dark: UIColor(red: 26.0 / 255.0, green: 33.0 / 255.0, blue: 48.0 / 255.0, alpha: 1)
    )
    static let line = Color(
        light: UIColor.black.withAlphaComponent(0.08),
        dark: UIColor.white.withAlphaComponent(0.1)
    )
    static let shadow = Color(
        light: UIColor.black.withAlphaComponent(0.06),
        dark: UIColor.black.withAlphaComponent(0.24)
    )
    static let success = Color(
        light: UIColor(red: 29.0 / 255.0, green: 122.0 / 255.0, blue: 87.0 / 255.0, alpha: 1),
        dark: UIColor(red: 112.0 / 255.0, green: 211.0 / 255.0, blue: 172.0 / 255.0, alpha: 1)
    )
}

enum AppTypography {
    static let heroTitle = Font.system(size: 34, weight: .bold)
    static let screenTitle = Font.system(size: 30, weight: .semibold)
    static let sectionTitle = Font.title3.weight(.semibold)
    static let label = Font.caption.weight(.semibold)
    static let bodyStrong = Font.subheadline.weight(.semibold)

    static func onboardingTitle(compact: Bool, isEditing: Bool) -> Font {
        .system(
            size: isEditing ? 20 : (compact ? 24 : 28),
            weight: .semibold
        )
    }
}

enum AppChromeLayout {
    static let safetyTopBarHeight: CGFloat = 60
    static let topBarHeight: CGFloat = 52
    static let collapsedTopBarHeight: CGFloat = 10
}

enum RootChromeScrollDirection {
    case up
    case down
}

struct AppSurface<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            content
                .padding(.vertical, 14)

            Rectangle()
                .fill(AppPalette.line)
                .frame(height: 1)
        }
    }
}

struct AppBackdrop: View {
    var body: some View {
        AppPalette.pageBackground
            .ignoresSafeArea()
    }
}

struct ScreenBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(AppBackdrop())
    }
}

extension View {
    func screenBackground() -> some View {
        modifier(ScreenBackground())
    }

    func appFieldStyle() -> some View {
        modifier(AppFieldStyle())
    }

    func enablesInteractivePopGesture() -> some View {
        background(InteractivePopGestureEnabler())
    }

    func directoryBackButton(color: Color = AppPalette.ink, action: @escaping () -> Void) -> some View {
        safeAreaInset(edge: .top, spacing: 0) {
            HStack(spacing: 0) {
                AppBackButton(color: color, action: action)
                    .padding(.leading, 14)
                Spacer()
            }
            .frame(height: AppChromeLayout.topBarHeight)
            .background(AppPalette.pageBackground)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(AppPalette.line.opacity(0.5))
                    .frame(height: 1)
            }
        }
    }

    func rootChromeVisibilityDrag(
        lastDirection: Binding<RootChromeScrollDirection?>,
        onVisibilityChange: @escaping (Bool) -> Void
    ) -> some View {
        simultaneousGesture(
            DragGesture(minimumDistance: 6, coordinateSpace: .local)
                .onChanged { value in
                    guard abs(value.translation.height) > abs(value.translation.width) else { return }

                    if value.translation.height < -6 {
                        guard lastDirection.wrappedValue != .down else { return }
                        lastDirection.wrappedValue = .down
                        onVisibilityChange(false)
                    } else if value.translation.height > 6 {
                        guard lastDirection.wrappedValue != .up else { return }
                        lastDirection.wrappedValue = .up
                        onVisibilityChange(true)
                    }
                }
                .onEnded { _ in
                    lastDirection.wrappedValue = nil
                }
        )
    }
}

private struct AppFieldStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(AppPalette.surfaceRaised)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(AppPalette.line, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct SectionEyebrow: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(AppTypography.label)
            .tracking(1.5)
            .foregroundStyle(.secondary)
    }
}

struct MetricPill: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(AppTypography.label)
                .foregroundStyle(.secondary)
            Text(value)
                .font(AppTypography.bodyStrong)
                .foregroundStyle(AppPalette.ink)
        }
        .padding(.trailing, 16)
    }
}

struct ScoreBar: View {
    let value: Int
    let accent: Color

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(AppPalette.line)

                Rectangle()
                    .fill(accent)
                    .frame(width: max(10, geometry.size.width * CGFloat(min(max(value, 0), 100)) / 100.0))
            }
        }
        .frame(height: 6)
    }
}

struct ProgressDots: View {
    let total: Int
    let current: Int

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<total, id: \.self) { index in
                Capsule()
                    .fill(index == current ? AppPalette.navy : AppPalette.line)
                    .frame(width: index == current ? 26 : 10, height: 10)
            }
        }
    }
}

private extension Color {
    init(light: UIColor, dark: UIColor) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : light
        })
    }
}

enum AppLogoStyle {
    case adaptive
    case authHero
}

struct AppLogoMark: View {
    var style: AppLogoStyle = .adaptive

    var body: some View {
        Image(style == .authHero ? "AuthHeroLogo" : "BrandLogo")
            .resizable()
            .interpolation(.high)
            .antialiased(true)
            .aspectRatio(contentMode: .fit)
        .accessibilityLabel("App logo")
    }
}

struct AppBackButton: View {
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct InteractivePopGestureEnabler: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> InteractivePopGestureController {
        InteractivePopGestureController()
    }

    func updateUIViewController(_ uiViewController: InteractivePopGestureController, context: Context) {
        uiViewController.enableInteractivePopIfNeeded()
    }
}

private final class InteractivePopGestureController: UIViewController {
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        enableInteractivePopIfNeeded()
    }

    func enableInteractivePopIfNeeded() {
        guard let navigationController else { return }
        navigationController.interactivePopGestureRecognizer?.isEnabled = true
        navigationController.interactivePopGestureRecognizer?.delegate = nil
    }
}
