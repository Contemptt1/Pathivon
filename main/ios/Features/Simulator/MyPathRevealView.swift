import SwiftUI

// MARK: - My Path read module (simulator remodel S3 reveal → S4-B dashboard
// Module 1, plan §5·h, §6·1)
//
// The reveal IS the first render of the My Path active surface (plan §5·h): the
// match meter animates in, the conditional read + rationale + ranked
// alternatives land, and the user is left ON their dashboard — not in a modal.
// This view is MODULE 1 of the living dashboard (`MyPathDashboardView`
// composes it as the anchor, top module): the match meter, conditional
// headline, top rationale, and ranked alternatives — tapping the anchor or an
// alternative calls `onSelect`, which the dashboard container turns into the
// drill-down push. Honest throughout: the tier is never inflated; a
// non-strong read is framed with "what would strengthen this," never doom.

/// Tier → semantic color (plan §4: ≥70 green / 40–69 yellow / <40 red).
private func tierColor(_ tier: MatchTier) -> Color {
    switch tier {
    case .strong: return PDS.Semantic.positive
    case .moderate: return PDS.Semantic.warning
    case .weak: return PDS.Semantic.negative
    }
}

struct MyPathReadModule: View {
    let read: MyPathRead
    let firstName: String
    var anchorType: AcademicPathType = .major
    var isReveal: Bool = false
    /// When `false`, the reveal meter holds at 0 instead of filling on appear —
    /// the iris reveal (`MyPathComputeRevealStage`) mounts this view under the
    /// splash and flips this to `true` only after the iris lands, so the fill
    /// plays once on-screen rather than unseen during the compute beat (plan
    /// §3d·3). Defaults to `true`, so the dashboard/non-reveal path and any
    /// direct reveal caller behave exactly as before.
    var meterFillTrigger: Bool = true
    /// Drill-down (plan §6·1 — absorbs old Compare's "show your work" job).
    /// Called with the anchor or an alternative when tapped; the dashboard
    /// container owns the actual navigation.
    var onSelect: ((MyPathMatch) -> Void)? = nil
    /// S5-B teaser (plan §7·a). When set, this module is rendering a FICTIONAL
    /// sample student's read, and the second-person framing that is correct for
    /// a real user ("if you stay in Finance…", "what you've told us") would
    /// read as the viewer's own result. Setting the name rewrites those two
    /// lines in the third person so the sample can never be mistaken for the
    /// viewer's — the same words, about a named someone else. Everything else,
    /// including the score and the engine's rationale, is untouched.
    var sampleStudentName: String? = nil

    @State private var animatedPercent: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var anchor: MyPathMatch { read.anchor }

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.xl) {
            header
            meterCard
            rationaleCard
            if !read.strongMatchFound {
                strengthenCard
            }
            if !read.alternatives.isEmpty {
                alternativesSection
            }
        }
        .onAppear(perform: animateIn)
        .onChange(of: meterFillTrigger) { _, _ in animateIn() }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: PDS.Space.xs) {
            Text(sampleStudentName.map { "SAMPLE READ — \($0.uppercased())" }
                 ?? (isReveal ? (firstName.isEmpty ? "Your read is ready" : "\(firstName), here's your read") : "Path Finder"))
                .font(PDS.TypeScale.label)
                .tracking(PDS.TypeScale.eyebrowTracking)
                .foregroundStyle(.secondary)
            Text("Path Finder — \(anchor.label)")
                .font(PDS.TypeScale.screenTitle)
                .foregroundStyle(AppPalette.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Meter + headline

    private var meterCard: some View {
        PDSCard {
            VStack(spacing: PDS.Space.lg) {
                MyPathMatchMeter(
                    percent: Int(animatedPercent.rounded()),
                    tier: anchor.tier,
                    sampleStudentName: sampleStudentName
                )
                VStack(spacing: PDS.Space.sm) {
                    // S6-A: two capsules side by side overflow the card at
                    // accessibility text sizes; stack them instead of letting
                    // either truncate. `ViewThatFits` keeps the default layout
                    // untouched and only reflows when it genuinely doesn't fit.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: PDS.Space.sm) {
                            PDSStatusBadge(label: "\(anchor.tier.title) match", tone: badgeTone)
                            pathLabelChip
                        }
                        VStack(spacing: PDS.Space.sm) {
                            PDSStatusBadge(label: "\(anchor.tier.title) match", tone: badgeTone)
                            pathLabelChip
                        }
                    }
                    Text(conditionalHeadline)
                        .font(PDS.TypeScale.sectionTitle)
                        .foregroundStyle(AppPalette.ink)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(provenanceLine)
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    if onSelect != nil {
                        HStack(spacing: 4) {
                            Text("See the full read")
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .accessibilityHidden(true)
                        }
                        .font(PDS.TypeScale.label)
                        .foregroundStyle(AppPalette.navy)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .onTapGesture { onSelect?(anchor) }
        // S6-A: the whole card is ONE tap target, so it has to be one
        // accessibility element too. `.accessibilityAddTraits(.isButton)` alone
        // (the previous code) put the trait on a container whose children were
        // still separate elements, so VoiceOver never offered the activation —
        // the anchor's drill-down was unreachable without sight. Combining also
        // means the meter's sample-framed label is read as part of the same
        // breath as the headline, which is exactly the honesty guarantee the
        // teaser needs.
        .accessibilityElement(children: onSelect != nil ? .combine : .contain)
        .accessibilityAddTraits(onSelect != nil ? .isButton : [])
        .accessibilityHint(onSelect != nil ? "Opens the full read behind this number" : "")
    }

    private var badgeTone: PDSStatusBadge.Tone {
        switch anchor.tier {
        case .strong: return .positive
        case .moderate: return .warning
        case .weak: return .negative
        }
    }

    private var pathLabelChip: some View {
        Text(pathLabel)
            .font(PDS.TypeScale.label)
            .foregroundStyle(.white)
            .padding(.horizontal, PDS.Space.sm)
            .padding(.vertical, 4)
            .background(Capsule().fill(AppPalette.navy))
    }

    /// Stay / Switch / Add label (plan §4 output shape). Deterministic from the
    /// read: stay when the anchor holds up; otherwise reflect the better path's
    /// type. Never phrased as a command — the headline stays conditional.
    private var pathLabel: String {
        guard let top = read.alternatives.first else { return "Stay Path" }
        if anchor.tier == .strong && anchor.matchPercent >= top.matchPercent { return "Stay Path" }
        if top.matchPercent > anchor.matchPercent + 5 {
            return top.type == .major ? "Switch Path" : "Add Path"
        }
        return "Stay Path"
    }

    /// Who the conditional headline is about: the viewer, or (in the S5-B
    /// teaser) the named fictional sample student.
    private var subject: String { sampleStudentName ?? "you" }
    private func verb(_ base: String, thirdPerson: String) -> String {
        sampleStudentName == nil ? base : thirdPerson
    }

    private var conditionalHeadline: String {
        if pathLabel == "Stay Path" {
            return "If \(subject) \(verb("stay", thirdPerson: "stays")) in \(anchor.label), here's how it lines up."
        }
        if let top = read.alternatives.first {
            let base = pathLabel == "Add Path" ? "add" : "switch to"
            let third = pathLabel == "Add Path" ? "adds" : "switches to"
            return "If \(subject) \(verb(base, thirdPerson: third)) \(top.label), the read is stronger."
        }
        return "If \(subject) \(verb("stay", thirdPerson: "stays")) in \(anchor.label), here's how it lines up."
    }

    /// The provenance line under the meter — whose answers produced this score.
    private var provenanceLine: String {
        guard let sampleStudentName else {
            return "Based on what you've told us and our cited data."
        }
        return "Based on what \(sampleStudentName) told us and our cited data."
    }

    // MARK: Rationale

    private var rationaleCard: some View {
        PDSCard {
            VStack(alignment: .leading, spacing: PDS.Space.md) {
                Text("Why this read")
                    .font(PDS.TypeScale.bodyStrong)
                    .foregroundStyle(AppPalette.ink)
                // The engine writes its rationale in the second person. In the
                // sample that "you" is the fictional student, so say so plainly
                // rather than leaving the reader to infer it.
                if let sampleStudentName {
                    Text("Below, “you” means \(sampleStudentName).")
                        .font(PDS.TypeScale.label)
                        .foregroundStyle(.secondary)
                }
                ForEach(Array(anchor.rationale.prefix(4).enumerated()), id: \.offset) { _, line in
                    HStack(alignment: .top, spacing: PDS.Space.sm) {
                        Image(systemName: "circle.fill")
                            .font(.system(size: 5))
                            .foregroundStyle(AppPalette.navy)
                            .padding(.top, 7)
                        Text(line)
                            .font(PDS.TypeScale.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if !anchor.sources.isEmpty {
                    PDSDivider()
                    ForEach(Array(anchor.sources.prefix(2).enumerated()), id: \.offset) { _, source in
                        Text(source.label)
                            .font(PDS.TypeScale.monoSmall)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: Honest "what would strengthen this" (non-strong only)

    private var strengthenCard: some View {
        PDSCard {
            VStack(alignment: .leading, spacing: PDS.Space.sm) {
                HStack(spacing: PDS.Space.sm) {
                    Image(systemName: "arrow.up.forward.circle")
                        .foregroundStyle(PDS.Semantic.warning)
                    Text("What would strengthen this read")
                        .font(PDS.TypeScale.bodyStrong)
                        .foregroundStyle(AppPalette.ink)
                }
                ForEach(Array(anchor.tradeoffs.prefix(3).enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("This is an honest read at the level we can support today — not an inflated one.")
                    .font(PDS.TypeScale.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Alternatives

    private var alternativesSection: some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            Text("Alternative paths")
                .font(PDS.TypeScale.sectionTitle)
                .foregroundStyle(AppPalette.ink)
            ForEach(read.alternatives.prefix(4)) { alt in
                Button {
                    onSelect?(alt)
                } label: {
                    // S6-A: at accessibility text sizes the label + percentage +
                    // chevron can't share a row without the label truncating, so
                    // the percentage drops to its own line. `ViewThatFits` leaves
                    // the default layout byte-identical and only reflows when the
                    // row genuinely overflows.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: PDS.Space.md) {
                            alternativeTitle(alt)
                            Spacer()
                            alternativePercent(alt)
                            alternativeChevron
                        }
                        VStack(alignment: .leading, spacing: PDS.Space.sm) {
                            alternativeTitle(alt)
                            HStack(spacing: PDS.Space.md) {
                                alternativePercent(alt)
                                Spacer()
                                alternativeChevron
                            }
                        }
                    }
                    .padding(.horizontal, PDS.Space.lg)
                    .padding(.vertical, PDS.Space.md)
                    .background(AppPalette.surfaceRaised)
                    .overlay(
                        RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous)
                            .stroke(AppPalette.line, lineWidth: PDS.Border.hairline)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: PDS.Radius.md, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // S6-A: read as one button — "Finance, moderate match, 62 percent" —
                // instead of three fragments, and say the percent as a word so
                // VoiceOver doesn't render "%" inconsistently.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(alt.label), \(alt.tier.title) match, \(alt.matchPercent) percent")
                .accessibilityAddTraits(.isButton)
            }
        }
    }

    private func alternativeTitle(_ alt: MyPathMatch) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(alt.label)
                .font(PDS.TypeScale.bodyStrong)
                .foregroundStyle(AppPalette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(alt.tier.title) match")
                .font(PDS.TypeScale.label)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func alternativePercent(_ alt: MyPathMatch) -> some View {
        Text("\(alt.matchPercent)%")
            .font(PDS.TypeScale.mono)
            .foregroundStyle(tierColor(alt.tier))
            .lineLimit(1)
            .fixedSize()
    }

    @ViewBuilder private var alternativeChevron: some View {
        if onSelect != nil {
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
    }

    // MARK: Animation

    private func animateIn() {
        let target = Double(anchor.matchPercent)
        guard isReveal, !reduceMotion else {
            animatedPercent = target
            return
        }
        // Deferred fill (iris reveal): hold at 0 until the trigger flips true,
        // so the fill plays once the read is actually on screen.
        guard meterFillTrigger else {
            animatedPercent = 0
            return
        }
        animatedPercent = 0
        withAnimation(.easeOut(duration: 1.0)) {
            animatedPercent = target
        }
    }
}

/// The circular match meter (plan §6·1). Tier color communicates at a glance;
/// the % is shown (at reveal and on the dashboard).
struct MyPathMatchMeter: View {
    let percent: Int
    let tier: MatchTier
    /// S6-A (accessibility). When this meter is showing a FICTIONAL sample
    /// student's score (the S5-B teaser), the sample framing must be carried in
    /// the meter's OWN VoiceOver label — not only in the pinned banner above it.
    /// A sighted user cannot look at the number without the "SAMPLE" banner in
    /// frame; a VoiceOver user can land directly on this element via the rotor,
    /// a direct-touch drag, or by resuming focus mid-screen. Same failure mode
    /// as the second-person bug caught in S5-B: whatever makes the sample
    /// unmistakable visually has to be unmistakable in the accessibility tree.
    var sampleStudentName: String? = nil

    /// S6-A (Dynamic Type). The ring is a fixed-geometry gauge — a circle with a
    /// number centred in it cannot reflow — so instead of capping Dynamic Type
    /// the ring itself GROWS with it, clamped at 240pt so it still fits inside
    /// the card gutters on the narrowest supported device (320pt wide screen,
    /// 2 × 20pt screen gutter, 2 × 16pt card padding ⇒ 248pt of usable width).
    /// The number then shrinks-to-fit inside whatever ring we ended up with, so
    /// the digits are never clipped by the stroke. No `.dynamicTypeSize(...max)`
    /// anywhere — at AX5 this reads noticeably larger than at the default size.
    @ScaledMetric(relativeTo: .largeTitle) private var scaledDiameter: CGFloat = 168
    private var diameter: CGFloat { min(max(scaledDiameter, 168), 240) }
    /// Stroke inset the centred text has to clear on both sides (ring stroke +
    /// breathing room), so `minimumScaleFactor` has a real box to fit into.
    private let textInset: CGFloat = 24

    var body: some View {
        ZStack {
            Circle()
                .stroke(AppPalette.line.opacity(1.4), lineWidth: 12)
            Circle()
                .trim(from: 0, to: CGFloat(min(max(percent, 0), 100)) / 100)
                .stroke(tierColor(tier), style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(percent)%")
                    .font(PDS.TypeScale.displayXL)
                    .foregroundStyle(AppPalette.ink)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                Text("match")
                    .font(PDS.TypeScale.label)
                    .tracking(PDS.TypeScale.eyebrowTracking)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(.horizontal, textInset)
        }
        .frame(width: diameter, height: diameter)
        .accessibilityElement()
        .accessibilityLabel(
            Self.accessibilityLabel(percent: percent, tier: tier, sampleStudentName: sampleStudentName)
        )
    }

    /// Pure, testable label composition (S6-A). Kept `static` so the sample
    /// framing is covered by a unit test rather than only by inspection.
    static func accessibilityLabel(percent: Int, tier: MatchTier, sampleStudentName: String?) -> String {
        let core = "\(tier.title) match, \(percent) percent"
        guard let name = sampleStudentName, !name.isEmpty else { return core }
        return "Sample. \(core). This is \(name)'s score — a made-up student — not yours."
    }
}
