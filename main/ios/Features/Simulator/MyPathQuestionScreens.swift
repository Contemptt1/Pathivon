import SwiftUI

// MARK: - My Path interview building blocks (simulator remodel S3, plan §5)
//
// PDS-styled structured controls for the guided interview: one focused question
// per screen, calm premium intake (never a chatbot, never a survey dump). These
// are the reusable pieces; MyPathInterviewView composes them per question.

/// The closeness-to-strong-match indicator (plan §5): a visual meter, NOT a step
/// counter, with the exact % hidden until the reveal.
struct MyPathProgressHeader: View {
    let progress: Double
    var onAbandon: (() -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: PDS.Space.sm) {
            HStack(spacing: PDS.Space.md) {
                PathivonLogoMark(size: 18)
                    .accessibilityHidden(true)
                Text("Building your read")
                    .font(PDS.TypeScale.label)
                    .tracking(PDS.TypeScale.eyebrowTracking)
                    .foregroundStyle(.secondary)
                    // S6-A: wrap rather than squeeze the close button off-screen.
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: PDS.Space.sm)
                if let onAbandon {
                    Button(action: onAbandon) {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                            // S6-A (hit target): a 13pt glyph with 6pt padding is
                            // a ~25pt target — well under the 44×44pt minimum.
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close interview")
                }
            }

            HStack(spacing: PDS.Space.sm) {
                // Decorative; `PathivonDialInMark` hides itself from the
                // accessibility tree internally (PathivonLogoKit) — verified, so
                // the S5 dial-in mark did not disturb this header's semantics.
                PathivonDialInMark(size: PathivonPathFinderMotion.headerMarkSize, progress: progress)
                    .animation(
                        reduceMotion ? nil : .snappy(duration: PathivonPathFinderMotion.tickSpringResponse),
                        value: progress
                    )

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(AppPalette.line.opacity(1.4))
                        Capsule()
                            .fill(AppPalette.navy)
                            .frame(width: max(8, geo.size.width * CGFloat(min(max(progress, 0), 1))))
                    }
                }
                .frame(height: 6)
                .animation(reduceMotion ? nil : PDS.Motion.reveal, value: progress)
                .accessibilityElement()
                .accessibilityLabel("Progress toward a confident read")
                // S6-A: the bar had a label but no value, so VoiceOver conveyed
                // that progress exists and nothing about how much — while a
                // sighted user reads the fill at a glance. The value is
                // deliberately COARSE, not a percentage: plan §5 hides the exact
                // number until the reveal, and a spoken "62 percent" would leak
                // what the bar itself never shows. This is parity, not a leak.
                .accessibilityValue(Self.coarseProgressDescription(progress))
            }
        }
    }

    /// Qualitative progress, matched to what the bar communicates visually.
    /// Pure + `static` so it is unit-tested rather than eyeballed.
    static func coarseProgressDescription(_ progress: Double) -> String {
        switch min(max(progress, 0), 1) {
        case ..<0.05:  return "Just started"
        case ..<0.35:  return "Early on"
        case ..<0.65:  return "About halfway"
        case ..<0.95:  return "Most of the way"
        default:       return "Nearly there"
        }
    }
}

/// One-question scaffold: progress header, prompt + subtitle, the control, and a
/// footer with Continue (+ optional Skip for skippable questions).
struct MyPathQuestionScaffold<Content: View>: View {
    let progress: Double
    let prompt: String
    let subtitle: String?
    let canContinue: Bool
    var continueTitle: String = "Continue"
    var isSkippable: Bool = false
    var onAbandon: (() -> Void)? = nil
    let onContinue: () -> Void
    var onSkip: (() -> Void)? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            MyPathProgressHeader(progress: progress, onAbandon: onAbandon)
                .padding(.horizontal, PDS.Space.screenH)
                .padding(.top, PDS.Space.sm)
                .padding(.bottom, PDS.Space.lg)

            ScrollView {
                VStack(alignment: .leading, spacing: PDS.Space.xl) {
                    VStack(alignment: .leading, spacing: PDS.Space.sm) {
                        Text(prompt)
                            .font(PDS.TypeScale.screenTitle)
                            .foregroundStyle(AppPalette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        if let subtitle {
                            Text(subtitle)
                                .font(PDS.TypeScale.callout)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    content()
                }
                .padding(.horizontal, PDS.Space.screenH)
                .padding(.bottom, PDS.Space.xxxl)
            }

            VStack(spacing: PDS.Space.sm) {
                Button(action: onContinue) {
                    Text(continueTitle)
                }
                .pdsButton(.primary)
                .disabled(!canContinue)

                if isSkippable, let onSkip {
                    Button(action: onSkip) {
                        Text("Skip")
                    }
                    .pdsButton(.ghost)
                }
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, PDS.Space.md)
            .padding(.bottom, PDS.Space.lg)
            .background(AppPalette.pageBackground)
        }
        .screenBackground()
    }
}

/// A single selectable option row (radio for single-select, checkbox for multi).
struct MyPathSelectableRow<Trailing: View>: View {
    let label: String
    let isSelected: Bool
    var isMulti: Bool = true
    let action: () -> Void
    /// S6-A. A control placed in `trailing` is nested inside this row's own
    /// `Button` label, so VoiceOver flattens the row to a single element and the
    /// nested button becomes unreachable — the "mark as top priority" star was
    /// a dead end without sight. Callers that put a real control in `trailing`
    /// pass its name + handler here and it is offered as a VoiceOver custom
    /// action on the row instead. Purely additive: rows without a trailing
    /// control are unchanged.
    var trailingAccessibilityActionName: String? = nil
    var trailingAccessibilityAction: (() -> Void)? = nil
    @ViewBuilder var trailing: () -> Trailing

    @ViewBuilder var body: some View {
        if let name = trailingAccessibilityActionName, let trailingAction = trailingAccessibilityAction {
            rowButton.accessibilityAction(named: Text(name), trailingAction)
        } else {
            rowButton
        }
    }

    private var rowButton: some View {
        Button(action: action) {
            HStack(spacing: PDS.Space.md) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(isSelected ? AppPalette.navy : Color.secondary.opacity(0.7))
                    // The checkbox/radio state is carried by the `.isSelected`
                    // trait below; letting VoiceOver also derive a name from the
                    // SF Symbol just doubles it up.
                    .accessibilityHidden(true)
                Text(label)
                    .font(PDS.TypeScale.body)
                    .foregroundStyle(AppPalette.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: PDS.Space.sm)
                trailing()
            }
            .padding(.horizontal, PDS.Space.lg)
            .padding(.vertical, 13)
            .background(AppPalette.surfaceRaised)
            .overlay(
                RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous)
                    .stroke(isSelected ? AppPalette.navy : AppPalette.line,
                            lineWidth: isSelected ? PDS.Border.strong : PDS.Border.hairline)
            )
            .clipShape(RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var symbol: String {
        if isMulti {
            return isSelected ? "checkmark.square.fill" : "square"
        }
        return isSelected ? "largecircle.fill.circle" : "circle"
    }
}

extension MyPathSelectableRow where Trailing == EmptyView {
    init(label: String, isSelected: Bool, isMulti: Bool = true, action: @escaping () -> Void) {
        self.init(
            label: label,
            isSelected: isSelected,
            isMulti: isMulti,
            action: action,
            trailingAccessibilityActionName: nil,
            trailingAccessibilityAction: nil,
            trailing: { EmptyView() }
        )
    }
}

/// A discrete confidence scale (structured control, not free text).
struct MyPathScaleControl: View {
    let config: MyPathScaleConfig
    @Binding var value: Int?

    private var steps: [Int] {
        stride(from: config.min, through: config.max, by: max(1, config.step)).map { $0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            HStack(spacing: PDS.Space.sm) {
                ForEach(steps, id: \.self) { step in
                    let isSelected = value == step
                    Button {
                        value = step
                    } label: {
                        Text(shortLabel(for: step))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(isSelected ? .white : AppPalette.ink)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(
                                RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous)
                                    .fill(isSelected ? AppPalette.navy : AppPalette.surfaceRaised)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous)
                                    .stroke(AppPalette.line, lineWidth: isSelected ? 0 : PDS.Border.hairline)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Self.stepAccessibilityLabel(step: step, config: config))
                    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                }
            }
            // S6-A (hit target): 14pt of vertical padding around a 13pt glyph is
            // ~41pt — just under the 44×44pt minimum at the default text size.
            .frame(minHeight: 44)

            // S6-A: `Text` + `Spacer` + `Text` truncated both scale anchors at
            // accessibility sizes ("Not sure yet" → "Not su…"). Give each half
            // the row and let them wrap.
            HStack(alignment: .top, spacing: PDS.Space.sm) {
                Text(config.lowLabel)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text(config.highLabel)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(PDS.TypeScale.label)
            .foregroundStyle(.secondary)
            // The endpoints are spoken as part of each step's own label; as
            // standalone elements they'd just be two orphaned fragments.
            .accessibilityHidden(true)
        }
    }

    /// Spoken label for one step of the scale (S6-A). The glyphs (○ ◔ ◑ ◕ ●)
    /// carry no meaning to a screen reader, and a bare "0 out of 100" doesn't
    /// say which end is which — so the endpoints name themselves. Pure +
    /// `static` so it's unit-tested.
    static func stepAccessibilityLabel(step: Int, config: MyPathScaleConfig) -> String {
        let base = "\(step) out of \(config.max)"
        if step == config.min { return "\(base), \(config.lowLabel)" }
        if step == config.max { return "\(base), \(config.highLabel)" }
        return base
    }

    private func shortLabel(for step: Int) -> String {
        let span = max(1, config.max - config.min)
        let position = Double(step - config.min) / Double(span)
        switch position {
        case ..<0.2: return "○"
        case ..<0.45: return "◔"
        case ..<0.7: return "◑"
        case ..<0.95: return "◕"
        default: return "●"
        }
    }
}

/// Text + suggestion list for school / major autocomplete (InstitutionDirectory
/// + SuggestionMatcher). Commits on suggestion tap or on the typed value.
struct MyPathAutocompleteField: View {
    let placeholder: String
    let options: [String]
    @Binding var text: String
    var onSelect: (String) -> Void
    @FocusState private var focused: Bool?

    private var suggestions: [String] {
        guard focused == true, !text.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        let matches = SuggestionMatcher.filteredSuggestions(query: text, in: options, limit: 6)
        if matches.count == 1, matches[0].caseInsensitiveCompare(text) == .orderedSame { return [] }
        return matches
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.sm) {
            TextField(placeholder, text: $text)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .pdsField(focus: $focused, equals: true)
                .onChange(of: text) { _, newValue in onSelect(newValue) }

            if !suggestions.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(suggestions.enumerated()), id: \.element) { index, suggestion in
                        Button {
                            text = suggestion
                            onSelect(suggestion)
                            focused = false
                        } label: {
                            HStack {
                                Text(suggestion)
                                    .font(PDS.TypeScale.body)
                                    .foregroundStyle(AppPalette.ink)
                                    .multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, PDS.Space.lg)
                            .padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if index < suggestions.count - 1 { PDSDivider() }
                    }
                }
                .background(AppPalette.surfaceRaised)
                .overlay(
                    RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous)
                        .stroke(AppPalette.line, lineWidth: PDS.Border.hairline)
                )
                .clipShape(RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous))
            }
        }
    }
}
