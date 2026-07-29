import SwiftUI

// MARK: - My Path living dashboard (simulator remodel S4-B/S4-C, plan §6)
//
// The `active`-state container for the Simulator tab: an ordered PDS scroll of
// modules. S4-B shipped MODULE 1 — path read + match meter + alternatives
// drill-down (plan §6·1). S4-C adds MODULE 2 — field pulse (plan §6·2).
// Modules 3–4 (trend line, check-in card) are LATER slices; this container is
// structured so they insert as ordered siblings, one line each, when their own
// slices land. Calm density: an absent module simply isn't there — no
// placeholder UI.
//
// This same view is also the reveal surface (plan §5·h): `MyPathComputeRevealStage`
// (`MyPathInterviewView.swift`) mounts it under the iris transition with
// `isReveal: true` and a deferred `meterFillTrigger` — the reveal IS the
// dashboard's first render, so the companion surface is what the user
// remembers, not a modal. That contract lives inside `MyPathReadModule`
// (`MyPathRevealView.swift`) and is untouched here; this view only adds the
// scroll shell, the honesty footnote, and the drill-down push.
struct MyPathDashboardView: View {
    @ObservedObject var session: AppSession
    let read: MyPathRead
    let firstName: String
    var anchorType: AcademicPathType = .major
    var isReveal: Bool = false
    var meterFillTrigger: Bool = true
    var onDone: (() -> Void)? = nil
    /// DEBUG-only injection points (inert in release; only the `-PathivonDebug*`
    /// hooks in `MyPathRootView` ever set them). `debugToday` overrides the
    /// check-in card's "today" so a milestone window can be forced open for
    /// screenshots; `debugTrendSeries` overrides the trend source with a seeded
    /// series so the line renders without writing real check-in history.
    var debugToday: Date? = nil
    var debugTrendSeries: [MyPathCheckIn]? = nil
    /// DEBUG screenshot aid: scrolls to a named module on appear ("trend" /
    /// "checkin") so a below-the-fold module is captured. `xcrun simctl` can't
    /// drive a scroll gesture headlessly. Inert in release.
    var debugScrollTarget: String? = nil
    /// S5-B teaser (plan §7·a). When true this dashboard is rendering a
    /// FICTIONAL sample student's read, not the viewer's, so the two modules
    /// sourced from the *viewer's* live account — the trend line (module 3) and
    /// the check-in card (module 4) — are omitted. Mixing the viewer's real
    /// check-in history into a sample frame would be exactly the kind of
    /// ambiguity §7·a forbids, and the sample student has no check-in history
    /// of her own to show. Module 1 (the read) and module 2 (field pulse, real
    /// cited data for the sample's field) render normally — the point of the
    /// teaser is that it looks like the real thing, because it is. Setting the
    /// name also switches Module 1's second-person copy into the third person
    /// (see `MyPathReadModule.sampleStudentName`), so no line in the sample
    /// ever addresses the viewer as though the read were theirs.
    var sampleStudentName: String? = nil
    private var sampleMode: Bool { sampleStudentName != nil }
    /// Optional content appended below the modules, inside the same scroll.
    /// Used by the teaser to place the Plus ledger *under* the worked sample
    /// (plan §7·a) without forking this container.
    var footer: AnyView? = nil

    /// `MyPathMatch` isn't `Hashable` (its dimension/weight/source payloads
    /// aren't), so the drill-down push uses the codebase's `isPresented:`
    /// navigation idiom (matches `FeedContentCard`'s `showingPostDetail`)
    /// rather than `navigationDestination(item:)`.
    @State private var selectedMatch: MyPathMatch?
    @State private var showingMatchDetail = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: PDS.Space.xl) {
                    // MARK: Module 1 — path read + match meter (plan §6·1)
                    MyPathReadModule(
                        read: read,
                        firstName: firstName,
                        anchorType: anchorType,
                        isReveal: isReveal,
                        meterFillTrigger: meterFillTrigger,
                        onSelect: { select($0) },
                        sampleStudentName: sampleStudentName
                    )

                    // MARK: Module 2 — field pulse (plan §6·2)
                    //
                    // `isReveal`-gated: the reveal (`MyPathComputeRevealStage`) mounts
                    // this same view under the iris transition specifically to keep
                    // that moment focused on the read landing (plan §5·h — "the reveal
                    // IS the dashboard's first render... the companion surface is the
                    // thing they remember, not a modal"). Field pulse is a
                    // return-visit module — "coming back a week later and finding it
                    // still working for you" (plan §1) — not part of the reveal beat,
                    // so it renders only on later dashboard visits (`isReveal == false`).
                    if !isReveal {
                        MyPathFieldPulseModule(session: session, cluster: read.anchor.cluster)
                    }

                    if !isReveal && !sampleMode {
                        // MARK: Module 3 — trend line (plan §6·3)
                        //
                        // Same reveal-beat reasoning as field pulse: the trend is
                        // a return-visit module, and a freshly-revealed path has no
                        // check-ins yet anyway. Included only when there is a real
                        // series to show — 0 points ⇒ omitted entirely (calm
                        // density; no fake/placeholder chart, honest invariant).
                        let trend = debugTrendSeries ?? session.myPathTrendSeries
                        if MyPathTrendLineModule.presentation(for: trend) != .hidden {
                            MyPathTrendLineModule(series: trend, animateDrawIn: debugTrendSeries == nil)
                                .id("trend")
                        }

                        // MARK: Module 4 — check-in card (plan §6·4)
                        //
                        // Contextual: renders only inside an open, unanswered
                        // milestone window (the card itself makes that call, and
                        // returns nothing otherwise — no placeholder). Active
                        // dashboard only; never part of the reveal beat.
                        MyPathCheckInCard(
                            session: session,
                            today: debugToday ?? Date(),
                            confidenceScale: confidenceScale
                        )
                        .id("checkin")
                    }

                    honestyFootnote

                    if let footer {
                        footer
                    }
                }
                .padding(.horizontal, PDS.Space.screenH)
                .padding(.top, PDS.Space.lg)
                .padding(.bottom, PDS.Space.xxxl)
            }
            .onAppear {
                guard let target = debugScrollTarget else { return }
                // A beat after mount so the ScrollView has laid out its content.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    withAnimation(.none) { proxy.scrollTo(target, anchor: .top) }
                }
            }
            } // ScrollViewReader

            if let onDone {
                VStack {
                    Button(action: onDone) { Text("Go to my path") }
                        .pdsButton(.primary)
                }
                .padding(.horizontal, PDS.Space.screenH)
                .padding(.vertical, PDS.Space.lg)
            }
        }
        .screenBackground()
        .navigationDestination(isPresented: $showingMatchDetail) {
            if let selectedMatch {
                MyPathAlternativeDetailView(match: selectedMatch)
            }
        }
        #if DEBUG
        .task { applyDebugDetailHookIfNeeded() }
        #endif
    }

    private func select(_ match: MyPathMatch) {
        selectedMatch = match
        showingMatchDetail = true
    }

    /// The confidence scale the check-in micro-interview reuses — pulled from the
    /// live question pool so it's literally the interview's `confidence_level`
    /// control, with a documented fallback when the pool is unavailable.
    private var confidenceScale: MyPathScaleConfig {
        session.myPathQuestionPool?.question(id: "confidence_level")?.scale
            ?? MyPathCheckInCard.defaultConfidenceScale
    }

    private var honestyFootnote: some View {
        Text("Pathivon is a structured, deterministic read — not advice and not a guarantee. It updates as your field's data and your own answers change.")
            .font(PDS.TypeScale.label)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: DEBUG — headless drill-down verification
    //
    // `xcrun simctl` can't drive a tap for screenshot verification, so this
    // second debug arg auto-presents the drill-down (preferring the top
    // alternative, falling back to the anchor) — the same push a real tap
    // triggers via `select(_:)`. DEBUG-only; never compiled into release.
    #if DEBUG
    private func applyDebugDetailHookIfNeeded() {
        guard ProcessInfo.processInfo.arguments.contains("-PathivonDebugMyPathDashboardDetail") else { return }
        select(read.alternatives.first ?? read.anchor)
    }
    #endif
}

// MARK: - Alternatives drill-down (plan §6·1 — absorbs old Compare's "show
// your work" job)
//
// Full rationale, tradeoffs, and citations for one path — the anchor itself or
// any ranked alternative. Same PDS styling as the dashboard; honest, conditional
// framing throughout (never a command).
struct MyPathAlternativeDetailView: View {
    let match: MyPathMatch

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PDS.Space.xl) {
                header
                meterSummaryCard
                rationaleSection
                if !match.tradeoffs.isEmpty {
                    tradeoffsSection
                }
                if !match.sources.isEmpty {
                    sourcesSection
                }
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, PDS.Space.lg)
            .padding(.bottom, PDS.Space.xxxl)
        }
        .screenBackground()
        .navigationTitle(match.label)
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: PDS.Space.xs) {
            Text("FULL READ")
                .font(PDS.TypeScale.label)
                .tracking(PDS.TypeScale.eyebrowTracking)
                .foregroundStyle(.secondary)
            Text(match.label)
                .font(PDS.TypeScale.screenTitle)
                .foregroundStyle(AppPalette.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Meter summary

    private var meterSummaryCard: some View {
        PDSCard {
            // S6-A: at accessibility text sizes a 240pt meter beside a wrapping
            // paragraph leaves the copy a few characters wide. Stack them
            // instead. `ViewThatFits` keeps the default side-by-side layout
            // exactly as shipped and only reflows when it truly doesn't fit.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: PDS.Space.lg) {
                    MyPathMatchMeter(percent: match.matchPercent, tier: match.tier)
                    meterSummaryCopy
                    Spacer(minLength: 0)
                }
                VStack(alignment: .leading, spacing: PDS.Space.lg) {
                    MyPathMatchMeter(percent: match.matchPercent, tier: match.tier)
                    meterSummaryCopy
                }
            }
        }
    }

    private var meterSummaryCopy: some View {
        VStack(alignment: .leading, spacing: PDS.Space.sm) {
            PDSStatusBadge(label: "\(match.tier.title) match", tone: badgeTone)
            Text("If you look closely at \(match.label), here's the full read behind the number — not a command, just the data.")
                .font(PDS.TypeScale.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var badgeTone: PDSStatusBadge.Tone {
        switch match.tier {
        case .strong: return .positive
        case .moderate: return .warning
        case .weak: return .negative
        }
    }

    // MARK: Rationale (full, not the dashboard's top-4 preview)

    private var rationaleSection: some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            Text("Why this read")
                .font(PDS.TypeScale.sectionTitle)
                .foregroundStyle(AppPalette.ink)
            if match.rationale.isEmpty {
                Text("No rationale lines were generated for this path.")
                    .font(PDS.TypeScale.callout)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(match.rationale.enumerated()), id: \.offset) { _, line in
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
            }
        }
    }

    // MARK: Tradeoffs

    private var tradeoffsSection: some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            Text("Tradeoffs")
                .font(PDS.TypeScale.sectionTitle)
                .foregroundStyle(AppPalette.ink)
            ForEach(Array(match.tradeoffs.enumerated()), id: \.offset) { _, line in
                HStack(alignment: .top, spacing: PDS.Space.sm) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(PDS.Semantic.warning)
                        .padding(.top, 2)
                    Text(line)
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: Sources — the full citation, fail-closed (never invented, plan §4)

    private var sourcesSection: some View {
        VStack(alignment: .leading, spacing: PDS.Space.md) {
            Text("Cited sources")
                .font(PDS.TypeScale.sectionTitle)
                .foregroundStyle(AppPalette.ink)
            VStack(alignment: .leading, spacing: PDS.Space.md) {
                ForEach(Array(match.sources.enumerated()), id: \.offset) { index, source in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(source.label)
                            .font(PDS.TypeScale.monoSmall)
                            .foregroundStyle(AppPalette.ink)
                        Text(source.vintage)
                            .font(PDS.TypeScale.label)
                            .foregroundStyle(.secondary)
                        if let caveat = source.caveat, !caveat.isEmpty {
                            Text(caveat)
                                .font(PDS.TypeScale.label)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if index != match.sources.count - 1 {
                        PDSDivider()
                    }
                }
            }
        }
    }
}
