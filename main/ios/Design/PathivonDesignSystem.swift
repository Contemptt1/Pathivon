import SwiftUI
import UIKit

// MARK: - Pathivon Design System (PDS)
//
// Structural design tokens + reusable components for the Pathivon revamp.
// Color is sourced from `AppPalette` (the established brand truth) so there is
// one palette, not two. This file adds the spacing / radius / border / motion /
// type scales and the component library the screens compose from.
//
// Design direction: dark, near-black or deep-navy canvases, white primary text,
// muted cool-gray secondary, thin separators instead of heavy containers,
// rounded pill controls, big-number hierarchy, restrained accent (navy).
// Cards only where grouping/interaction warrants it.

// MARK: - Dynamic Type font token

/// A type token: an exact design size paired with the Dynamic Type text style
/// it scales along.
///
/// **Why this isn't just a `Font`.** SwiftUI has no
/// `Font.system(size:relativeTo:)` — `relativeTo:` exists only on
/// `Font.custom`, which would drag us off the system face. A bare
/// `Font.system(size:)` is frozen at that point size and ignores the user's
/// text-size setting entirely. So a token stores its metrics and resolves to a
/// concrete `Font` inside a view modifier that can read the environment.
///
/// **The safety property.** `UIFontMetrics.scaledValue(for:)` returns its input
/// unchanged at the default content size category, so every token renders at
/// *exactly* its literal size for a user who has not changed Text Size.
/// Converting a fixed `Font.system(size: 15)` to `PDSFont(size: 15, ...)` is a
/// visual no-op at default settings, by construction.
///
/// **Why `\.dynamicTypeSize` and not the app-wide category.** Resolving through
/// the environment means a `.dynamicTypeSize(...)` cap applied by an ancestor
/// still clamps this text — the fixed-geometry caps elsewhere in the app keep
/// working.
struct PDSFont: Equatable {
    var size: CGFloat
    var weight: Font.Weight
    var design: Font.Design
    /// The stock text style whose growth curve this token follows.
    var textStyle: Font.TextStyle

    init(
        size: CGFloat,
        weight: Font.Weight = .regular,
        design: Font.Design = .default,
        relativeTo textStyle: Font.TextStyle
    ) {
        self.size = size
        self.weight = weight
        self.design = design
        self.textStyle = textStyle
    }

    /// Same token at a different weight (mirrors `Font.weight(_:)`).
    func weight(_ weight: Font.Weight) -> PDSFont {
        var copy = self
        copy.weight = weight
        return copy
    }

    /// The non-scaling font, for the rare call site whose geometry is genuinely
    /// fixed. Prefer letting the token scale and reflowing the layout instead.
    var fixed: Font {
        .system(size: size, weight: weight, design: design)
    }

    /// The concrete font for a given Dynamic Type size.
    func resolved(for dynamicTypeSize: DynamicTypeSize) -> Font {
        .system(
            size: PDSFont.scaledSize(size, textStyle: textStyle, dynamicTypeSize: dynamicTypeSize),
            weight: weight,
            design: design
        )
    }

    /// `size` scaled along `textStyle`'s curve for `dynamicTypeSize`.
    /// Exposed for tests, which assert the tokens actually move.
    static func scaledSize(
        _ size: CGFloat,
        textStyle: Font.TextStyle,
        dynamicTypeSize: DynamicTypeSize
    ) -> CGFloat {
        UIFontMetrics(forTextStyle: uiTextStyle(for: textStyle))
            .scaledValue(
                for: size,
                compatibleWith: UITraitCollection(
                    preferredContentSizeCategory: contentSizeCategory(for: dynamicTypeSize)
                )
            )
    }

    static func uiTextStyle(for style: Font.TextStyle) -> UIFont.TextStyle {
        switch style {
        case .largeTitle: return .largeTitle
        case .title: return .title1
        case .title2: return .title2
        case .title3: return .title3
        case .headline: return .headline
        case .subheadline: return .subheadline
        case .body: return .body
        case .callout: return .callout
        case .footnote: return .footnote
        case .caption: return .caption1
        case .caption2: return .caption2
        @unknown default: return .body
        }
    }

    static func contentSizeCategory(for size: DynamicTypeSize) -> UIContentSizeCategory {
        switch size {
        case .xSmall: return .extraSmall
        case .small: return .small
        case .medium: return .medium
        case .large: return .large
        case .xLarge: return .extraLarge
        case .xxLarge: return .extraExtraLarge
        case .xxxLarge: return .extraExtraExtraLarge
        case .accessibility1: return .accessibilityMedium
        case .accessibility2: return .accessibilityLarge
        case .accessibility3: return .accessibilityExtraLarge
        case .accessibility4: return .accessibilityExtraExtraLarge
        case .accessibility5: return .accessibilityExtraExtraExtraLarge
        @unknown default: return .large
        }
    }
}

private struct PDSFontModifier: ViewModifier {
    let token: PDSFont
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // `ViewModifier` is `@MainActor`, which would make the memberwise init —
    // and therefore the `font(_:)` overload below — main-actor isolated.
    // SwiftUI's own `font(_:)` is `nonisolated`, and some `@ViewBuilder`
    // closures (e.g. `PhotosPicker`'s label) are evaluated in a nonisolated
    // context, so the overload has to match SwiftUI's isolation to be usable
    // everywhere the built-in one is.
    nonisolated init(token: PDSFont) {
        self.token = token
    }

    func body(content: Content) -> some View {
        content.font(token.resolved(for: dynamicTypeSize))
    }
}

extension View {
    /// Apply a Dynamic Type–aware PDS type token. Overloads `View.font(_:)` so
    /// existing `.font(PDS.TypeScale.body)` call sites keep working verbatim.
    nonisolated func font(_ token: PDSFont) -> some View {
        modifier(PDSFontModifier(token: token))
    }
}

enum PDS {

    // MARK: Spacing — 8pt foundation, 4pt half-steps where needed
    enum Space {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 20
        static let xxl: CGFloat = 24
        static let xxxl: CGFloat = 32
        static let huge: CGFloat = 44

        /// Standard horizontal screen margin.
        static let screenH: CGFloat = 20
        /// Standard bottom inset to clear the tab bar.
        static let bottomChrome: CGFloat = 108
    }

    // MARK: Radius
    enum Radius {
        static let sm: CGFloat = 10
        static let md: CGFloat = 14
        static let lg: CGFloat = 18
        static let xl: CGFloat = 24
        static let pill: CGFloat = 999
    }

    // MARK: Borders / hairlines
    enum Border {
        static let hairline: CGFloat = 1
        static let strong: CGFloat = 1.5
    }

    // MARK: Motion — single source for durations; respects Reduce Motion at call sites
    enum Motion {
        static let quick: Double = 0.16
        static let base: Double = 0.22
        static let settle: Double = 0.30

        static var reveal: Animation { .easeOut(duration: settle) }
        static var press: Animation { .easeOut(duration: quick) }
        static var expand: Animation { .easeInOut(duration: base) }
    }

    // MARK: Type scale — system font, anchored to Dynamic Type text styles
    //
    // Every token is a `PDSFont`: an exact design size plus the text style
    // whose growth curve it follows. The literal size is what renders at the
    // *default* text size; the `relativeTo:` anchor is the style the token
    // scales along when the user changes Text Size or turns on Larger
    // Accessibility Sizes. Anchors are the stock style nearest the token's
    // design size, so proportions between tokens stay stable as they scale.
    //
    // Do not replace these with bare `Font.system(size:)` — that pins text at a
    // fixed point size and silently ignores the user's accessibility setting,
    // which is exactly the bug this scale used to have.
    enum TypeScale {
        /// Big hero metric (e.g. composite score, dollar totals).
        static let displayXL = PDSFont(size: 40, weight: .bold, design: .default, relativeTo: .largeTitle)
        static let display = PDSFont(size: 32, weight: .bold, design: .default, relativeTo: .title)
        static let screenTitle = PDSFont(size: 26, weight: .semibold, relativeTo: .title2)
        static let sectionTitle = PDSFont(size: 19, weight: .semibold, relativeTo: .title3)
        static let bodyStrong = PDSFont(size: 15, weight: .semibold, relativeTo: .subheadline)
        static let body = PDSFont(size: 15, weight: .regular, relativeTo: .subheadline)
        /// 14 sits exactly between `.footnote` (13) and `.subheadline` (15);
        /// anchored to `.subheadline` so secondary prose scales in step with
        /// `body`/`bodyStrong` rather than drifting smaller than them.
        static let callout = PDSFont(size: 14, weight: .regular, relativeTo: .subheadline)
        static let label = PDSFont(size: 12, weight: .semibold, relativeTo: .caption)
        static let mono = PDSFont(size: 15, weight: .semibold, design: .rounded, relativeTo: .subheadline)
        /// True monospace for evidence/proof text — sourced figures should
        /// read as data, not prose. (`mono` above is rounded, not monospaced.)
        static let monoSmall = PDSFont(size: 13, weight: .medium, design: .monospaced, relativeTo: .footnote)

        /// Eyebrow tracking for uppercase labels.
        static let eyebrowTracking: CGFloat = 1.4
    }

    // MARK: Semantic color — derived from the brand palette, meaning only
    enum Semantic {
        static let positive = AppPalette.success
        static let negative = Color(
            light: UIColor(red: 188 / 255, green: 58 / 255, blue: 47 / 255, alpha: 1),
            dark: UIColor(red: 240 / 255, green: 124 / 255, blue: 112 / 255, alpha: 1)
        )
        static let warning = Color(
            light: UIColor(red: 168 / 255, green: 118 / 255, blue: 24 / 255, alpha: 1),
            dark: UIColor(red: 226 / 255, green: 184 / 255, blue: 92 / 255, alpha: 1)
        )
        static let accent = AppPalette.navy

        /// Neutral fill for inactive controls / skeletons.
        static let neutralFill = AppPalette.line
    }
}

// Local light/dark color initializer (mirrors AppTheme's private one).
private extension Color {
    init(light: UIColor, dark: UIColor) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : light
        })
    }
}

// MARK: - Buttons

enum PDSButtonKind {
    case primary   // filled navy, white label — the one obvious action
    case secondary // bordered, ink label
    case ghost     // text-only, navy label
    case destructive
}

struct PDSButtonStyle: ButtonStyle {
    var kind: PDSButtonKind = .primary
    var fullWidth: Bool = true
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(PDS.TypeScale.bodyStrong)
            .foregroundStyle(foreground)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .padding(.vertical, 14)
            .padding(.horizontal, fullWidth ? 16 : 22)
            .background(background(pressed: configuration.isPressed))
            .overlay(
                RoundedRectangle(cornerRadius: PDS.Radius.pill, style: .continuous)
                    .stroke(borderColor, lineWidth: kind == .secondary ? PDS.Border.hairline : 0)
            )
            .clipShape(RoundedRectangle(cornerRadius: PDS.Radius.pill, style: .continuous))
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: PDS.Radius.pill, style: .continuous))
            .animation(PDS.Motion.press, value: configuration.isPressed)
    }

    private var foreground: Color {
        switch kind {
        case .primary, .destructive: return .white
        case .secondary: return AppPalette.ink
        case .ghost: return AppPalette.navy
        }
    }

    private func background(pressed: Bool) -> some View {
        let base: Color
        switch kind {
        case .primary: base = AppPalette.navy
        case .destructive: base = PDS.Semantic.negative
        case .secondary, .ghost: base = .clear
        }
        return base.opacity(pressed ? 0.82 : 1)
    }

    private var borderColor: Color {
        kind == .secondary ? AppPalette.line.opacity(2) : .clear
    }
}

extension View {
    /// Apply a Pathivon button style. Use on a `Button`'s label.
    func pdsButton(_ kind: PDSButtonKind = .primary, fullWidth: Bool = true) -> some View {
        buttonStyle(PDSButtonStyle(kind: kind, fullWidth: fullWidth))
    }
}

// MARK: - Input field chrome

/// Standard chrome for text inputs and input-like containers (pickers,
/// suggestion lists). One radius, one border, one fill — no per-screen
/// variants.
struct PDSFieldChrome: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(PDS.TypeScale.body)
            .padding(.horizontal, PDS.Space.lg)
            .padding(.vertical, 13)
            .background(AppPalette.surfaceRaised)
            .overlay(
                RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous)
                    .stroke(AppPalette.line, lineWidth: PDS.Border.hairline)
            )
            .clipShape(RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous))
    }
}

extension View {
    /// Apply Pathivon input-field chrome to a TextField/SecureField or an
    /// input-like container.
    func pdsField() -> some View {
        modifier(PDSFieldChrome())
    }

    /// Focus-aware input-field chrome for text-entry fields
    /// (`TextField`/`SecureField`). Applies the standard chrome, binds focus,
    /// and makes the **entire visible field rectangle — including the padding
    /// around the text — a reliable hit target** that focuses the field on the
    /// first tap. Without this, taps landing on the padded grey area miss the
    /// underlying text field's smaller hit region and appear to do nothing.
    ///
    /// Use `pdsField()` (no focus) for non-focusable input-like containers such
    /// as pickers, date pickers, and menus. Mirrors the tap-to-focus pattern
    /// already used by `PDSCodeEntry`.
    func pdsField<Value: Hashable>(
        focus: FocusState<Value?>.Binding,
        equals field: Value
    ) -> some View {
        modifier(PDSFieldChrome())
            .focused(focus, equals: field)
            .contentShape(Rectangle())
            .onTapGesture {
                if focus.wrappedValue != field {
                    focus.wrappedValue = field
                }
            }
    }
}

// MARK: - Inline note (semantic helper text under fields / actions)

/// Small semantic message: validation errors, warnings, quiet guidance.
/// Color-independent (icon + text) so tone survives accessibility settings.
struct PDSInlineNote: View {
    enum Tone { case error, warning, info, positive }
    let text: String
    var tone: Tone = .info

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: PDS.Space.xs + 2) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
            Text(text)
                .font(PDS.TypeScale.callout)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(color)
        .accessibilityElement(children: .combine)
    }

    private var color: Color {
        switch tone {
        case .error: return PDS.Semantic.negative
        case .warning: return PDS.Semantic.warning
        case .positive: return PDS.Semantic.positive
        case .info: return .secondary
        }
    }

    private var icon: String {
        switch tone {
        case .error: return "exclamationmark.circle"
        case .warning: return "exclamationmark.triangle"
        case .positive: return "checkmark.circle"
        case .info: return "info.circle"
        }
    }
}

// MARK: - Segmented filter (pill row)

struct PDSSegmentedControl<Value: Hashable>: View {
    let options: [Value]
    @Binding var selection: Value
    let title: (Value) -> String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Namespace private var ns

    var body: some View {
        // Dynamic Type: at accessibility sizes the pill row can no longer fit
        // the screen width, and squeezing it wraps labels mid-word ("Voice/s").
        // Labels stay on one line and the row scrolls horizontally instead.
        // Below accessibility sizes this is the original layout untouched, so
        // default-size rendering is unchanged.
        if dynamicTypeSize.isAccessibilitySize {
            ScrollView(.horizontal, showsIndicators: false) { row }
        } else {
            row
        }
    }

    private var row: some View {
        HStack(spacing: PDS.Space.xs) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                Button {
                    selection = option
                } label: {
                    Text(title(option))
                        .font(PDSFont(size: 13, weight: isSelected ? .semibold : .medium, relativeTo: .footnote))
                        .foregroundStyle(isSelected ? AppPalette.ink : Color.secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, PDS.Space.md)
                        .padding(.vertical, PDS.Space.sm)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(AppPalette.surfaceRaised)
                                    .matchedGeometryEffect(id: "pdsSeg", in: ns)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
        }
        .padding(PDS.Space.xs)
        .background(Capsule().fill(AppPalette.line.opacity(1.4)))
        .animation(reduceMotion ? nil : PDS.Motion.expand, value: selection)
    }
}

// MARK: - Filter pill (standalone, toggle)

struct PDSFilterPill: View {
    let label: String
    var isOn: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(PDSFont(size: 13, weight: .medium, relativeTo: .footnote))
                .foregroundStyle(isOn ? .white : AppPalette.ink)
                .padding(.horizontal, PDS.Space.lg)
                .padding(.vertical, PDS.Space.sm)
                .background(
                    Capsule().fill(isOn ? AppPalette.navy : AppPalette.surfaceRaised)
                )
                .overlay(
                    Capsule().stroke(AppPalette.line, lineWidth: isOn ? 0 : PDS.Border.hairline)
                )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Section header

struct PDSSectionHeader: View {
    let title: String
    var eyebrow: String? = nil
    var trailingLabel: String? = nil
    var onTrailingTap: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .lastTextBaseline) {
            VStack(alignment: .leading, spacing: PDS.Space.xxs) {
                if let eyebrow {
                    Text(eyebrow.uppercased())
                        .font(PDS.TypeScale.label)
                        .tracking(PDS.TypeScale.eyebrowTracking)
                        .foregroundStyle(.secondary)
                }
                Text(title)
                    .font(PDS.TypeScale.sectionTitle)
                    .foregroundStyle(AppPalette.ink)
            }
            Spacer(minLength: PDS.Space.md)
            if let trailingLabel {
                Button {
                    onTrailingTap?()
                } label: {
                    HStack(spacing: 2) {
                        Text(trailingLabel)
                            .font(PDS.TypeScale.label)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(AppPalette.navy)
                }
                .buttonStyle(.plain)
                .disabled(onTrailingTap == nil)
            }
        }
    }
}

// MARK: - Stage progress (multi-stage flows: onboarding, account setup)

struct PDSStageChip: Identifiable {
    enum State {
        case done, current, upcoming
    }

    let id = UUID()
    let label: String
    let state: State
    /// Explicit override so call sites needing an exact legacy accessibility
    /// string (e.g. onboarding's existing "step N of M" label) aren't forced
    /// into a derived phrasing that could silently drift from today's copy.
    var accessibilityLabelOverride: String? = nil
}

/// Horizontal row of stage pills for multi-stage flows. Purely decorative/
/// display — callers own their own step state machine. `.done` uses a plain
/// checkmark + neutral chip chrome (not a tinted fill) so it never competes
/// with navy `.current` as a second accent color.
struct PDSStageProgressRow: View {
    let stages: [PDSStageChip]
    var compactPadding: Bool = false

    var body: some View {
        HStack(spacing: PDS.Space.xs + 2) {
            ForEach(stages) { stage in
                chip(for: stage)
            }
        }
    }

    @ViewBuilder
    private func chip(for stage: PDSStageChip) -> some View {
        HStack(spacing: 4) {
            if stage.state == .done {
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .bold))
            }
            Text(stage.label)
                .font(PDS.TypeScale.label)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .foregroundStyle(stage.state == .current ? .white : AppPalette.ink)
        .frame(maxWidth: .infinity)
        .padding(.vertical, compactPadding ? 8 : 10)
        .background(
            Capsule().fill(stage.state == .current ? AppPalette.navy : AppPalette.surfaceRaised)
        )
        .overlay(
            Capsule().stroke(AppPalette.line, lineWidth: stage.state == .current ? 0 : PDS.Border.hairline)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            stage.accessibilityLabelOverride ?? "\(stage.label)\(stage.state == .done ? ", completed" : stage.state == .current ? ", current" : "")"
        )
    }
}

// MARK: - Stat block (big-number hierarchy)

struct PDSStatBlock: View {
    let value: String
    let label: String
    var delta: String? = nil
    var deltaDirection: PDSDeltaDirection = .neutral
    var alignment: HorizontalAlignment = .leading

    var body: some View {
        VStack(alignment: alignment, spacing: PDS.Space.xxs) {
            Text(label.uppercased())
                .font(PDS.TypeScale.label)
                .tracking(PDS.TypeScale.eyebrowTracking)
                .foregroundStyle(.secondary)
            Text(value)
                .font(PDS.TypeScale.display)
                .foregroundStyle(AppPalette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let delta {
                HStack(spacing: 3) {
                    if let symbol = deltaDirection.symbol {
                        Image(systemName: symbol)
                            .font(.system(size: 11, weight: .bold))
                    }
                    Text(delta)
                        .font(PDS.TypeScale.callout.weight(.semibold))
                }
                .foregroundStyle(deltaDirection.color)
            }
        }
        .frame(maxWidth: alignment == .center ? .infinity : nil, alignment: frameAlignment)
    }

    private var frameAlignment: Alignment {
        switch alignment {
        case .center: return .center
        case .trailing: return .trailing
        default: return .leading
        }
    }
}

enum PDSDeltaDirection {
    case up, down, neutral

    var color: Color {
        switch self {
        case .up: return PDS.Semantic.positive
        case .down: return PDS.Semantic.negative
        case .neutral: return .secondary
        }
    }

    var symbol: String? {
        switch self {
        case .up: return "arrow.up.right"
        case .down: return "arrow.down.right"
        case .neutral: return nil
        }
    }
}

// MARK: - Scannable data row (thin separators, not cards)

struct PDSDataRow<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    var systemImage: String? = nil
    var showsChevron: Bool = false
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: PDS.Space.md) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(AppPalette.navy)
                    .frame(width: 28, height: 28)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(PDS.TypeScale.bodyStrong)
                    .foregroundStyle(AppPalette.ink)
                if let subtitle {
                    Text(subtitle)
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: PDS.Space.sm)
            trailing()
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}

extension PDSDataRow where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil, systemImage: String? = nil, showsChevron: Bool = false) {
        self.init(title: title, subtitle: subtitle, systemImage: systemImage, showsChevron: showsChevron) { EmptyView() }
    }
}

// MARK: - Hairline divider

struct PDSDivider: View {
    var inset: CGFloat = 0
    var body: some View {
        Rectangle()
            .fill(AppPalette.line)
            .frame(height: PDS.Border.hairline)
            .padding(.leading, inset)
    }
}

// MARK: - Card (use sparingly, only when grouping/interaction warrants)

struct PDSCard<Content: View>: View {
    var padding: CGFloat = PDS.Space.lg
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .background(AppPalette.surfaceRaised)
            .overlay(
                RoundedRectangle(cornerRadius: PDS.Radius.lg, style: .continuous)
                    .stroke(AppPalette.line, lineWidth: PDS.Border.hairline)
            )
            .clipShape(RoundedRectangle(cornerRadius: PDS.Radius.lg, style: .continuous))
    }
}

// MARK: - Skeleton loader

struct PDSSkeleton: View {
    var width: CGFloat? = nil
    var height: CGFloat = 14
    var cornerRadius: CGFloat = PDS.Radius.sm
    /// Override for fixed-color canvases (e.g. the always-navy Home feed,
    /// where the adaptive line color would vanish in light mode).
    var tint: Color = AppPalette.line
    @State private var shimmer = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(tint.opacity(1.2))
            .frame(width: width, height: height)
            .opacity(reduceMotion ? 0.7 : (shimmer ? 0.45 : 0.9))
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                    shimmer = true
                }
            }
            .accessibilityHidden(true)
    }
}

/// Glossy loading sweep (Instagram-style): a soft highlight band travels
/// across the placeholder shapes while content loads. Apply to a skeleton
/// container; the sweep is masked to the content so only the shapes gleam.
private struct PDSShimmerModifier: ViewModifier {
    var highlight: Color = .white
    @State private var phase: CGFloat = -0.6
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay {
                if !reduceMotion {
                    GeometryReader { proxy in
                        LinearGradient(
                            colors: [.clear, highlight.opacity(0.30), .clear],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .frame(width: proxy.size.width * 0.55)
                        .offset(x: phase * proxy.size.width * 1.7)
                    }
                    .mask(content)
                    .allowsHitTesting(false)
                }
            }
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.25).repeatForever(autoreverses: false)) {
                    phase = 1.1
                }
            }
    }
}

extension View {
    /// Apply the PDS gloss sweep to skeleton/placeholder content.
    func pdsShimmer(highlight: Color = .white) -> some View {
        modifier(PDSShimmerModifier(highlight: highlight))
    }
}

/// A stack of skeleton lines for list-style loading.
struct PDSSkeletonRows: View {
    var count: Int = 4
    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.xl) {
            ForEach(0..<count, id: \.self) { _ in
                VStack(alignment: .leading, spacing: PDS.Space.sm) {
                    PDSSkeleton(width: 140, height: 16)
                    PDSSkeleton(height: 12)
                    PDSSkeleton(width: 220, height: 12)
                }
            }
        }
    }
}

// MARK: - Empty / error states

struct PDSEmptyState: View {
    let title: String
    let message: String
    var systemImage: String = "tray"
    var actionLabel: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: PDS.Space.md) {
            Image(systemName: systemImage)
                .font(.system(size: 30, weight: .regular))
                .foregroundStyle(.tertiary)
            Text(title)
                .font(PDS.TypeScale.sectionTitle)
                .foregroundStyle(AppPalette.ink)
                .multilineTextAlignment(.center)
            Text(message)
                .font(PDS.TypeScale.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let actionLabel, let action {
                Button(actionLabel, action: action)
                    .pdsButton(.secondary, fullWidth: false)
                    .padding(.top, PDS.Space.xs)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, PDS.Space.xxxl)
        .padding(.horizontal, PDS.Space.xl)
    }
}

struct PDSErrorState: View {
    let message: String
    var onRetry: (() -> Void)? = nil

    var body: some View {
        PDSEmptyState(
            title: "Something went wrong",
            message: message,
            systemImage: "exclamationmark.triangle",
            actionLabel: onRetry == nil ? nil : "Try again",
            action: onRetry
        )
    }
}

// MARK: - Status badge (color-independent: icon + text)

struct PDSStatusBadge: View {
    enum Tone { case positive, negative, warning, neutral }
    let label: String
    var tone: Tone = .neutral

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
            Text(label)
                .font(PDS.TypeScale.label)
                // Dynamic Type: badge labels are single status words. Without
                // this the enclosing row squeezes the capsule and the word
                // breaks mid-token ("Approv/ed"). Refusing to compress lets the
                // host row reflow around the badge instead.
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .foregroundStyle(color)
        .padding(.horizontal, PDS.Space.sm)
        .padding(.vertical, 4)
        .background(Capsule().fill(color.opacity(0.12)))
    }

    private var color: Color {
        switch tone {
        case .positive: return PDS.Semantic.positive
        case .negative: return PDS.Semantic.negative
        case .warning: return PDS.Semantic.warning
        case .neutral: return AppPalette.navy
        }
    }

    private var icon: String {
        switch tone {
        case .positive: return "checkmark"
        case .negative: return "xmark"
        case .warning: return "exclamationmark"
        case .neutral: return "circle.fill"
        }
    }
}

// MARK: - Confidence / progress meter (honest, labeled)

struct PDSMeter: View {
    let value: Int            // 0...100
    var trackHeight: CGFloat = 8
    var accent: Color = AppPalette.navy

    private var clamped: CGFloat { CGFloat(min(max(value, 0), 100)) / 100 }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(AppPalette.line.opacity(1.4))
                Capsule()
                    .fill(accent)
                    .frame(width: max(trackHeight, geo.size.width * clamped))
            }
        }
        .frame(height: trackHeight)
        .accessibilityElement()
        .accessibilityLabel("Score")
        .accessibilityValue("\(value) out of 100")
    }
}

// MARK: - Avatar (shell top bar, drawer headers, profile identity)

enum PDSAvatarSize {
    case small   // 28 — inline rows, list previews
    case medium  // 38 — shell top bar
    case large   // 44 — data rows
    case xlarge  // 64 — drawer / sheet headers
    case huge    // 108 — profile / account setup

    var dimension: CGFloat {
        switch self {
        case .small: return 28
        case .medium: return 38
        case .large: return 44
        case .xlarge: return 64
        case .huge: return 108
        }
    }

    fileprivate var font: Font {
        switch self {
        case .small: return .system(size: 11, weight: .bold)
        case .medium: return .system(size: 15, weight: .bold)
        case .large: return .system(size: 16, weight: .bold)
        case .xlarge: return .system(size: 24, weight: .bold)
        case .huge: return .system(size: 34, weight: .bold)
        }
    }
}

/// Circular identity mark used anywhere a person/account needs a face:
/// image when available, navy-filled initials otherwise. One shape, one
/// fallback rule, so avatars never drift into per-surface variants.
struct PDSAvatar: View {
    var imageData: Data?
    let initials: String
    var size: PDSAvatarSize = .medium
    var showsBorder: Bool = false
    var showsShadow: Bool = false
    var isVerified: Bool = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if let imageData, let uiImage = UIImage(data: imageData) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                } else {
                    Text(initials)
                        .font(size.font)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(AppPalette.navy)
                }
            }
            .frame(width: size.dimension, height: size.dimension)
            .clipShape(Circle())
            .overlay {
                if showsBorder {
                    Circle().stroke(Color.white.opacity(0.9), lineWidth: 2)
                }
            }
            .shadow(color: showsShadow ? AppPalette.shadow.opacity(0.22) : .clear, radius: showsShadow ? 10 : 0, y: showsShadow ? 4 : 0)

            if isVerified {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: max(10, size.dimension * 0.3), weight: .semibold))
                    .foregroundStyle(AppPalette.navy)
                    .background(Circle().fill(.white).padding(-1))
            }
        }
        .accessibilityHidden(true)
    }

    /// Shared initials rule: first letter of up to the first two words.
    static func initials(from name: String, fallback: String = "P") -> String {
        let pieces = name
            .split(whereSeparator: \.isWhitespace)
            .prefix(2)
            .map { $0.prefix(1).uppercased() }
        return pieces.isEmpty ? fallback : pieces.joined()
    }
}

// MARK: - Search bar (compact pill, shell + surface search entry points)

struct PDSSearchBar: View {
    @Binding var text: String
    var placeholder: String = "Search"
    var maxWidth: CGFloat? = nil

    var body: some View {
        HStack(spacing: PDS.Space.sm) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.secondary)

            TextField(placeholder, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(PDS.TypeScale.callout)
                .foregroundStyle(AppPalette.ink)
        }
        .padding(.horizontal, PDS.Space.lg)
        .frame(height: 40)
        .background(AppPalette.surfaceRaised)
        .overlay(
            RoundedRectangle(cornerRadius: PDS.Radius.pill, style: .continuous)
                .stroke(AppPalette.line, lineWidth: PDS.Border.hairline)
        )
        .clipShape(RoundedRectangle(cornerRadius: PDS.Radius.pill, style: .continuous))
        .frame(maxWidth: maxWidth)
    }
}

// MARK: - Bottom navigation (formalized tab bar: tick + icon, haptic pop)

struct PDSBottomNavItem<Selection: Hashable>: Identifiable {
    let id: Selection
    let systemImage: String
    let accessibilityLabel: String

    init(id: Selection, systemImage: String, accessibilityLabel: String) {
        self.id = id
        self.systemImage = systemImage
        self.accessibilityLabel = accessibilityLabel
    }
}

/// One tab bar shape for the whole app: navy tick + icon, light haptic and
/// scale-pop on selection, hairline top divider. Generic over the caller's
/// own tab enum so shell, admin, and creator navs share one implementation.
struct PDSBottomNavBar<Selection: Hashable>: View {
    let items: [PDSBottomNavItem<Selection>]
    @Binding var selection: Selection

    @Environment(\.colorScheme) private var colorScheme
    @State private var poppingID: Selection?
    @State private var popResetTask: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 0) {
            PDSDivider()

            HStack(spacing: 0) {
                ForEach(items) { item in
                    let isSelected = item.id == selection
                    Button {
                        selection = item.id
                        triggerHaptic()
                        triggerPop(for: item.id)
                    } label: {
                        VStack(spacing: 0) {
                            Capsule()
                                .fill(isSelected ? AppPalette.navy : .clear)
                                .frame(width: 26, height: 3)
                                .padding(.bottom, 9)

                            Image(systemName: item.systemImage)
                                .font(.system(size: 20, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? AppPalette.navy : Color.secondary)
                        }
                        .scaleEffect(poppingID == item.id ? 0.8 : 1)
                        .animation(
                            .interactiveSpring(response: 0.32, dampingFraction: 0.46, blendDuration: 0.14),
                            value: poppingID == item.id
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.accessibilityLabel)
                }
            }
            .padding(.horizontal, PDS.Space.md)
            .padding(.top, PDS.Space.xxs)
            .padding(.bottom, bottomPadding)
            .background(barBackground)
        }
    }

    private var bottomPadding: CGFloat {
        colorScheme == .dark ? 10 : 8
    }

    private var barBackground: some View {
        (colorScheme == .dark ? AppPalette.homeHeroNavy : AppPalette.surfaceSolid)
            .ignoresSafeArea(edges: .bottom)
    }

    private func triggerHaptic() {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.prepare()
        generator.impactOccurred(intensity: 0.9)
    }

    private func triggerPop(for id: Selection) {
        popResetTask?.cancel()
        poppingID = id
        popResetTask = Task {
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                if poppingID == id {
                    poppingID = nil
                }
            }
        }
    }
}

// MARK: - Person row (avatar + name + verified + handle + subtitle + trailing)

/// A person/account row for inboxes, follow lists, and pickers: avatar with
/// initials fallback, display name with optional verified seal, handle and
/// subtitle lines, and a composable trailing slot (badge, button, chevron).
struct PDSPersonRow<Trailing: View>: View {
    let displayName: String
    var handle: String? = nil
    var subtitle: String? = nil
    var isVerified: Bool = false
    var avatarImageData: Data? = nil
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: PDS.Space.md) {
            PDSAvatar(
                imageData: avatarImageData,
                initials: PDSAvatar.initials(from: displayName),
                size: .large
            )

            VStack(alignment: .leading, spacing: PDS.Space.xxs) {
                HStack(spacing: PDS.Space.xs + 2) {
                    Text(displayName)
                        .font(PDS.TypeScale.bodyStrong)
                        .foregroundStyle(AppPalette.ink)

                    if isVerified {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(AppPalette.navy)
                    }
                }

                if let handle, !handle.isEmpty {
                    Text("@\(handle)")
                        .font(PDS.TypeScale.label)
                        .foregroundStyle(.secondary)
                }

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: PDS.Space.sm)

            trailing()
        }
        .padding(.vertical, PDS.Space.md)
        .accessibilityElement(children: .combine)
    }
}

extension PDSPersonRow where Trailing == EmptyView {
    init(
        displayName: String,
        handle: String? = nil,
        subtitle: String? = nil,
        isVerified: Bool = false,
        avatarImageData: Data? = nil
    ) {
        self.init(
            displayName: displayName,
            handle: handle,
            subtitle: subtitle,
            isVerified: isVerified,
            avatarImageData: avatarImageData
        ) { EmptyView() }
    }
}

// MARK: - Settings row (icon + label + value/badge + chevron)

/// One settings entry: leading icon, title/subtitle, trailing value text or
/// status badge, chevron when tappable. Rows stack inside grouped sections
/// with hairline dividers — the Instagram-reference settings hierarchy on
/// PDS tokens.
struct PDSSettingsRow: View {
    let title: String
    var subtitle: String? = nil
    var value: String? = nil
    /// When set, the trailing value renders as a PDSStatusBadge in this tone
    /// instead of plain text (e.g. verification state).
    var badgeTone: PDSStatusBadge.Tone? = nil
    let systemImage: String
    var isDestructive: Bool = false
    var action: (() -> Void)? = nil

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Button {
            action?()
        } label: {
            Group {
                // Dynamic Type: side-by-side text and trailing value stop
                // fitting at accessibility sizes — the title clipped mid-word
                // and status badges wrapped. The accessory drops onto its own
                // line there. Below accessibility sizes this is the original
                // single-row layout, unchanged.
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: PDS.Space.sm) {
                        HStack(alignment: .top, spacing: PDS.Space.md) {
                            icon
                            textBlock
                        }
                        accessory
                            .padding(.leading, 24 + PDS.Space.md)
                    }
                } else {
                    HStack(alignment: .top, spacing: PDS.Space.md) {
                        icon
                        textBlock
                        accessory
                            .padding(.top, 2)
                    }
                }
            }
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
    }

    private var icon: some View {
        Image(systemName: systemImage)
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(isDestructive ? PDS.Semantic.negative : AppPalette.navy)
            .frame(width: 24, height: 24)
            .padding(.top, 2)
    }

    private var textBlock: some View {
        VStack(alignment: .leading, spacing: PDS.Space.xxs) {
            Text(title)
                .font(PDS.TypeScale.bodyStrong)
                .foregroundStyle(isDestructive ? PDS.Semantic.negative : AppPalette.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                // Lets the title take the height it needs instead of being
                // clipped when it wraps at large text sizes.
                .fixedSize(horizontal: false, vertical: true)

            if let subtitle {
                Text(subtitle)
                    .font(PDS.TypeScale.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var accessory: some View {
        HStack(spacing: PDS.Space.sm) {
            if let value, !value.isEmpty {
                if let badgeTone {
                    PDSStatusBadge(label: value, tone: badgeTone)
                } else {
                    Text(value)
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            if action != nil {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
        }
    }
}

// MARK: - Profile header (identity + decision-first stats + accessory block)

struct PDSProfileStat: Identifiable {
    let id = UUID()
    let value: String
    let label: String
    var action: (() -> Void)? = nil
}

/// Profile identity header: avatar, name/handle, and a compact stat row.
/// Stats are intentionally quiet (small value + label pairs, not hero
/// numbers) — decision data leads, social counts stay secondary. Extra
/// content (snapshot block, action buttons) composes in via `accessory`.
struct PDSProfileHeader<Accessory: View>: View {
    let avatarImageData: Data?
    let initials: String
    let displayName: String
    var handle: String? = nil
    var stats: [PDSProfileStat] = []
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.lg) {
            HStack(alignment: .center, spacing: PDS.Space.lg) {
                PDSAvatar(imageData: avatarImageData, initials: initials, size: .xlarge)

                VStack(alignment: .leading, spacing: PDS.Space.xxs) {
                    Text(displayName)
                        .font(PDS.TypeScale.sectionTitle)
                        .foregroundStyle(AppPalette.ink)
                    if let handle, !handle.isEmpty {
                        Text("@\(handle)")
                            .font(PDS.TypeScale.callout.weight(.semibold))
                            .foregroundStyle(AppPalette.navySoft)
                    }
                }
            }

            if !stats.isEmpty {
                HStack(spacing: PDS.Space.xxl) {
                    ForEach(stats) { stat in
                        statView(stat)
                    }
                }
            }

            accessory()
        }
        .padding(.vertical, PDS.Space.sm)
    }

    @ViewBuilder
    private func statView(_ stat: PDSProfileStat) -> some View {
        let label = VStack(alignment: .leading, spacing: 2) {
            Text(stat.value)
                .font(PDS.TypeScale.bodyStrong)
                .foregroundStyle(AppPalette.ink)
                .monospacedDigit()
            Text(stat.label)
                .font(PDS.TypeScale.label)
                .foregroundStyle(.secondary)
        }

        if let action = stat.action {
            Button(action: action) {
                label.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            label
        }
    }
}

// MARK: - Compare row (path-vs-path dimension readout)

/// One decision dimension compared across two paths: title, quiet winner
/// badge, both values with meters (navy accent on the leading side), and an
/// optional plain-language readout. Rows stack with hairline dividers — a
/// section of data, not a card grid.
struct PDSCompareRow: View {
    enum Side { case left, right }

    let title: String
    let leftLabel: String
    let leftValue: Int
    let rightLabel: String
    let rightValue: Int
    /// Which side currently leads on this dimension (drives the navy accent).
    let leadingSide: Side
    /// Text for the quiet badge (typically the leading path's label).
    var leadingBadgeLabel: String? = nil
    /// Plain-language explanation rendered under the meters.
    var readout: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(PDS.TypeScale.bodyStrong)
                    .foregroundStyle(AppPalette.ink)
                Spacer(minLength: PDS.Space.sm)
                if let leadingBadgeLabel {
                    PDSStatusBadge(label: leadingBadgeLabel, tone: .neutral)
                }
            }

            HStack(alignment: .top, spacing: PDS.Space.xxl) {
                column(label: leftLabel, value: leftValue, isLeading: leadingSide == .left)
                column(label: rightLabel, value: rightValue, isLeading: leadingSide == .right)
            }

            if let readout {
                HStack(alignment: .top, spacing: PDS.Space.sm + 2) {
                    Rectangle()
                        .fill(AppPalette.navy)
                        .frame(width: 2)
                    Text(readout)
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.vertical, PDS.Space.lg)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title). \(leftLabel) \(leftValue), \(rightLabel) \(rightValue) out of 100.\(leadingBadgeLabel.map { " Leads: \($0)." } ?? "")")
    }

    private func column(label: String, value: Int, isLeading: Bool) -> some View {
        VStack(alignment: .leading, spacing: PDS.Space.sm) {
            Text(label)
                .font(PDS.TypeScale.label)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text("\(value)")
                .font(PDS.TypeScale.sectionTitle)
                .foregroundStyle(isLeading ? AppPalette.navy : AppPalette.ink)
                .monospacedDigit()
            PDSMeter(value: value, accent: isLeading ? AppPalette.navy : AppPalette.ink.opacity(0.4))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Proof block ("show your work" — monospace evidence with sources)

struct PDSProofLine: Identifiable {
    let id = UUID()
    /// The evidence statement (e.g. a sourced figure or citation label).
    let text: String
    /// Optional sub-line rendered beneath with a └ marker (vintage, caveat).
    var detail: String? = nil
    /// Optional source link; when present the line becomes tappable.
    var url: URL? = nil
}

/// The evidence treatment behind any sourced claim: quiet chrome, monospace
/// lines with ✓ markers, └ sub-details, and an optional caveat footer.
/// Typography carries the "proof" feel — the chrome stays calm (hairline
/// border, standard surface), per the approved card language.
struct PDSProofBlock: View {
    var title: String = "Sources"
    let lines: [PDSProofLine]
    var caveat: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            Text(title.uppercased())
                .font(PDS.TypeScale.label)
                .tracking(PDS.TypeScale.eyebrowTracking)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: PDS.Space.sm + 2) {
                ForEach(lines) { line in
                    VStack(alignment: .leading, spacing: PDS.Space.xxs) {
                        HStack(alignment: .firstTextBaseline, spacing: PDS.Space.sm) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(PDS.Semantic.positive)
                            proofText(for: line)
                        }
                        if let detail = line.detail {
                            Text("└ \(detail)")
                                .font(PDS.TypeScale.monoSmall)
                                .foregroundStyle(.tertiary)
                                .padding(.leading, 18)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }

            if let caveat {
                Text(caveat)
                    .font(PDS.TypeScale.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(PDS.Space.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppPalette.paper)
        .overlay(
            RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous)
                .stroke(AppPalette.line, lineWidth: PDS.Border.hairline)
        )
        .clipShape(RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func proofText(for line: PDSProofLine) -> some View {
        if let url = line.url {
            Link(destination: url) {
                HStack(alignment: .firstTextBaseline, spacing: PDS.Space.xs) {
                    Text(line.text)
                        .font(PDS.TypeScale.monoSmall)
                        .foregroundStyle(AppPalette.navy)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
        } else {
            Text(line.text)
                .font(PDS.TypeScale.monoSmall)
                .foregroundStyle(AppPalette.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Feed mode tabs (underlined text tabs for feed/stream switching)

/// Quiet underlined tabs for switching feed modes (For You / Following).
/// Text-first with a sliding underline — no pill chrome, so the tabs read as
/// part of the canvas rather than a control sitting on top of it.
/// `foreground` defaults to white for the fixed-navy Home canvas; pass
/// `AppPalette.ink` when hosting on an adaptive surface.
struct PDSFeedModeTabs<Value: Hashable>: View {
    let options: [Value]
    @Binding var selection: Value
    let title: (Value) -> String
    var foreground: Color = .white
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var ns

    var body: some View {
        HStack(spacing: PDS.Space.xxxl) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                Button {
                    selection = option
                } label: {
                    VStack(spacing: PDS.Space.xs + 2) {
                        Text(title(option))
                            .font(PDSFont(size: 15, weight: isSelected ? .semibold : .medium, relativeTo: .subheadline))
                            .foregroundStyle(isSelected ? foreground : foreground.opacity(0.6))
                            // Dynamic Type: the tab row lives in fixed-height
                            // top chrome, so a squeezed label truncated to
                            // "Followi…". Refusing to compress keeps the words
                            // whole; the row spacing below absorbs the width.
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)

                        ZStack {
                            Capsule()
                                .fill(Color.clear)
                                .frame(height: 3)
                            if isSelected {
                                Capsule()
                                    .fill(foreground)
                                    .frame(width: 28, height: 3)
                                    .matchedGeometryEffect(id: "pdsFeedTab", in: ns)
                            }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
        }
        .animation(reduceMotion ? nil : PDS.Motion.expand, value: selection)
    }
}

// MARK: - Back-to-top button (feed pages)

/// Small boxed arrow that slides in from the trailing edge once the top of
/// the page has scrolled out of view, and slides back off when the user
/// returns to the top (founder spec 2026-07-06). Colors are injectable for
/// the fixed-navy Home canvas vs. adaptive surfaces.
struct PDSBackToTopButton: View {
    var foreground: Color = AppPalette.ink
    var background: Color = AppPalette.surfaceRaised
    var border: Color = AppPalette.line
    let action: () -> Void

    var body: some View {
        Image(systemName: "arrow.up")
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(foreground)
            .frame(width: 40, height: 40)
            .background(background)
            .overlay(
                RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous)
                    .stroke(border, lineWidth: PDS.Border.hairline)
            )
            .clipShape(RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous))
            .contentShape(Rectangle())
            // Fires on touch-DOWN (not up) so the tap lands even while the
            // feed is mid-scroll/decelerating (founder spec 2026-07-06).
            .onLongPressGesture(
                minimumDuration: 0,
                maximumDistance: 12,
                perform: {},
                onPressingChanged: { pressing in
                    if pressing { action() }
                }
            )
            .accessibilityLabel("Back to top")
            .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Loading ring (media loads — determinate arc, IG reference)

/// Thin white progress ring for photo/video loads (founder spec 2026-07-06):
/// a determinate arc growing clockwise from 12 o'clock when progress is
/// known, a short spinning arc when it isn't. Replaces the stock spoked
/// spinner on media canvases; fixed white because those canvases are dark.
struct PDSLoadingRing: View {
    /// Load fraction 0...1, or nil while unknown (indeterminate spin).
    var progress: Double?
    var diameter: CGFloat = 36
    var lineWidth: CGFloat = 3.5
    @State private var spinAngle: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.22), lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: progress.map { max(0.03, min(1, $0)) } ?? 0.3)
                .stroke(
                    Color.white,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .rotationEffect(.degrees(progress == nil && !reduceMotion ? spinAngle : 0))
                .animation(.easeOut(duration: 0.2), value: progress)
        }
        .frame(width: diameter, height: diameter)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 1.0).repeatForever(autoreverses: false)) {
                spinAngle = 360
            }
        }
        .accessibilityLabel("Loading")
    }
}

// MARK: - Remote image (session-only in-memory cache)

/// Session-scoped image store for feed media. NSCache keeps decoded images
/// in RAM so they survive tab switches and scroll-away/back within a run,
/// auto-purge under memory pressure, and vanish on full app termination —
/// the founder's cache model (2026-07-06). Nothing touches disk: the fetch
/// session is ephemeral, so there is no URLCache spill either.
@MainActor
private enum PDSRemoteImageStore {
    static let cache: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.totalCostLimit = 64 * 1024 * 1024
        return cache
    }()
}

/// Byte-progress download so the loading ring can show real load status
/// (URLSession's async APIs report nothing until completion). The session's
/// default delegate queue is serial, so the mutable state is safe.
private final class PDSImageDownloadDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private var received = Data()
    private var expectedBytes: Int64 = -1
    private let onProgress: @Sendable (Double) -> Void
    private let onComplete: @Sendable (Data?) -> Void

    init(
        onProgress: @escaping @Sendable (Double) -> Void,
        onComplete: @escaping @Sendable (Data?) -> Void
    ) {
        self.onProgress = onProgress
        self.onComplete = onComplete
    }

    static func download(
        url: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async -> Data? {
        await withCheckedContinuation { continuation in
            let delegate = PDSImageDownloadDelegate(onProgress: onProgress) { data in
                continuation.resume(returning: data)
            }
            let session = URLSession(
                configuration: .ephemeral,
                delegate: delegate,
                delegateQueue: nil
            )
            session.dataTask(with: url).resume()
        }
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        expectedBytes = response.expectedContentLength
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        received.append(data)
        if expectedBytes > 0 {
            onProgress(Double(received.count) / Double(expectedBytes))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        onComplete(error == nil ? received : nil)
        session.finishTasksAndInvalidate()
    }
}

/// Drop-in replacement for bare `AsyncImage` in feed media: same
/// resizable/fill rendering, but loaded images stay cached for the session
/// instead of re-downloading every time the card leaves and re-enters view.
/// While loading, a white PDSLoadingRing shows the real byte progress.
struct PDSRemoteImage<Placeholder: View>: View {
    let url: URL?
    private let placeholder: Placeholder
    @State private var loadedImage: UIImage?
    @State private var loadProgress: Double?
    @State private var didFail = false

    init(url: URL?, @ViewBuilder placeholder: () -> Placeholder) {
        self.url = url
        self.placeholder = placeholder()
    }

    var body: some View {
        if let image = cachedOrLoadedImage {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            placeholder
                .overlay {
                    if url != nil, !didFail {
                        PDSLoadingRing(progress: loadProgress)
                    }
                }
                .task(id: url) {
                    await load()
                }
        }
    }

    private var cachedOrLoadedImage: UIImage? {
        if let loadedImage { return loadedImage }
        guard let url else { return nil }
        return PDSRemoteImageStore.cache.object(forKey: url as NSURL)
    }

    private func load() async {
        guard let url,
              PDSRemoteImageStore.cache.object(forKey: url as NSURL) == nil
        else { return }

        let data = await PDSImageDownloadDelegate.download(url: url) { fraction in
            Task { @MainActor in
                loadProgress = fraction
            }
        }

        guard let data, let image = UIImage(data: data) else {
            didFail = true
            return
        }

        let cost = image.cgImage.map { $0.bytesPerRow * $0.height } ?? data.count
        PDSRemoteImageStore.cache.setObject(image, forKey: url as NSURL, cost: cost)
        loadedImage = image
    }
}

// MARK: - Sheet scaffold (title + close, muted body, one dominant action)

/// Standard modal sheet anatomy (blueprint §4, Image 2): a plain title with a
/// quiet ✕, muted body content, and exactly one dominant pill action. No
/// stacked CTAs, no urgency chrome — the calm version of a bottom sheet.
struct PDSSheet<Content: View>: View {
    let title: String
    let actionLabel: String
    let onAction: () -> Void
    let onClose: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.xl) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(PDS.TypeScale.sectionTitle)
                    .foregroundStyle(AppPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: PDS.Space.md)

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }

            content

            Button(actionLabel, action: onAction)
                .pdsButton(.primary)
        }
        .padding(.horizontal, PDS.Space.screenH)
        .padding(.top, PDS.Space.xxl)
        .padding(.bottom, PDS.Space.xxxl)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .screenBackground()
        .presentationDetents([.medium])
        .presentationDragIndicator(.hidden)
    }
}

// MARK: - Limit prompt (free-tier seam: inline locked row + sheet variant)

/// Inline locked row for free-tier limits: quiet lock, plain words about what
/// Plus adds, one ghost action. Sits where the locked depth would render —
/// never a modal ambush, never counts down, never begs.
struct PDSLimitPromptRow: View {
    let title: String
    let detail: String
    var actionLabel: String = "See Plus"
    let onAction: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            HStack(alignment: .firstTextBaseline, spacing: PDS.Space.sm + 2) {
                Image(systemName: "lock")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(PDS.TypeScale.bodyStrong)
                    .foregroundStyle(AppPalette.ink)
            }

            Text(detail)
                .font(PDS.TypeScale.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Button(actionLabel, action: onAction)
                .pdsButton(.ghost, fullWidth: false)
                .padding(.leading, -22)
        }
        .padding(.vertical, PDS.Space.md)
        .padding(.leading, PDS.Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(AppPalette.line)
                .frame(width: 2)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Sheet variant for the moment a free limit is actually hit ("Saved
/// scenarios are full"). One explainer, one action, quiet close — the honest
/// version of an upsell: states the limit, never blocks what's already free.
struct PDSLimitPromptSheet: View {
    let title: String
    let message: String
    var actionLabel: String = "See Plus"
    let onSeePlus: () -> Void
    let onClose: () -> Void

    var body: some View {
        PDSSheet(
            title: title,
            actionLabel: actionLabel,
            onAction: onSeePlus,
            onClose: onClose
        ) {
            Text(message)
                .font(PDS.TypeScale.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Secure flow header (centered icon/title/muted body — Image 3 anatomy)

/// Full-screen secure-entry header (blueprint §4, Image 3 reference): a
/// centered icon, a strong title, and muted explanatory body. First consumer
/// is D12 email verification; reusable for any future full-screen code-entry
/// flow that needs the same calm anatomy.
struct PDSSecureFlowHeader: View {
    let systemImage: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: PDS.Space.lg) {
            Image(systemName: systemImage)
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(AppPalette.ink)
                .frame(width: 64, height: 64)
                .background(Circle().fill(AppPalette.surfaceRaised))

            VStack(spacing: PDS.Space.sm) {
                Text(title)
                    .font(PDS.TypeScale.sectionTitle)
                    .foregroundStyle(AppPalette.ink)
                    .multilineTextAlignment(.center)

                Text(message)
                    .font(PDS.TypeScale.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, PDS.Space.xl)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title). \(message)")
    }
}

// MARK: - Code entry (boxed OTP digit indicators — email/code verification)

/// Boxed digit-entry indicators for OTP-style codes (blueprint §4, Image 3
/// reference). A single invisible text field drives keyboard input so
/// paste/autofill/backspace behave like a normal field; the boxes are a pure
/// display layer. Reduce Motion-aware error shake.
struct PDSCodeEntry: View {
    @Binding var code: String
    var length: Int = 6
    var hasError: Bool = false
    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shakeOffset: CGFloat = 0

    var body: some View {
        ZStack {
            HStack(spacing: PDS.Space.sm) {
                ForEach(0..<length, id: \.self) { index in
                    digitBox(for: index)
                }
            }
            .offset(x: shakeOffset)

            TextField("", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused($isFocused)
                .opacity(0.01)
                .accessibilityLabel("Verification code")
                .onChange(of: code) { _, newValue in
                    let filtered = String(newValue.filter(\.isNumber).prefix(length))
                    if filtered != newValue {
                        code = filtered
                    }
                }
        }
        .contentShape(Rectangle())
        .onTapGesture { isFocused = true }
        .onAppear { isFocused = true }
        .onChange(of: hasError) { _, newValue in
            guard newValue else { return }
            triggerShake()
        }
    }

    private func digitBox(for index: Int) -> some View {
        let characters = Array(code)
        let hasDigit = index < characters.count
        let isActive = isFocused && index == characters.count

        return Text(hasDigit ? String(characters[index]) : "")
            .font(PDS.TypeScale.sectionTitle)
            .foregroundStyle(AppPalette.ink)
            .frame(width: 44, height: 52)
            .background(
                RoundedRectangle(cornerRadius: PDS.Radius.sm, style: .continuous)
                    .fill(AppPalette.surfaceRaised)
            )
            .overlay(
                RoundedRectangle(cornerRadius: PDS.Radius.sm, style: .continuous)
                    .stroke(
                        hasError ? PDS.Semantic.negative : (isActive ? AppPalette.navy : AppPalette.line),
                        lineWidth: hasError || isActive ? PDS.Border.strong : PDS.Border.hairline
                    )
            )
            .accessibilityHidden(true)
    }

    private func triggerShake() {
        guard !reduceMotion else { return }
        withAnimation(.easeInOut(duration: PDS.Motion.quick)) { shakeOffset = 8 }
        DispatchQueue.main.asyncAfter(deadline: .now() + PDS.Motion.quick) {
            withAnimation(.easeInOut(duration: PDS.Motion.quick)) { shakeOffset = -8 }
            DispatchQueue.main.asyncAfter(deadline: .now() + PDS.Motion.quick * 2) {
                withAnimation(.easeInOut(duration: PDS.Motion.quick)) { shakeOffset = 0 }
            }
        }
    }
}
