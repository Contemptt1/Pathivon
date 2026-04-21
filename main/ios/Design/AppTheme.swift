import SwiftUI

enum AppPalette {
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
    static let line = Color(
        light: UIColor.black.withAlphaComponent(0.08),
        dark: UIColor.white.withAlphaComponent(0.1)
    )
    static let shadow = Color(
        light: UIColor.black.withAlphaComponent(0.06),
        dark: UIColor.black.withAlphaComponent(0.24)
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

struct AppSurface<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(18)
            .background(AppPalette.surface)
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(AppPalette.line, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: AppPalette.shadow, radius: colorScheme == .dark ? 14 : 22, x: 0, y: 12)
    }
}

struct AppBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color(red: 9.0 / 255.0, green: 13.0 / 255.0, blue: 22.0 / 255.0), Color(red: 18.0 / 255.0, green: 25.0 / 255.0, blue: 38.0 / 255.0)]
                    : [AppPalette.paper, .white],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Circle()
                .fill(AppPalette.navy.opacity(colorScheme == .dark ? 0.18 : 0.12))
                .frame(width: 320, height: 320)
                .blur(radius: 20)
                .offset(x: 150, y: -220)

            Circle()
                .fill(AppPalette.mist.opacity(colorScheme == .dark ? 0.42 : 0.8))
                .frame(width: 280, height: 280)
                .blur(radius: 18)
                .offset(x: -160, y: -80)
        }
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
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(AppPalette.surfaceRaised)
        .clipShape(Capsule())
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

struct AppLogoMark: View {
    var body: some View {
        Image("BrandLogo")
            .resizable()
            .interpolation(.high)
            .antialiased(true)
            .aspectRatio(contentMode: .fit)
        .accessibilityLabel("App logo")
    }
}
