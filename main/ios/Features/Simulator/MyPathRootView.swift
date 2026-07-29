import SwiftUI

// MARK: - My Path root (simulator remodel S3) — the Simulator tab surface
//
// Routes the Simulator tab by My Path lifecycle (plan §3): `empty` → the honest
// entry point; `interviewing` → resume where you left off; `active` → the
// persistent read (S4 grows the full dashboard around this minimal card). Hosts
// the guided interview as a full-screen cover and the DEBUG screenshot hooks.

struct MyPathRootView: View {
    @ObservedObject var session: AppSession
    var topContentInset: CGFloat = 56

    @State private var interviewViewModel: MyPathInterviewViewModel?
    @State private var isPresentingInterview = false
    @State private var didApplyDebugHooks = false
    /// DEBUG screenshot hooks render the interview INLINE (not via the cover),
    /// so headless captures don't race the cover's presentation animation.
    @State private var debugInterviewViewModel: MyPathInterviewViewModel?
    /// `-PathivonDebugMyPathDashboard`: renders the active dashboard inline with
    /// a seeded strong read (reused `MyPathDebugFixtures`), for headless
    /// screenshots of the S4-B dashboard without a real account/interview run.
    @State private var debugDashboardRead: MyPathRead?
    @State private var debugDashboardFirstName = ""
    /// `-PathivonDebugMyPathCheckIn`: a date forced inside a milestone window so
    /// the check-in card (module 4) surfaces for headless screenshots.
    @State private var debugCheckInToday: Date?
    /// `-PathivonDebugMyPathTrend`: a seeded trend series (module 3) so the line
    /// renders — injected here, never written to the real check-in store.
    @State private var debugTrendSeries: [MyPathCheckIn]?
    /// `-PathivonDebugMyPathCheckInInterview`: renders the micro-interview inline
    /// (mid-flow) for screenshots; submit/cancel are inert (no account mutation).
    @State private var debugCheckInInterview = false
    /// DEBUG screenshot aid: scrolls the dashboard to a below-the-fold module
    /// ("trend" / "checkin") so it lands in the capture.
    @State private var debugScrollTarget: String?

    var body: some View {
        Group {
            if let debugVM = debugInterviewViewModel {
                // DEBUG-inline rendering only: the real interview presents as a
                // fullScreenCover with no shell chrome, so it never needs this
                // inset. This branch renders under StudentShellTopBar for
                // headless screenshots, so it needs the same top inset other
                // tab states get.
                MyPathInterviewView(viewModel: debugVM, session: session)
                    .padding(.top, topContentInset)
            } else if debugCheckInInterview {
                MyPathCheckInInterviewView(
                    window: MyPathMilestoneCalendar().openWindow(on: MyPathDebugFixtures.openMilestoneWindowDate)
                        ?? MyPathMilestoneWindow(
                            kind: .semesterStart,
                            windowID: "semester-start-fall-2026",
                            displayName: "Start of semester",
                            start: MyPathDebugFixtures.openMilestoneWindowDate,
                            end: MyPathDebugFixtures.openMilestoneWindowDate
                        ),
                    confidenceScale: session.myPathQuestionPool?.question(id: "confidence_level")?.scale
                        ?? MyPathCheckInCard.defaultConfidenceScale,
                    onSubmit: { _ in },   // DEBUG: never mutate real account state
                    onCancel: {},
                    debugStartStep: 1,     // land on the "biggest concern" step, mid-flow
                    debugConfidence: 75
                )
                .padding(.top, topContentInset)
            } else if let debugRead = debugDashboardRead {
                MyPathDashboardView(
                    session: session,
                    read: debugRead,
                    firstName: debugDashboardFirstName,
                    anchorType: .major,
                    isReveal: false,
                    debugToday: debugCheckInToday,
                    debugTrendSeries: debugTrendSeries,
                    debugScrollTarget: debugScrollTarget
                )
                .padding(.top, topContentInset)
            } else {
                content
            }
        }
        .fullScreenCover(isPresented: $isPresentingInterview, onDismiss: { interviewViewModel = nil }) {
            if let viewModel = interviewViewModel {
                MyPathInterviewView(
                    viewModel: viewModel,
                    session: session,
                    onFinished: { isPresentingInterview = false }
                )
            }
        }
        .onAppear(perform: applyDebugHooksIfNeeded)
    }

    @ViewBuilder private var content: some View {
        switch session.myPath.lifecycleState {
        case .active:
            // Deliberately NOT access-branched. The S5 gate is on interview
            // ENTRY (plan §7·b); a read the user already built stays theirs. We
            // never replace someone's own committed read with a sample.
            if let read = session.currentMyPathRead() {
                MyPathDashboardView(
                    session: session,
                    read: read,
                    firstName: session.profile.firstName,
                    anchorType: session.myPath.anchor?.type ?? .major,
                    isReveal: false
                )
                .padding(.top, topContentInset)
            } else {
                // Anchor missing/unreadable — fail closed to the entry point.
                emptyEntry
            }
        case .interviewing:
            // Same access branch as `.empty`: without access the resume CTA
            // would be inert (`startOrResumeInterview` fail-closes), and a dead
            // button is exactly the fake-lock feel §7·a rules out. Show the
            // sample teaser instead.
            if MyPathAccess.accessState(
                plusEntitlement: SubscriptionService.shared.hasPlus,
                simAccessFlag: session.profile.simAccess
            ) == .teaser {
                MyPathTeaserView(session: session, topContentInset: topContentInset)
            } else {
                MyPathEmptyStateView(
                    topContentInset: topContentInset,
                    onStart: startOrResumeInterview,
                    isResuming: session.hasResumableMyPathInterview
                )
            }
        case .rebuilding:
            MyPathComputingView(message: "Rebuilding your path…")
                .padding(.top, topContentInset)
        case .empty:
            emptyEntry
        }
    }

    /// The entry surface for an account with no committed path. With access,
    /// the honest empty state + "Get started". WITHOUT access, the S5-B sample
    /// teaser (plan §7·a) — a fully worked read for a labelled fictional
    /// student, never a locked or blurred version of the user's own.
    ///
    /// `MyPathAccess.gateActive` is false today (it mirrors
    /// `PaywallConfig.purchasesEnabled`), so `accessState` resolves `.granted`
    /// for every real account and this branch is reachable only through the
    /// DEBUG `-PathivonDebugMyPathTeaser` rehearsal hook. No real user loses
    /// entry to anything because of this slice.
    @ViewBuilder private var emptyEntry: some View {
        switch MyPathAccess.accessState(
            plusEntitlement: SubscriptionService.shared.hasPlus,
            simAccessFlag: session.profile.simAccess
        ) {
        case .granted:
            MyPathEmptyStateView(
                topContentInset: topContentInset,
                onStart: { startOrResumeInterview() }
            )
        case .teaser:
            MyPathTeaserView(session: session, topContentInset: topContentInset)
        }
    }

    // MARK: Entry

    private func startOrResumeInterview() {
        guard MyPathAccess.isInterviewEntryEnabled(
            plusEntitlement: SubscriptionService.shared.hasPlus,
            simAccessFlag: session.profile.simAccess
        ) else { return }
        interviewViewModel = session.makeMyPathInterviewViewModel()
        isPresentingInterview = interviewViewModel != nil
    }

    // MARK: DEBUG screenshot hooks

    private func applyDebugHooksIfNeeded() {
        #if DEBUG
        guard !didApplyDebugHooks else { return }
        didApplyDebugHooks = true
        let args = ProcessInfo.processInfo.arguments
        guard let pool = session.myPathQuestionPool else { return }

        func present(_ configure: (MyPathInterviewViewModel) -> Void, session filled: MyPathInterviewSession, stage: MyPathInterviewViewModel.Stage) {
            let vm = MyPathInterviewViewModel(
                pool: pool,
                engine: session.myPathEngine,
                insights: session.explorePathInsights,
                baseProfile: session.profile,
                existingSession: filled,
                appSession: nil,      // DEBUG: never mutate real account state
                startAt: stage
            )
            vm.computeBeatEnabled = false
            configure(vm)
            debugInterviewViewModel = vm
        }

        if args.contains("-PathivonDebugMyPathDashboard") {
            // Active dashboard, inline, seeded strong — headless screenshots of
            // the S4-B container + Module 1 without a real interview run.
            // `-PathivonDebugMyPathDashboardDetail` (checked inside
            // `MyPathDashboardView` itself) additionally auto-presents the
            // alternatives drill-down, since `xcrun simctl` can't drive a tap.
            let fixtureSession = MyPathDebugFixtures.filledSession(strong: true)
            let planner = MyPathInterviewPlanner(pool: pool, engine: session.myPathEngine, insights: session.explorePathInsights)
            debugDashboardRead = planner.read(base: .debugAutoLoginStudent, session: fixtureSession)
            debugDashboardFirstName = fixtureSession.firstName
        } else if args.contains("-PathivonDebugMyPathFieldPulseEmpty") {
            // Same active-dashboard fixture as -PathivonDebugMyPathDashboard
            // (module 2, plan §6·2), but with the anchor's resolved cluster
            // cleared — the real code path an undecided/unmapped major hits
            // (`MajorTaxonomy.cluster` fails closed to `nil`), which
            // `MyPathFieldPulseModule` also treats as its honest empty state
            // ("A quiet week in your field"). Screenshotting the empty state
            // this way exercises the real nil-cluster branch rather than a
            // mocked flag, since the seed market-update tags currently
            // overlap every cluster's `contentTags` (no natural zero-match
            // fixture exists yet).
            let fixtureSession = MyPathDebugFixtures.filledSession(strong: true)
            let planner = MyPathInterviewPlanner(pool: pool, engine: session.myPathEngine, insights: session.explorePathInsights)
            let read = planner.read(base: .debugAutoLoginStudent, session: fixtureSession)
            debugDashboardRead = MyPathDebugFixtures.withoutCluster(read)
            debugDashboardFirstName = fixtureSession.firstName
        } else if args.contains("-PathivonDebugMyPathCheckIn") {
            // Active dashboard (module 4, plan §6·4) with "today" forced inside a
            // real milestone window so the check-in card surfaces. The card's own
            // `hasCheckedIn` gate reads the (empty, for a debug account) store, so
            // this exercises the real visibility predicate — no mocked flag. The
            // micro-interview is reachable from the rendered card; a real submit
            // would append via `applyCheckIn`, but headless screenshots stop at
            // the card, so no real history is written.
            let fixtureSession = MyPathDebugFixtures.filledSession(strong: true)
            let planner = MyPathInterviewPlanner(pool: pool, engine: session.myPathEngine, insights: session.explorePathInsights)
            debugDashboardRead = planner.read(base: .debugAutoLoginStudent, session: fixtureSession)
            debugDashboardFirstName = fixtureSession.firstName
            debugCheckInToday = MyPathDebugFixtures.openMilestoneWindowDate
            debugScrollTarget = "checkin"
        } else if args.contains("-PathivonDebugMyPathTrend") {
            // Active dashboard (module 3, plan §6·3) with a seeded 4-point trend
            // series injected via `debugTrendSeries` (NOT written to the real
            // check-in store), so the hand-drawn line renders for screenshots.
            let fixtureSession = MyPathDebugFixtures.filledSession(strong: true)
            let planner = MyPathInterviewPlanner(pool: pool, engine: session.myPathEngine, insights: session.explorePathInsights)
            debugDashboardRead = planner.read(base: .debugAutoLoginStudent, session: fixtureSession)
            debugDashboardFirstName = fixtureSession.firstName
            debugTrendSeries = MyPathDebugFixtures.seededTrendSeries()
            debugScrollTarget = "trend"
        } else if args.contains("-PathivonDebugMyPathTrendSingle") {
            // One-point trend → the honest sub-2-points state (no chart).
            let fixtureSession = MyPathDebugFixtures.filledSession(strong: true)
            let planner = MyPathInterviewPlanner(pool: pool, engine: session.myPathEngine, insights: session.explorePathInsights)
            debugDashboardRead = planner.read(base: .debugAutoLoginStudent, session: fixtureSession)
            debugDashboardFirstName = fixtureSession.firstName
            debugTrendSeries = Array(MyPathDebugFixtures.seededTrendSeries().prefix(1))
            debugScrollTarget = "trend"
        } else if args.contains("-PathivonDebugMyPathCheckInInterview") {
            debugCheckInInterview = true
        } else if args.contains("-PathivonDebugMyPathReveal") {
            present({ $0.debugForceReveal() }, session: MyPathDebugFixtures.filledSession(strong: true), stage: .question)
        } else if args.contains("-PathivonDebugMyPathRevealWeak") {
            present({ $0.debugForceReveal() }, session: MyPathDebugFixtures.filledSession(strong: false), stage: .question)
        } else if args.contains("-PathivonDebugMyPathSummary") {
            present({ _ in }, session: MyPathDebugFixtures.filledSession(strong: true), stage: .summary)
        } else if args.contains("-PathivonDebugMyPathFilled") {
            present({ _ in }, session: MyPathDebugFixtures.filledSession(strong: true), stage: .question)
        } else if args.contains("-PathivonDebugMyPathFollowUp") {
            // Land on the first injected follow-up (advance past the base arc).
            present({ $0.advance() }, session: MyPathDebugFixtures.filledSession(strong: false), stage: .question)
        } else if let stepID = debugStepID(from: args) {
            present({ _ in }, session: MyPathDebugFixtures.session(upToStep: stepID, pool: pool), stage: .question)
        } else if args.contains("-PathivonDebugMyPathInterview") {
            let vm = MyPathInterviewViewModel(
                pool: pool, engine: session.myPathEngine, insights: session.explorePathInsights,
                baseProfile: session.profile, existingSession: nil, appSession: nil, startAt: .disclosure
            )
            vm.computeBeatEnabled = false
            debugInterviewViewModel = vm
        }
        #endif
    }

    #if DEBUG
    private func debugStepID(from args: [String]) -> String? {
        guard let index = args.firstIndex(of: "-PathivonDebugMyPathStep"), index + 1 < args.count else { return nil }
        return args[index + 1]
    }
    #endif
}

#if DEBUG
/// DEBUG-only fixtures for headless screenshots of every interview step. Never
/// compiled into release builds; never touches real account state.
enum MyPathDebugFixtures {
    static func baseSession() -> MyPathInterviewSession {
        MyPathInterviewSession(
            firstName: "Avery",
            school: "University of Iowa",
            standing: "Sophomore",
            startingPoint: .switchingMajor,
            currentMajor: "Finance",
            alternateMajor: "Computer Science",
            alternatePathType: .major,
            additionalPaths: [],
            gradYear: "2028"
        )
    }

    static func filledSession(strong: Bool) -> MyPathInterviewSession {
        var s = baseSession()
        s.interview = MyPathInterviewData(
            confidence: strong ? 75 : 40,
            reasonSelections: strong ? ["The pay and long-term earnings", "It feels stable and in demand"] : ["Family or people I trust encouraged it"],
            customReason: nil,
            goalSelections: strong ? [.findBestFit, .maximizeSalary] : [.findBestFit],
            primaryGoal: .findBestFit,
            strengthSelections: strong
                ? [.quantitativeReasoning, .analyticalProblemSolving, .communication, .leadershipInfluence, .organizationExecution]
                : [.physicalPractical, .creativeExpression, .interpersonalEmpathy],
            resilienceSelections: strong
                ? [.soundJudgment, .clearCommunication, .adaptability]
                : [.composureUnderPressure],
            constraints: MyPathConstraints(
                costSensitivity: .medium,
                willingToRelocate: strong ? .yes : .no,
                timeConstrained: false,
                worksWhileStudying: false
            )
        )
        // Mark the full base arc (+ nothing else) as asked so the flow is "done".
        s.askedQuestionIDs = ["anchor_first_name", "anchor_school", "anchor_standing",
                              "anchor_starting_point", "anchor_current_major", "anchor_alternative",
                              "confidence_level", "confidence_reason", "goals_select",
                              "strengths_select", "constraints_cost", "constraints_relocation",
                              "constraints_time_work", "resilience_select"]
        s.currentIndex = s.askedQuestionIDs.count - 1
        return s
    }

    /// A Gregorian date inside the semester-start window (never dropped by the
    /// graduation/standing refinement), so the check-in card is forced open for
    /// screenshots regardless of the debug account's standing/grad year.
    static let openMilestoneWindowDate: Date = {
        var comps = DateComponents()
        comps.year = 2026; comps.month = 9; comps.day = 1; comps.hour = 12
        return Calendar(identifier: .gregorian).date(from: comps) ?? .now
    }()

    /// A seeded 4-point trend series (one per window, rising confidence) for the
    /// trend-line screenshot. Already one-point-per-window and chronological, so
    /// it maps straight onto the module's series contract.
    static func seededTrendSeries() -> [MyPathCheckIn] {
        let cal = Calendar(identifier: .gregorian)
        func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
            var c = DateComponents(); c.year = y; c.month = m; c.day = d; c.hour = 12
            return cal.date(from: c) ?? .now
        }
        return [
            MyPathCheckIn(windowID: "semester-start-fall-2025", takenAt: date(2025, 9, 1), confidence: 45, concern: .rightFit, change: .nothingMajor),
            MyPathCheckIn(windowID: "registration-fall-2025", takenAt: date(2025, 11, 1), confidence: 55, concern: .workload, change: .gradesOrPerformance),
            MyPathCheckIn(windowID: "registration-spring-2026", takenAt: date(2026, 4, 1), confidence: 68, concern: .competition, change: .advisorOrMentorInput),
            MyPathCheckIn(windowID: "summer-midpoint-2026", takenAt: date(2026, 7, 10), confidence: 82, concern: .noneRightNow, change: nil)
        ]
    }

    /// A session paused at a specific base question (for step screenshots).
    static func session(upToStep stepID: String, pool: MyPathQuestionPool) -> MyPathInterviewSession {
        var s = filledSession(strong: true)
        let base = MyPathInterviewPlanner(pool: pool, engine: PathScenarioEngine(), insights: [])
            .baseSequence(for: s)
        let ids = base.map(\.id)
        if let idx = ids.firstIndex(of: stepID) {
            s.askedQuestionIDs = Array(ids.prefix(idx + 1))
            s.currentIndex = idx
        }
        return s
    }

    /// Rebuilds `read` with its anchor's resolved cluster cleared, leaving
    /// every other computed field untouched. Used only to screenshot the
    /// field pulse module's honest empty state (plan §6·2) over the real
    /// nil-cluster branch (`MyPathFieldPulseModule.relevantUpdates`),
    /// standing in for an undecided/unmapped-major account.
    static func withoutCluster(_ read: MyPathRead) -> MyPathRead {
        let anchor = read.anchor
        let clusterlessAnchor = MyPathMatch(
            id: anchor.id,
            label: anchor.label,
            type: anchor.type,
            cluster: nil,
            dimensions: anchor.dimensions,
            weights: anchor.weights,
            matchPercent: anchor.matchPercent,
            tier: anchor.tier,
            rationale: anchor.rationale,
            tradeoffs: anchor.tradeoffs,
            sources: anchor.sources
        )
        return MyPathRead(
            anchor: clusterlessAnchor,
            alternatives: read.alternatives,
            strongMatchFound: read.strongMatchFound,
            widened: read.widened
        )
    }
}
#endif
