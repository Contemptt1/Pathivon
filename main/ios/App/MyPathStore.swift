import Foundation

// MARK: - My Path local store + access seam (simulator remodel S3, plan §5, §7, §9)
//
// Local-first persistence for the guided interview and the committed My Path
// context. Every answer persists immediately (plan §5): killing the app
// mid-interview and reopening lands exactly where the user left off. Storage is
// on-device UserDefaults, namespaced per account (same posture as the
// onboarding first-run flags — a brand-new account never inherits another
// account's in-progress interview). Supabase is the eventual source of truth
// (plan §9), synced opportunistically and fail-closed (see MyPathSyncService).

/// The resumable in-progress interview state (plan §5, §9). Pure Codable so it
/// round-trips through UserDefaults (local) and, later, Supabase. Anchor fields
/// mirror the profile fields the engine reads; `interview` holds the scored
/// answers (goals/strengths/resilience/constraints). `askedQuestionIDs` is the
/// exact question sequence produced so far (base arc + any injected follow-ups),
/// so resume replays the same path deterministically.
struct MyPathInterviewSession: Codable, Equatable {
    var firstName: String
    var school: String
    var standing: String
    var startingPoint: AcademicStartingPoint?
    var currentMajor: String
    var alternateMajor: String
    var alternatePathType: AcademicPathType
    var additionalPaths: [String]
    var gradYear: String
    var interview: MyPathInterviewData
    /// The ordered question ids asked so far (the current question is the last).
    var askedQuestionIDs: [String]
    /// Index into `askedQuestionIDs` of the question currently on screen.
    var currentIndex: Int
    var startedAt: Date
    var updatedAt: Date

    init(
        firstName: String = "",
        school: String = "",
        standing: String = "",
        startingPoint: AcademicStartingPoint? = nil,
        currentMajor: String = "",
        alternateMajor: String = "",
        alternatePathType: AcademicPathType = .major,
        additionalPaths: [String] = [],
        gradYear: String = "",
        interview: MyPathInterviewData = .empty,
        askedQuestionIDs: [String] = [],
        currentIndex: Int = 0,
        startedAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.firstName = firstName
        self.school = school
        self.standing = standing
        self.startingPoint = startingPoint
        self.currentMajor = currentMajor
        self.alternateMajor = alternateMajor
        self.alternatePathType = alternatePathType
        self.additionalPaths = additionalPaths
        self.gradYear = gradYear
        self.interview = interview
        self.askedQuestionIDs = askedQuestionIDs
        self.currentIndex = currentIndex
        self.startedAt = startedAt
        self.updatedAt = updatedAt
    }

    /// Seed a session from the account's existing profile so the anchor phase
    /// pre-fills what we already know (the interview can still confirm/replace).
    static func seed(from profile: StudentProfile) -> MyPathInterviewSession {
        MyPathInterviewSession(
            firstName: profile.firstName.trimmingCharacters(in: .whitespacesAndNewlines),
            school: profile.school,
            standing: profile.standing,
            startingPoint: profile.academicStartingPoint,
            currentMajor: profile.currentMajorValue,
            alternateMajor: profile.alternateMajor,
            alternatePathType: profile.alternatePathType,
            additionalPaths: profile.additionalPaths,
            gradYear: profile.graduationYear,
            interview: .empty
        )
    }

    /// The resolved anchor label for scoring: the current major where one
    /// exists, else the alternate, else empty (general fallback downstream).
    var anchorLabel: String {
        let major = currentMajor.trimmingCharacters(in: .whitespacesAndNewlines)
        if !major.isEmpty { return major }
        return alternateMajor.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// On-device, per-account persistence for My Path (plan §9 "local layer").
/// Keys are namespaced by the authenticated user id, mirroring
/// `AppSession.arrivalFlagKey`. Fail-quiet: a decode failure returns nil rather
/// than throwing, so a corrupt cache degrades to "start fresh", never a crash.
final class MyPathLocalStore {
    private let defaults: UserDefaults

    private enum Keys {
        static let context = "pathivon.myPath.context"
        static let session = "pathivon.myPath.session"
        static let checkIns = "pathivon.myPath.checkins"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private func scoped(_ base: String, for userID: UUID?) -> String {
        guard let userID else { return base }
        return "\(base).\(userID.uuidString)"
    }

    // MARK: Committed context

    func loadContext(for userID: UUID?) -> MyPathContext? {
        guard let data = defaults.data(forKey: scoped(Keys.context, for: userID)),
              let context = try? JSONDecoder().decode(MyPathContext.self, from: data) else {
            return nil
        }
        return context
    }

    func saveContext(_ context: MyPathContext, for userID: UUID?) {
        guard let data = try? JSONEncoder().encode(context) else { return }
        defaults.set(data, forKey: scoped(Keys.context, for: userID))
    }

    func clearContext(for userID: UUID?) {
        defaults.removeObject(forKey: scoped(Keys.context, for: userID))
    }

    // MARK: In-progress interview session

    func loadSession(for userID: UUID?) -> MyPathInterviewSession? {
        guard let data = defaults.data(forKey: scoped(Keys.session, for: userID)),
              let session = try? JSONDecoder().decode(MyPathInterviewSession.self, from: data) else {
            return nil
        }
        return session
    }

    func saveSession(_ session: MyPathInterviewSession, for userID: UUID?) {
        guard let data = try? JSONEncoder().encode(session) else { return }
        defaults.set(data, forKey: scoped(Keys.session, for: userID))
    }

    func clearSession(for userID: UUID?) {
        defaults.removeObject(forKey: scoped(Keys.session, for: userID))
    }

    // MARK: Milestone check-in history (plan §8 — the trend source)

    /// The account's full check-in log, oldest first as stored. Fail-quiet:
    /// a decode failure returns an empty history (start fresh), never a crash.
    func loadCheckIns(for userID: UUID?) -> [MyPathCheckIn] {
        guard let data = defaults.data(forKey: scoped(Keys.checkIns, for: userID)),
              let list = try? JSONDecoder().decode([MyPathCheckIn].self, from: data) else {
            return []
        }
        return list
    }

    /// APPEND-ONLY (plan §8, honest-psychology invariant): a new check-in is
    /// added to the end; existing entries are NEVER overwritten or removed. The
    /// per-window trend projection (`MyPathCheckIn.trendSeries`) collapses to
    /// newest-wins per window at read time, so re-checking-in inside one window
    /// never destroys another window's history.
    func appendCheckIn(_ checkIn: MyPathCheckIn, for userID: UUID?) {
        var list = loadCheckIns(for: userID)
        list.append(checkIn)
        guard let data = try? JSONEncoder().encode(list) else { return }
        defaults.set(data, forKey: scoped(Keys.checkIns, for: userID))
    }

    /// Drop the whole check-in log for an account (account deletion / reset).
    func clearCheckIns(for userID: UUID?) {
        defaults.removeObject(forKey: scoped(Keys.checkIns, for: userID))
    }
}

// MARK: - Entry gating seam (plan §7, S5-A)

/// The single decision point for whether a user may start / hold a My Path
/// interview. Honest-by-construction, mirroring `PlusGate.limitsActive`
/// (App/SubscriptionService.swift) exactly: **the gate only turns real when
/// purchases do.** `gateActive` defaults to `PaywallConfig.purchasesEnabled`
/// (currently `false`), so `isInterviewEntryEnabled` stays open for every
/// account today — the app must not lock a door nobody has a way to unlock,
/// so none is raised. Deliberately flipping the gate on ahead of purchases
/// (teaser rehearsal aside) is a founder decision, never a code default; this
/// file does not do it on its own.
///
/// Once `gateActive` is true, access is fail-closed: `plusEntitlement ||
/// simAccessFlag` (Ops-granted `sim_access`: `StudentProfile.simAccess`,
/// read-only — see `SupabaseProfileService`; Plus entitlement:
/// `SubscriptionService.shared.hasPlus`) — see `MyPathRootView`'s two call
/// sites, unchanged since S4. Everything that gates interview entry must
/// route through here so the gate stays a single seam.
enum MyPathAccess {
    /// True when the My Path entry gate actually enforces. Mirrors
    /// `PlusGate.limitsActive`'s discipline exactly: real only when purchases
    /// are (`PaywallConfig.purchasesEnabled`).
    static var gateActive: Bool {
        #if DEBUG
        // Teaser-rehearsal hook for S5-B screenshots (never ships: DEBUG-only,
        // same convention as `-PathivonDebugSimulatePlusLimits`). Forces the
        // gate on WITHOUT flipping `PaywallConfig.purchasesEnabled` and
        // without mutating any real account state.
        if ProcessInfo.processInfo.arguments.contains("-PathivonDebugMyPathTeaser") {
            return true
        }
        #endif
        return PaywallConfig.purchasesEnabled
    }

    /// The resolved access state for a My Path entry decision. `.teaser` is
    /// the branch S5-B's sample-overlay screen will render against; with
    /// `gateActive` false today this always resolves `.granted` for everyone.
    enum AccessState: Equatable {
        case granted
        case teaser
    }

    static func accessState(plusEntitlement: Bool, simAccessFlag: Bool) -> AccessState {
        isInterviewEntryEnabled(plusEntitlement: plusEntitlement, simAccessFlag: simAccessFlag)
            ? .granted
            : .teaser
    }

    /// Whether interview entry is currently enabled.
    ///
    /// - Gate inactive (today's default): always `true`, identical to
    ///   pre-S5 behavior, regardless of the entitlement/grant inputs.
    /// - Gate active: fail-closed `plusEntitlement || simAccessFlag`.
    ///
    /// `gateActiveOverride` exists only for tests — it lets a test force the
    /// active branch deterministically without flipping the real default
    /// (`PaywallConfig.purchasesEnabled`) or depending on process arguments.
    /// Production call sites never pass it and get the real `gateActive`.
    /// Do not inline this check anywhere — keep the seam single.
    static func isInterviewEntryEnabled(
        plusEntitlement: Bool = false,
        simAccessFlag: Bool = false,
        gateActiveOverride: Bool? = nil
    ) -> Bool {
        guard gateActiveOverride ?? gateActive else { return true }
        #if DEBUG
        // The teaser-rehearsal hook simulates a non-granted user: even a real
        // Plus/sim_access test account renders the no-access branch, so S5-B
        // can be screenshotted without needing a genuinely ungranted account.
        if gateActiveOverride == nil, ProcessInfo.processInfo.arguments.contains("-PathivonDebugMyPathTeaser") {
            return false
        }
        #endif
        return plusEntitlement || simAccessFlag
    }
}
