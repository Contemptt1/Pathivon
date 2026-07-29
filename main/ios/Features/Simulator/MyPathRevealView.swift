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
                    tier: anchor.tier
                )
                VStack(spacing: PDS.Space.sm) {
                    HStack(spacing: PDS.Space.sm) {
                        PDSStatusBadge(label: "\(anchor.tier.title) match", tone: badgeTone)
                        pathLabelChip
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
                    if onSelect != nil {
                        HStack(spacing: 4) {
                            Text("See the full read")
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .font(PDS.TypeScale.label)
                        .foregroundStyle(AppPalette.navy)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .onTapGesture { onSelect?(anchor) }
        .accessibilityAddTraits(onSelect != nil ? .isButton : [])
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
                    HStack(spacing: PDS.Space.md) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(alt.label)
                                .font(PDS.TypeScale.bodyStrong)
                                .foregroundStyle(AppPalette.ink)
                            Text("\(alt.tier.title) match")
                                .font(PDS.TypeScale.label)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(alt.matchPercent)%")
                            .font(PDS.TypeScale.mono)
                            .foregroundStyle(tierColor(alt.tier))
                        if onSelect != nil {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.tertiary)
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
            }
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
                Text("match")
                    .font(PDS.TypeScale.label)
                    .tracking(PDS.TypeScale.eyebrowTracking)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 168, height: 168)
        .accessibilityElement()
        .accessibilityLabel("\(tier.title) match, \(percent) percent")
    }
}
