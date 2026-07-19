import Combine
import Foundation
import OSLog
import Security
import Supabase

private let authFlowLogger = Logger(subsystem: "com.projectgrad.pathivon", category: "AuthFlow")

@MainActor
final class AppSession: ObservableObject {
    enum AuthRequestKind: Equatable {
        case studentLogin
        case studentSignUp
        case nonStudentLogin
        case nonStudentClaim
    }

    enum MajorCoverageState {
        case idle
        case loading
        case officialOverride
        case schoolSpecificPrograms
        case nationalFallback
        case generalFallback
        case unavailable
    }

    private enum StorageKeys {
        static let session = "pathivon.session"
        static let exploreTopics = "pathivon.exploreTopics"
        // Onboarding remodel (P3/P4): device-local first-run flags + the
        // explicit cold-start feed-interest seed. No schema work — same posture
        // as the explore-topic preferences above.
        static let firstRunTourSeen = "pathivon.firstRunTourSeen"
        static let feedOptimizationSeen = "pathivon.feedOptimizationSeen"
        static let feedInterestSeed = "pathivon.feedInterestSeed"
    }

    /// Founder-set page sizes (2026-07-06): content loads in small pages and
    /// stays in memory for the session only — nothing is persisted to disk,
    /// so a full app close restarts the load cycle.
    enum ContentPageSize {
        /// Posts per feed page (spec: 6–8 at a time).
        static let posts = 8
        /// Accounts per follows/followers page.
        static let follows = 20
        /// Comments and reposts ride with posts.
        static let postActivity = 8
    }

    private let defaults: UserDefaults
    private let authService: AuthServicing
    private let profileService: ProfileServicing
    private let lookupService: LookupServicing
    private let contentService: ContentServicing
    private let officialProgramsService: OfficialProgramsServicing
    // Datacenter "show your work" citations. Fail-closed: empty unless the
    // bridge artifact exists, passes every gate, and is founder-approved.
    private let occupationInsights = OccupationInsightService.loadInsights().insights
    /// Read-only view of the gated insights for Explore "Paths" (D10).
    var explorePathInsights: [OccupationInsight] { occupationInsights }
    /// Simulator remodel (S3): shared deterministic engine + My Path local store
    /// + fail-closed Supabase sync + the versioned question pool (loaded once).
    let myPathEngine = PathScenarioEngine()
    private let myPathStore: MyPathLocalStore
    /// Generic academic milestone calendar (S4, plan §8). Stateless; callers
    /// inject "today" at the edge so all window logic stays deterministic.
    private let milestoneCalendar = MyPathMilestoneCalendar()
    private var myPathSync: MyPathSyncing = DemoMyPathSyncService()
    private lazy var cachedMyPathPool: MyPathQuestionPool? = try? MyPathQuestionPool.load()
    var myPathQuestionPool: MyPathQuestionPool? { cachedMyPathPool }
    private let supabaseProjectHost: String?
    private let supabaseAuthBaseURL: URL?
    private let supabaseAnonKey: String?
    private var authenticatedUserID: UUID?
    private var defaultMajorOptions = OnboardingOptions.majors
    private var schoolSpecificMajorCache: [String: [String]] = [:]
    private var schoolSpecificPathCache: [String: [AcademicPathOption]] = [:]
    private var schoolSpecificMajorCoverageCache: [String: MajorCoverageState] = [:]
    private let dashboardFeedPageSize = ContentPageSize.posts
    private let deviceIdentityStore = DeviceGuestIdentityStore()
    private var oldestLoadedDashboardPostDate: Date?
    private var newestLoadedDashboardPostDate: Date?
    private var activeAuthTask: Task<Void, Never>?
    private var activeAuthTimeoutTimer: Timer?
    private var activeStudentLoginTask: URLSessionDataTask?
    private var activeStudentLoginURLSession: URLSession?
    private var activeStudentLoginAttemptID: UUID?
    private var activeStudentLoginWatchdogTimer: Timer?
    private let debugSessionID = String(UUID().uuidString.prefix(8))
    private let authDebugBuildMarker = "AUTH-SIMPLE-0602-1"
    private var authDebugStartUptime: TimeInterval?

    @Published var isAuthenticated = false
    @Published var isOnboarded = false
    @Published var profile = StudentProfile.sample
    @Published private(set) var accountModeration = AccountModerationPolicy.unrestricted
    /// Simulator remodel (S3): the account's active My Path context. `empty`
    /// until the interview commits an `active` read. Drives the Simulator tab.
    @Published var myPath: MyPathContext = .empty

    /// Onboarding remodel (P1) — the routing gate. A base account (username +
    /// birthday) is all that is required to reach the feed; `isOnboarded` (the
    /// heavy Path Finder profile) no longer routes the student home. See plan §3.
    var hasCompletedBaseAccount: Bool {
        profile.hasCompletedBaseAccount
    }
    @Published var authErrorMessage: String?
    @Published var syncStatusMessage: String?
    @Published var schoolOptions = OnboardingOptions.schools
    @Published var majorOptions = OnboardingOptions.majors
    @Published var pathOptions = OnboardingOptions.pathOptions
    @Published var majorCoverageState: MajorCoverageState = .idle
    @Published var isPersistingProfile = false
    @Published var isResolvingRoute = false
    @Published var isBootstrappingSession = true
    /// Founder fix (2026-07-12): a cold launch with a cached authenticated
    /// session must open straight to the main page — no "Restoring your
    /// session" spinner, no welcome/intro replay. Read synchronously from the
    /// persisted snapshot before any network call; cleared on sign-out.
    @Published private(set) var hadPersistedAuthenticatedSession = false
    /// True only when an account was created interactively this session
    /// (sign-up, not log-in or cold-launch restore). The arrival ceremony
    /// (checkmark → spinner → "Welcome" → intro) keys off this — it plays
    /// once, after account creation, never on relaunch.
    @Published private(set) var didCreateAccountThisSession = false
    @Published var activeAuthRequest: AuthRequestKind?
    @Published var authDebugLastCheckpoint = "idle"
    @Published var authDebugServiceCheckpoint = "idle"
    @Published var authDebugResolvedScreen = "login"
    // D12 — email OTP verification (sign-up only, non-blocking; see AppSession+EmailVerification).
    @Published var isPresentingEmailVerification = false
    @Published var isSendingEmailVerificationCode = false
    @Published var isVerifyingEmailVerificationCode = false
    @Published var emailVerificationErrorMessage: String?
    @Published var emailVerificationResendAvailableAt: Date?
    @Published var dashboardCreators: [DashboardCreatorProfile] = DashboardContentStudio.seededCreators
    @Published var dashboardPosts: [DashboardContentPost] = DashboardContentStudio.seededPosts
    @Published var isLoadingDashboardFeed = false
    @Published var isLoadingMoreDashboardFeed = false
    @Published var isRefreshingDashboardFeed = false
    @Published var hasLoadedDashboardFeed = false
    @Published var canLoadMoreDashboardFeed = true
    @Published var followedCreatorIDs: Set<String> = []
    @Published var followedStudentIDs: Set<String> = []
    @Published var savedMarketUpdateIDs: Set<String> = []
    @Published var savedCreatorPostIDs: Set<String> = []
    @Published var blockedCreatorIDs: Set<String> = []
    @Published var blockedPostIDs: Set<String> = []
    @Published var creatorFollowerCounts: [String: Int] = [:]
    @Published var studentFollowerCounts: [String: Int] = [:]
    @Published var userFollowingCounts: [String: Int] = [:]
    @Published var commentCountsByPostID: [String: Int] = [:]
    @Published var commentsByPostID: [String: [PostComment]] = [:]
    @Published var likeCountsByPostID: [String: Int] = [:]
    @Published var dislikeCountsByPostID: [String: Int] = [:]
    @Published var currentUserReactionsByPostID: [String: PostReactionType] = [:]
    @Published var repostCountsByPostID: [String: Int] = [:]
    @Published var currentUserRepostedPostIDs: Set<String> = []
    @Published var contentInteractions: [UserContentInteraction] = []
    @Published var creatorApplication: CreatorApplicationSummary?
    @Published var adminStatus: AdminStatus?
    @Published var pendingCreatorPosts: [AdminPendingCreatorPost] = []
    @Published var contentReports: [AdminContentReport] = []
    @Published var creatorAccessRequests: [AdminCreatorAccessRequest] = []
    @Published var isSubmittingCreatorApplication = false
    @Published var isSubmittingCreatorAccessRequest = false
    @Published var isSubmittingCreatorPost = false
    @Published var isPersistingCreatorProfile = false
    @Published private(set) var guestDeviceID: UUID?

    var isCreatorSession: Bool {
        creatorApplication?.isVerifiedCreator == true
    }

    var isAdminSession: Bool {
        adminStatus != nil
    }

    var canModerateReports: Bool {
        adminStatus?.canModerateReports == true
    }

    var canReviewCreators: Bool {
        adminStatus?.canReviewCreators == true
    }

    var canPublishCreatorPosts: Bool {
        adminStatus?.canPublishPosts == true
    }

    var isAccountRestricted: Bool {
        accountModeration.isAccountRestricted()
    }

    var isPostingRestricted: Bool {
        accountModeration.isPostingRestricted()
    }

    var creatorProfileNeedsSetup: Bool {
        guard let creatorApplication else {
            return false
        }

        return !creatorApplication.hasCompletedProfileSetup ||
            creatorApplication.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            creatorApplication.roleTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            creatorApplication.organization.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            creatorApplication.applicationBio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var followingCreatorCount: Int {
        followedCreatorIDs.count
    }

    var followingCount: Int {
        followedCreatorIDs.count + followedStudentIDs.count
    }

    var currentAuthUserID: UUID? {
        authenticatedUserID
    }

    var savedContentCount: Int {
        savedMarketUpdateIDs.count + savedCreatorPostIDs.count
    }

    private var lastOpenInteractionAtByPostID: [String: Date] = [:]

    var isPerformingStudentLogin: Bool {
        activeAuthRequest == .studentLogin
    }

    var isPerformingStudentSignUp: Bool {
        activeAuthRequest == .studentSignUp
    }

    var isPerformingNonStudentLogin: Bool {
        activeAuthRequest == .nonStudentLogin
    }

    var isPerformingNonStudentClaim: Bool {
        activeAuthRequest == .nonStudentClaim
    }

    var authDebugSessionID: String {
        debugSessionID
    }

    var authDebugSummary: String {
        let request = activeAuthRequest.map { "\($0)" } ?? "nil"
        let authUser = authenticatedUserID?.uuidString.prefix(8) ?? "nil"
        return """
        build=\(authDebugBuildMarker)
        session=\(debugSessionID) request=\(request) auth=\(isAuthenticated)
        route=\(isResolvingRoute) onboarded=\(isOnboarded) user=\(authUser)
        screen=\(authDebugResolvedScreen)
        checkpoint=\(authDebugLastCheckpoint)
        service=\(authDebugServiceCheckpoint)
        """
    }

    init(
        defaults: UserDefaults = .standard,
        authService: AuthServicing? = nil
    ) {
        self.defaults = defaults
        // My Path local persistence shares the session's UserDefaults so tests
        // (and any non-standard suite) stay isolated; production passes .standard.
        self.myPathStore = MyPathLocalStore(defaults: defaults)
        if let authService {
            self.authService = authService
            self.profileService = DemoProfileService()
            self.lookupService = DemoLookupService()
            self.contentService = DemoContentService()
            self.officialProgramsService = DemoOfficialProgramsService()
            self.supabaseProjectHost = nil
            self.supabaseAuthBaseURL = nil
            self.supabaseAnonKey = nil
        } else {
            do {
                let config = try SupabaseConfig.loadFromBundle()
                let client = SupabaseClientFactory.makeClient(config: config)
                self.authService = SupabaseAuthService(
                    client: client,
                    authBaseURL: config.url.appendingPathComponent("auth/v1"),
                    anonKey: config.anonKey
                )
                self.profileService = SupabaseProfileService(client: client)
                self.myPathSync = SupabaseMyPathService(client: client)
                self.lookupService = SupabaseLookupService(client: client)
                self.contentService = SupabaseContentService(client: client)
                self.officialProgramsService = CollegeScorecardProgramsService()
                self.supabaseProjectHost = config.projectHost
                self.supabaseAuthBaseURL = config.url.appendingPathComponent("auth/v1")
                self.supabaseAnonKey = config.anonKey
                self.syncStatusMessage = "Cloud profile sync ready."
                if let supabaseAuthService = self.authService as? SupabaseAuthService {
                    supabaseAuthService.setCheckpointSink { [weak self] checkpoint in
                        DispatchQueue.main.async {
                            self?.authDebugServiceCheckpoint = checkpoint
                        }
                    }
                }
            } catch {
                self.authService = DemoAuthService(
                    errorMessage: error.localizedDescription
                )
                self.profileService = DemoProfileService()
                self.lookupService = DemoLookupService()
                self.contentService = DemoContentService()
                self.officialProgramsService = DemoOfficialProgramsService()
                self.supabaseProjectHost = nil
                self.supabaseAuthBaseURL = nil
                self.supabaseAnonKey = nil
                self.authErrorMessage = error.localizedDescription
                self.syncStatusMessage = "Using local-only profile storage."
            }
        }
        restoreLocalSnapshot()
        restoreExploreTopics()
        restoreArrivalFlowState()
        restoreMyPath()
        noteResolvedScreen(debugResolvedScreenName)
        authDebug("Initialized session.")
        #if DEBUG
        ProductBridgeActivationService.debugDumpIfRequested()
        OccupationInsightService.debugDumpIfRequested()
        if ProcessInfo.processInfo.arguments.contains("-PathivonDebugAutoLogin") {
            configureDebugAutoLoginSession()
            return
        }
        #endif
        Task {
            await bootstrapSession()
        }
    }

    #if DEBUG
    // Local-only session for simulator runs and UI verification.
    // Activated by the -PathivonDebugAutoLogin launch argument; never compiled into release builds.
    private(set) var isDebugAutoLoginSession = false

    private func configureDebugAutoLoginSession() {
        isDebugAutoLoginSession = true
        authenticatedUserID = UUID(uuidString: "0DEB0000-0000-4000-8000-000000000001")
        profile = .debugAutoLoginStudent
        isAuthenticated = true
        isOnboarded = true
        isBootstrappingSession = false
        isResolvingRoute = false
        hasLoadedDashboardFeed = true
        syncStatusMessage = "Debug session — local data only."

        // Screenshot hook (same convention as -PathivonDebugInitialTab):
        // grants a local-only admin record so the admin shell is reachable
        // headlessly. Queues stay however the service answers — nothing is
        // faked into them. Never ships: DEBUG-only.
        if ProcessInfo.processInfo.arguments.contains("-PathivonDebugAdminSession") {
            adminStatus = AdminStatus(
                adminRole: "super_admin",
                canModerateReports: true,
                canReviewCreators: true,
                canPublishPosts: true
            )
        }

        // Screenshot hook: clears the setup-complete fields so the account
        // setup screen is reachable headlessly. Never ships: DEBUG-only.
        if ProcessInfo.processInfo.arguments.contains("-PathivonDebugAccountSetup") {
            profile.username = ""
            profile.preferredName = ""
        }

        // Screenshot hook: routes to the student onboarding flow headlessly
        // (RootView shows OnboardingView while !isOnboarded). Never ships:
        // DEBUG-only.
        if ProcessInfo.processInfo.arguments.contains("-PathivonDebugOnboarding") {
            isOnboarded = false
        }

        // Screenshot hook (same convention as -PathivonDebugInitialTab):
        // adds an approved local-only creator record so the creator shell is
        // reachable headlessly. Never ships: DEBUG-only.
        if ProcessInfo.processInfo.arguments.contains("-PathivonDebugCreatorSession") {
            creatorApplication = CreatorApplicationSummary(
                creatorProfileID: UUID(uuidString: "0DEB0000-0000-4000-8000-0000000000C1"),
                requestedHandle: "averyvoice",
                displayName: "Avery Sinclair",
                roleTitle: "Career Outcomes Researcher",
                organization: "Midwest Higher-Ed Lab",
                applicationBio: "I study how graduates from public universities land their first roles, and translate labor-market data into decisions students can actually use.",
                websiteURL: "https://example.edu/avery",
                credentialSummary: "Five years analyzing graduate outcome surveys.",
                evidenceLinks: ["https://example.edu/avery"],
                status: .approved,
                reviewerNotes: "",
                createdAt: nil,
                reviewedAt: nil,
                isVerifiedCreator: true,
                canPublish: true,
                hasCompletedProfileSetup: true
            )
        }

        // Screenshot hook: opens the D12 email verification cover reachable
        // headlessly (light/dark capture). Never ships: DEBUG-only.
        if ProcessInfo.processInfo.arguments.contains("-PathivonDebugEmailVerification") {
            isPresentingEmailVerification = true
        }

        // Screenshot hook: seeds an ACTIVE My Path so the Simulator tab renders
        // the persistent read (minimal active state). Never ships: DEBUG-only.
        if ProcessInfo.processInfo.arguments.contains("-PathivonDebugMyPathActive") {
            myPath = MyPathContext(
                lifecycleState: .active,
                anchor: MyPathAnchor(label: "Finance", type: .major, cluster: .businessFinance),
                interview: MyPathDebugFixtures.filledSession(strong: true).interview
            )
        }
    }
    #endif

    func submitStudentLogin(email: String, password: String) {
        noteAuthCheckpoint("login.button.tap student email=\(email)", checkpoint: "login.button.tap")
        startAuthRequest(kind: .studentLogin) { [self] in
            try await logIn(email: email, password: password)
        }
    }

    func performStudentLogin(email: String, password: String) async throws {
        noteAuthCheckpoint("login.button.tap student email=\(email)", checkpoint: "login.button.tap")
        guard activeAuthRequest == nil else {
            throw AuthServiceError.remote("Another authentication request is already in progress.")
        }

        authErrorMessage = nil
        activeAuthRequest = .studentLogin
        authDebugServiceCheckpoint = "idle"
        authDebugStartUptime = ProcessInfo.processInfo.systemUptime
        noteAuthCheckpoint("performStudentLogin.start", checkpoint: "request.start.studentLogin")

        defer {
            if activeAuthRequest == .studentLogin {
                activeAuthRequest = nil
            }
        }

        do {
            try await logIn(email: email, password: password)
            noteAuthCheckpoint("performStudentLogin.success", checkpoint: "request.success.studentLogin")
        } catch {
            isResolvingRoute = false
            noteAuthCheckpoint("performStudentLogin.failed: \(error.localizedDescription)", checkpoint: "request.failed.studentLogin")
            throw error
        }
    }

    func submitStudentSignUp(email: String, password: String, username: String, dateOfBirth: Date) {
        noteAuthCheckpoint("login.button.tap signup email=\(email)", checkpoint: "signup.button.tap")
        startAuthRequest(kind: .studentSignUp) { [self] in
            try await signUp(
                email: email,
                password: password,
                username: username,
                dateOfBirth: dateOfBirth
            )
        }
    }

    /// Onboarding remodel (P1) — auto display name derived from the username at
    /// account creation. Editable later in the dashboard (plan §4). No real name
    /// is collected for a base account, so the username seeds the display name.
    static func autoDisplayName(fromUsername username: String) -> String {
        let normalized = normalizedUsername(from: username)
        guard !normalized.isEmpty else { return "" }
        return normalized
            .split(whereSeparator: { $0 == "." || $0 == "_" || $0 == "-" })
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }

    func submitNonStudentLogin(email: String, password: String) {
        noteAuthCheckpoint("login.button.tap nonStudent email=\(email)", checkpoint: "nonstudent.button.tap")
        startAuthRequest(kind: .nonStudentLogin) { [self] in
            try await logInNonStudent(email: email, password: password)
        }
    }

    func submitNonStudentClaim(email: String, password: String) {
        noteAuthCheckpoint("login.button.tap nonStudentClaim email=\(email)", checkpoint: "nonstudent.claim.tap")
        startAuthRequest(kind: .nonStudentClaim) { [self] in
            try await signUpNonStudent(email: email, password: password)
        }
    }

    func signUp(email: String, password: String, username: String, dateOfBirth: Date) async throws {
        noteAuthCheckpoint("signUp.entered email=\(email)", checkpoint: "signup.enter")
        isResolvingRoute = true
        defer { isResolvingRoute = false }
        noteAuthCheckpoint("signUp.beforeAuthService", checkpoint: "signup.beforeAuthService")
        let user = try await authService.signUp(email: email, password: password)
        noteAuthCheckpoint("signUp.afterAuthService hasSession=\(user.hasSession)", checkpoint: "signup.afterAuthService")
        authenticatedUserID = user.id
        profile = StudentProfile.sample
        accountModeration = .unrestricted
        // Onboarding remodel (P1): a base account is email + password + username
        // + birthday only. `schoolEmail` doubles as the account-email store here
        // (no school is collected in this flow). Display name auto-generates from
        // the username; the heavy academic/decision fields move to the simulator.
        profile.schoolEmail = user.email
        profile.dateOfBirth = dateOfBirth
        profile.username = Self.normalizedUsername(from: username)
        profile.preferredName = Self.autoDisplayName(fromUsername: username)
        isOnboarded = false
        noteAuthCheckpoint("signUp.beforeSetAuthenticated", checkpoint: "signup.beforeSetAuthenticated")
        isAuthenticated = user.hasSession
        // Interactive account creation — the one moment the arrival ceremony
        // (welcome + intro) is allowed to play. Also rescope the first-run
        // tour/optimization flags to this brand-new account.
        didCreateAccountThisSession = user.hasSession
        restoreArrivalFlowState()
        noteAuthCheckpoint("signUp.afterSetAuthenticated auth=\(isAuthenticated)", checkpoint: "signup.afterSetAuthenticated")
        authErrorMessage = user.hasSession
            ? nil
            : "Check your email to confirm your account, then log in."
        persist()
        isResolvingRoute = false
        Task {
            self.noteAuthCheckpoint("signUp.bootstrap.start", checkpoint: "signup.bootstrap.start")
            if user.hasSession {
                do {
                    if let accessToken = user.accessToken, let refreshToken = user.refreshToken {
                        try await authService.activateSession(accessToken: accessToken, refreshToken: refreshToken)
                        self.noteAuthCheckpoint("signUp.activateSession.complete", checkpoint: "signup.activateSession.complete")
                    }
                    try await profileService.saveProfile(profile, isOnboarded: isOnboarded, for: user.id)
                    syncStatusMessage = "Profile synced to Supabase."
                } catch {
                    syncStatusMessage = "Supabase connected, but initial profile sync failed."
                    self.noteAuthCheckpoint("signUp.activateSession.failed \(error.localizedDescription)", checkpoint: "signup.activateSession.failed")
                }
                // D12: student sign-up only, never non-student. Non-blocking —
                // a failed/slow send never gates account creation or onboarding.
                await beginEmailVerification()
            }
            await runPostAuthenticationWarmup(refreshMajorsFor: "", includeCreatorApplication: true)
            self.noteAuthCheckpoint("signUp.bootstrap.end", checkpoint: "signup.bootstrap.end")
        }
    }

    // MARK: - D12 email OTP verification (sign-up only)
    //
    // Bounded scope: layered onto student sign-up only, never a general
    // secure-action flow. Non-blocking by design — a failed send, a failed
    // verify, or the student tapping "Skip for now" all leave sign-up and
    // onboarding completely unaffected. The domain check in SchoolDirectory
    // stays the sign-up eligibility gate; this only adds a second, independent
    // proof of inbox ownership on top of it.

    private static let emailVerificationResendCooldown: TimeInterval = 30

    private var emailVerificationTargetAddress: String? {
        let trimmed = profile.schoolEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    func beginEmailVerification() async {
        guard let email = emailVerificationTargetAddress else { return }

        isSendingEmailVerificationCode = true
        emailVerificationErrorMessage = nil
        defer { isSendingEmailVerificationCode = false }

        do {
            try await authService.sendEmailOTP(email: email)
            emailVerificationResendAvailableAt = Date().addingTimeInterval(Self.emailVerificationResendCooldown)
            isPresentingEmailVerification = true
            authDebug("emailVerification.send.success email=\(email)")
        } catch {
            // Non-blocking: the student never sees a broken screen. This is
            // exactly the deliverability risk flagged in the approval memo —
            // the default Supabase sender may not reach every inbox.
            authDebug("emailVerification.send.failed email=\(email) error=\(error.localizedDescription)")
        }
    }

    func resendEmailVerificationCode() async {
        await beginEmailVerification()
    }

    func submitEmailVerificationCode(_ code: String) async {
        guard let email = emailVerificationTargetAddress else { return }

        isVerifyingEmailVerificationCode = true
        emailVerificationErrorMessage = nil
        defer { isVerifyingEmailVerificationCode = false }

        #if DEBUG
        // Screenshot/verification hook: real Supabase OTP delivery can't be
        // exercised headlessly. Never ships: DEBUG-only.
        if ProcessInfo.processInfo.arguments.contains("-PathivonDebugAutoVerifyEmailOTP") {
            completeEmailVerification()
            return
        }
        #endif

        do {
            try await authService.verifyEmailOTP(email: email, code: code)
            completeEmailVerification()
        } catch {
            emailVerificationErrorMessage = "That code didn't match. Check your inbox and try again."
            authDebug("emailVerification.verify.failed email=\(email) error=\(error.localizedDescription)")
        }
    }

    func skipEmailVerification() {
        isPresentingEmailVerification = false
        emailVerificationErrorMessage = nil
    }

    private func completeEmailVerification() {
        let verifiedAt = Date()
        profile.schoolEmailVerifiedAt = verifiedAt
        isPresentingEmailVerification = false
        emailVerificationErrorMessage = nil
        persist()

        if let authenticatedUserID {
            Task {
                // Gated no-op until SchoolEmailVerificationConfig.serverPersistenceEnabled
                // flips (post-migration) — see that type's doc comment.
                try? await self.profileService.markSchoolEmailVerified(at: verifiedAt, for: authenticatedUserID)
            }
        }
    }

    func logIn(email: String, password: String) async throws {
        noteAuthCheckpoint("logIn.entered email=\(email)", checkpoint: "login.enter")
        isResolvingRoute = true
        defer {
            if isResolvingRoute {
                isResolvingRoute = false
            }
        }
        noteAuthCheckpoint("logIn.beforeAuthService", checkpoint: "login.beforeAuthService")
        let user = try await authService.signIn(email: email, password: password)
        await completeSuccessfulStudentLogin(user)
    }

    func logInNonStudent(email: String, password: String) async throws {
        noteAuthCheckpoint("logInNonStudent.entered email=\(email)", checkpoint: "nonstudent.login.enter")
        try await logIn(email: email, password: password)

        if creatorApplication == nil {
            _ = await claimApprovedCreatorAccess(contactEmail: email)
        }

        guard isCreatorSession else {
            await signOut()
            throw AuthServiceError.remote("This account is not approved for non-student Pathivon access yet.")
        }
        noteAuthCheckpoint("logInNonStudent.completed", checkpoint: "nonstudent.login.complete")
    }

    func signUpNonStudent(email: String, password: String) async throws {
        noteAuthCheckpoint("signUpNonStudent.entered email=\(email)", checkpoint: "nonstudent.signup.enter")
        isResolvingRoute = true
        defer { isResolvingRoute = false }
        noteAuthCheckpoint("signUpNonStudent.beforeAuthService", checkpoint: "nonstudent.signup.beforeAuthService")
        let user = try await authService.signUp(email: email, password: password)
        noteAuthCheckpoint("signUpNonStudent.afterAuthService hasSession=\(user.hasSession)", checkpoint: "nonstudent.signup.afterAuthService")
        authenticatedUserID = user.id
        profile = StudentProfile.sample
        accountModeration = .unrestricted
        profile.schoolEmail = user.email
        isOnboarded = false
        noteAuthCheckpoint("signUpNonStudent.beforeSetAuthenticated", checkpoint: "nonstudent.signup.beforeSetAuthenticated")
        isAuthenticated = user.hasSession
        // Account creation → arrival ceremony allowed; flags rescoped to the new account.
        didCreateAccountThisSession = user.hasSession
        restoreArrivalFlowState()
        noteAuthCheckpoint("signUpNonStudent.afterSetAuthenticated auth=\(isAuthenticated)", checkpoint: "nonstudent.signup.afterSetAuthenticated")
        authErrorMessage = user.hasSession
            ? nil
            : "Check your email to confirm your non-student account, then sign in."
        persist()
        isResolvingRoute = false
        Task {
            self.noteAuthCheckpoint("signUpNonStudent.warmup.start", checkpoint: "nonstudent.signup.warmup.start")
            if let accessToken = user.accessToken, let refreshToken = user.refreshToken {
                do {
                    try await authService.activateSession(accessToken: accessToken, refreshToken: refreshToken)
                    self.noteAuthCheckpoint("signUpNonStudent.activateSession.complete", checkpoint: "nonstudent.signup.activateSession.complete")
                } catch {
                    self.noteAuthCheckpoint("signUpNonStudent.activateSession.failed \(error.localizedDescription)", checkpoint: "nonstudent.signup.activateSession.failed")
                }
            }
            await runPostAuthenticationWarmup(refreshMajorsFor: nil, includeCreatorApplication: false)
            self.noteAuthCheckpoint("signUpNonStudent.warmup.end", checkpoint: "nonstudent.signup.warmup.end")
        }

        if user.hasSession {
            _ = await claimApprovedCreatorAccess(contactEmail: user.email)
        }

        await refreshCreatorApplication()
        if user.hasSession, !isCreatorSession {
            await signOut()
            throw AuthServiceError.remote("This email does not have approved non-student Pathivon access yet.")
        }
        persist()
    }

    func finishOnboarding(with profile: StudentProfile) async {
        self.profile = profile
        persist()
        isPersistingProfile = true
        defer { isPersistingProfile = false }

        await refreshMajors(for: profile.school)
        isOnboarded = profile.hasCompletedMyPathIntake
        let didPersist = await persistProfileToSupabase()

        guard didPersist else {
            return
        }

        persist()
    }

    func completeAccountSetup(username: String, preferredName: String, avatarImageData: Data?) async {
        profile.username = Self.normalizedUsername(from: username)
        profile.preferredName = preferredName.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.avatarImageData = avatarImageData
        persist()
        isPersistingProfile = true
        defer { isPersistingProfile = false }
        let didPersist = await persistProfileToSupabase()
        guard didPersist else {
            return
        }

    }

    /// Onboarding remodel (P1) — completes a base account (username + birthday)
    /// for the safety-net path in `RootView` when an authenticated session
    /// arrives without them. Auto-fills the display name if empty. Non-heavy:
    /// does not touch the Path Finder fields.
    func completeBaseAccount(username: String, dateOfBirth: Date) async {
        profile.username = Self.normalizedUsername(from: username)
        profile.dateOfBirth = dateOfBirth
        if profile.preferredName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            profile.preferredName = Self.autoDisplayName(fromUsername: username)
        }
        persist()
        isPersistingProfile = true
        defer { isPersistingProfile = false }
        _ = await persistProfileToSupabase()
    }

    /// Onboarding remodel (P1) — inline signup username availability. Advisory
    /// only: it never hard-gates signup, and it fails **open** offline (matches
    /// the codebase's non-blocking auth posture), so a network hiccup can't trap
    /// a new user on the signup screen.
    func isUsernameAvailable(_ username: String) async -> Bool {
        let normalized = Self.normalizedUsername(from: username)
        guard !normalized.isEmpty else { return false }
        do {
            let taken = try await profileService.fetchTakenUsernames(startingWith: normalized)
            return !taken.contains(normalized)
        } catch {
            return true
        }
    }

    func suggestedUsernameForCurrentProfile() async -> String {
        let base = Self.usernameBase(firstName: profile.firstName, lastName: profile.lastName)
        guard !base.isEmpty else {
            return ""
        }

        do {
            let taken = try await profileService.fetchTakenUsernames(startingWith: base)
            if !taken.contains(base) {
                return base
            }

            var suffix = 1
            while taken.contains("\(base)\(suffix)") {
                suffix += 1
            }

            return "\(base)\(suffix)"
        } catch {
            return base
        }
    }

    func updateProfile(_ profile: StudentProfile) {
        self.profile = profile
        isOnboarded = profile.hasCompletedMyPathIntake
        persist()
        Task {
            await refreshMajors(for: profile.school)
            let didPersist = await persistProfileToSupabase()
            guard didPersist else {
                return
            }

        }
    }

    // MARK: - My Path (simulator remodel S3)

    /// Restore the account's committed My Path context from the local store.
    /// Per-account keyed by `authenticatedUserID` (mirrors the arrival flags).
    private func restoreMyPath() {
        myPath = myPathStore.loadContext(for: authenticatedUserID) ?? .empty
    }

    /// The resumable in-progress interview session, if one exists (killed the app
    /// mid-interview → land exactly here on reopen).
    var inProgressMyPathInterview: MyPathInterviewSession? {
        myPathStore.loadSession(for: authenticatedUserID)
    }

    var hasResumableMyPathInterview: Bool {
        guard let session = inProgressMyPathInterview else { return false }
        return !session.askedQuestionIDs.isEmpty
    }

    /// Build a fresh view model for a new interview (resuming any saved session).
    /// Returns nil only if the bundled pool failed to load (fail-closed — the
    /// entry point stays disabled rather than presenting a broken interview).
    func makeMyPathInterviewViewModel(
        startAt stage: MyPathInterviewViewModel.Stage? = nil
    ) -> MyPathInterviewViewModel? {
        guard let pool = myPathQuestionPool else { return nil }
        // Interviewing lifecycle begins the moment a session is under way.
        if myPath.lifecycleState == .empty {
            myPath.lifecycleState = .interviewing
            myPathStore.saveContext(myPath, for: authenticatedUserID)
        }
        return MyPathInterviewViewModel(
            pool: pool,
            engine: myPathEngine,
            insights: occupationInsights,
            baseProfile: profile,
            existingSession: inProgressMyPathInterview,
            appSession: self,
            startAt: stage
        )
    }

    /// Persist an in-progress interview (every answer, plan §5/§9). Local first
    /// for instant resume; Supabase sync fires fail-closed in the background.
    func persistMyPathInterviewInProgress(_ session: MyPathInterviewSession) {
        myPathStore.saveSession(session, for: authenticatedUserID)
        if myPath.lifecycleState == .empty {
            myPath.lifecycleState = .interviewing
        }
        myPath.interview = session.interview
        myPathStore.saveContext(myPath, for: authenticatedUserID)
        if let userID = authenticatedUserID {
            let contextSnapshot = myPath
            Task { await myPathSync.syncContext(contextSnapshot, session: session, for: userID) }
        }
    }

    /// Commit the finished interview: My Path goes `active`, the read is the
    /// dashboard's first render (S4 extends). Clears the in-progress session.
    func commitMyPathContext(_ context: MyPathContext, session: MyPathInterviewSession, read: MyPathRead) {
        myPath = context
        myPathStore.saveContext(context, for: authenticatedUserID)
        myPathStore.clearSession(for: authenticatedUserID)
        // Mirror the captured anchor + decision answers onto the account profile
        // so the rest of the app (feed, profile) reflects the interview.
        applyMyPathAnchorToProfile(session)
        if let userID = authenticatedUserID {
            let contextSnapshot = context
            Task { await myPathSync.syncContext(contextSnapshot, session: nil, for: userID) }
        }
    }

    /// Intentional abandon (allowed, with confirmation; no guilt — plan §5).
    /// Drops the in-progress session and returns My Path to `empty`.
    func abandonMyPathInterview() {
        myPathStore.clearSession(for: authenticatedUserID)
        if myPath.lifecycleState == .interviewing {
            myPath.lifecycleState = .empty
            myPath.interview = .empty
            myPathStore.saveContext(myPath, for: authenticatedUserID)
        }
    }

    /// Overlay the interview's anchor + decision answers onto the account
    /// profile (the interview genuinely updates identity/decision fields, plan
    /// §2). Real name is captured for warmth; never scored.
    private func applyMyPathAnchorToProfile(_ session: MyPathInterviewSession) {
        var updated = profile
        let name = session.firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { updated.firstName = name }
        if !session.school.isEmpty { updated.school = session.school }
        if !session.standing.isEmpty { updated.standing = session.standing }
        updated.academicStartingPoint = session.startingPoint ?? updated.academicStartingPoint
        if !session.currentMajor.isEmpty { updated.currentMajor = session.currentMajor }
        if !session.alternateMajor.isEmpty {
            updated.alternateMajor = session.alternateMajor
            updated.alternatePathType = session.alternatePathType
        }
        if !session.additionalPaths.isEmpty { updated.additionalPaths = session.additionalPaths }
        if !session.gradYear.isEmpty { updated.graduationYear = session.gradYear }
        if let primary = session.interview.primaryGoal { updated.primaryGoal = primary.rawValue }
        if let cost = session.interview.constraints.costSensitivity { updated.costSensitivity = cost }
        if let relocate = session.interview.constraints.willingToRelocate { updated.willingToRelocate = relocate }
        if let state = session.interview.constraints.preferredLocationState, !state.isEmpty {
            updated.preferredLocationState = state
        }
        updateProfile(updated)
    }

    /// The engine read for the current active context (recomputed on demand;
    /// deterministic, so it's stable). nil when no anchor exists.
    func currentMyPathRead() -> MyPathRead? {
        guard myPath.lifecycleState == .active, let anchor = myPath.anchor, !anchor.label.isEmpty else {
            return nil
        }
        var working = profile
        if let primary = myPath.interview.primaryGoal { working.primaryGoal = primary.rawValue }
        return myPathEngine.resolveMyPathRead(
            profile: working,
            interview: myPath.interview,
            anchor: MyPathCandidate(label: anchor.label, type: anchor.type, source: "anchor"),
            insights: occupationInsights
        )
    }

    // MARK: - Milestone check-ins (S4, plan §8) — model/storage/engine seam only

    /// The account's full append-only check-in log (plan §8). The trend LINE the
    /// dashboard draws is `myPathTrendSeries` (one point per window).
    var myPathCheckIns: [MyPathCheckIn] {
        myPathStore.loadCheckIns(for: authenticatedUserID)
    }

    /// The ordered, newest-wins-per-window trend series for the dashboard trend
    /// line (plan §6·3). Hidden by the UI until ≥2 points exist (honest empty
    /// state) — that gate lives in the S4-B/C view, not here.
    var myPathTrendSeries: [MyPathCheckIn] {
        MyPathCheckIn.trendSeries(from: myPathCheckIns)
    }

    /// The milestone window open on `date` for this account's context, or nil.
    /// Takes an injected date so the logic stays deterministic; the UI passes
    /// `Date()` at the edge. Applies graduation/standing refinement (plan §8).
    func currentOpenMilestoneWindow(on date: Date) -> MyPathMilestoneWindow? {
        milestoneCalendar.openWindow(
            on: date,
            standing: profile.standing.isEmpty ? nil : profile.standing,
            graduationYear: Int(profile.graduationYear.trimmingCharacters(in: .whitespacesAndNewlines))
        )
    }

    /// Whether the account has already checked in for `window` (plan §6·4 — the
    /// card shows only in an open window not yet answered).
    func hasCheckedIn(in window: MyPathMilestoneWindow) -> Bool {
        MyPathCheckIn.hasCheckIn(forWindowID: window.windowID, in: myPathCheckIns)
    }

    /// Apply a milestone check-in (plan §8): APPEND it to trend history, fold the
    /// latest self-reported confidence into the stored interview, and recompute
    /// the read snapshot deterministically via the engine.
    ///
    /// HONESTY: `concern` and `change` are trend signals, not scored dimensions
    /// (engine audit, plan §2 — confidence/concern are never scored). So a
    /// check-in updates the trend and the latest confidence but never fabricates
    /// match-% movement; the read only moves when a scored input changes (a full
    /// re-interview). Same inputs → same snapshot: `computedAt` is the check-in's
    /// own `takenAt`, never `Date()`, so the recompute is fully deterministic.
    func applyCheckIn(_ checkIn: MyPathCheckIn) {
        myPathStore.appendCheckIn(checkIn, for: authenticatedUserID)

        if let confidence = checkIn.confidence {
            myPath.interview.confidence = confidence
        }
        if let read = currentMyPathRead() {
            myPath.readSnapshot = MyPathReadSnapshot(
                matchPercent: read.anchor.matchPercent,
                tier: read.anchor.tier,
                computedAt: checkIn.takenAt
            )
        }
        myPathStore.saveContext(myPath, for: authenticatedUserID)

        if let userID = authenticatedUserID {
            let contextSnapshot = myPath
            let checkInSnapshot = checkIn
            Task {
                await myPathSync.appendCheckIn(checkInSnapshot, for: userID)
                await myPathSync.syncContext(contextSnapshot, session: nil, for: userID)
            }
        }
    }

    func signOut() async {
        activeAuthTask?.cancel()
        activeAuthTimeoutTimer?.invalidate()
        activeAuthTask = nil
        activeAuthTimeoutTimer = nil
        activeAuthRequest = nil
        do {
            try await authService.signOut()
        } catch {
            await authService.clearPersistedSession()
        }
        clearAuthenticatedState()
        syncStatusMessage = supabaseProjectHost == nil
            ? "Using local-only profile storage."
            : "Signed out. Cloud profile sync paused."
        persist()
    }

    func resetDemoState() {
        activeAuthTask?.cancel()
        activeAuthTimeoutTimer?.invalidate()
        activeAuthTask = nil
        activeAuthTimeoutTimer = nil
        activeAuthRequest = nil
        authenticatedUserID = nil
        isAuthenticated = false
        hadPersistedAuthenticatedSession = false
        didCreateAccountThisSession = false
        isOnboarded = false
        profile = .sample
        accountModeration = .unrestricted
        myPath = .empty
        creatorApplication = nil
        adminStatus = nil
        pendingCreatorPosts = []
        contentReports = []
        creatorAccessRequests = []
        followedCreatorIDs = []
        followedStudentIDs = []
        savedMarketUpdateIDs = []
        savedCreatorPostIDs = []
        blockedCreatorIDs = []
        blockedPostIDs = []
        creatorFollowerCounts = [:]
        studentFollowerCounts = [:]
        userFollowingCounts = [:]
        commentCountsByPostID = [:]
        commentsByPostID = [:]
        likeCountsByPostID = [:]
        dislikeCountsByPostID = [:]
        currentUserReactionsByPostID = [:]
        repostCountsByPostID = [:]
        currentUserRepostedPostIDs = []
        contentInteractions = []
        isLoadingDashboardFeed = false
        isLoadingMoreDashboardFeed = false
        isRefreshingDashboardFeed = false
        hasLoadedDashboardFeed = false
        canLoadMoreDashboardFeed = true
        oldestLoadedDashboardPostDate = nil
        newestLoadedDashboardPostDate = nil
        syncStatusMessage = supabaseProjectHost == nil
            ? "Using local-only profile storage."
            : "Local profile reset. Sign in to reload Supabase data."
        defaults.removeObject(forKey: StorageKeys.session)
    }

    static func normalizedUsername(from value: String) -> String {
        let filtered = value.lowercased().filter { character in
            character.isLetter || character.isNumber || character == "_" || character == "."
        }

        return String(filtered.prefix(24))
    }

    static func usernameBase(firstName: String, lastName: String) -> String {
        let parts = [firstName, lastName]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .map { raw in
                raw.filter { $0.isLetter || $0.isNumber }
            }
            .filter { !$0.isEmpty }

        return normalizedUsername(from: parts.joined(separator: "."))
    }

    private func persist() {
        let snapshot = SessionSnapshot(
            isAuthenticated: isAuthenticated,
            isOnboarded: isOnboarded,
            profile: profile
        )

        guard let data = try? JSONEncoder().encode(snapshot) else {
            return
        }

        defaults.set(data, forKey: StorageKeys.session)
    }

    private func restoreLocalSnapshot() {
        guard
            let data = defaults.data(forKey: StorageKeys.session),
            let snapshot = try? JSONDecoder().decode(SessionSnapshot.self, from: data)
        else {
            return
        }

        isOnboarded = snapshot.isOnboarded
        profile = snapshot.profile
        // Synchronous cached-session hint: lets RootView open the main page
        // instantly on relaunch instead of a "Restoring your session" spinner.
        // If the async restore later fails, bootstrap clears this and routing
        // falls back to login.
        hadPersistedAuthenticatedSession = snapshot.isAuthenticated
    }

    private func bootstrapSession() async {
        isBootstrappingSession = true
        guestDeviceID = deviceIdentityStore.guestDeviceID()
        noteAuthCheckpoint("bootstrap.start", checkpoint: "bootstrap.start")
        defer {
            isBootstrappingSession = false
            noteAuthCheckpoint("bootstrap.end", checkpoint: "bootstrap.end")
        }

        do {
            if let restoredUser = try await authService.restoreSession() {
                noteAuthCheckpoint("bootstrap.restoredSession user=\(restoredUser.id.uuidString)", checkpoint: "bootstrap.restored")
                await restoreAuthenticatedExperience(for: restoredUser)
                return
            }

            noteAuthCheckpoint("bootstrap.noSession", checkpoint: "bootstrap.noSession")
            clearAuthenticatedState()
            await runGuestWarmup()
            persist()
        } catch {
            noteAuthCheckpoint("bootstrap.restoreFailed \(error.localizedDescription)", checkpoint: "bootstrap.failed")
            await authService.clearPersistedSession()
            clearAuthenticatedState()
            await runGuestWarmup()
            persist()
        }
    }

    private func restoreAuthenticatedExperience(for user: AuthenticatedUser) async {
        isResolvingRoute = true
        defer { isResolvingRoute = false }

        authenticatedUserID = user.id
        if !user.email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            profile.schoolEmail = user.email
        }
        isAuthenticated = user.hasSession
        // Cold-launch session restore — never the arrival ceremony.
        didCreateAccountThisSession = false
        restoreArrivalFlowState()
        restoreMyPath()
        authErrorMessage = nil
        syncStatusMessage = "Restoring your Pathivon session."
        persist()

        noteAuthCheckpoint("bootstrap.profileFetch.start", checkpoint: "bootstrap.profileFetch.start")
        do {
            if let remoteProfile = try await profileService.fetchProfile(for: user.id) {
                profile = remoteProfile.profile
                isOnboarded = remoteProfile.isOnboarded
                accountModeration = remoteProfile.moderationPolicy
                persist()
                syncStatusMessage = "Profile restored from Supabase."
                noteAuthCheckpoint("bootstrap.profileFetch.loaded onboarded=\(isOnboarded)", checkpoint: "bootstrap.profileFetch.loaded")
            } else {
                syncStatusMessage = "Signed in. No cloud profile found yet."
                noteAuthCheckpoint("bootstrap.profileFetch.noProfile", checkpoint: "bootstrap.profileFetch.noProfile")
            }
        } catch {
            syncStatusMessage = "Signed in. Profile restore from Supabase failed."
            noteAuthCheckpoint("bootstrap.profileFetch.failed \(error.localizedDescription)", checkpoint: "bootstrap.profileFetch.failed")
        }

        noteAuthCheckpoint("bootstrap.warmup.start", checkpoint: "bootstrap.warmup.start")
        await runPostAuthenticationWarmup(refreshMajorsFor: profile.school, includeCreatorApplication: true)
        noteAuthCheckpoint("bootstrap.warmup.end", checkpoint: "bootstrap.warmup.end")
    }

    private func runGuestWarmup() async {
        await refreshLookups()
        await refreshDashboardContent()
        await refreshAdminStatus()
    }

    private func clearAuthenticatedState() {
        authenticatedUserID = nil
        isAuthenticated = false
        hadPersistedAuthenticatedSession = false
        didCreateAccountThisSession = false
        myPath = .empty
        creatorApplication = nil
        adminStatus = nil
        pendingCreatorPosts = []
        contentReports = []
        creatorAccessRequests = []
        followedCreatorIDs = []
        followedStudentIDs = []
        savedMarketUpdateIDs = []
        savedCreatorPostIDs = []
        blockedCreatorIDs = []
        blockedPostIDs = []
        creatorFollowerCounts = [:]
        studentFollowerCounts = [:]
        userFollowingCounts = [:]
        commentCountsByPostID = [:]
        commentsByPostID = [:]
        likeCountsByPostID = [:]
        dislikeCountsByPostID = [:]
        currentUserReactionsByPostID = [:]
        repostCountsByPostID = [:]
        currentUserRepostedPostIDs = []
        contentInteractions = []
        isLoadingDashboardFeed = false
        isLoadingMoreDashboardFeed = false
        isRefreshingDashboardFeed = false
        hasLoadedDashboardFeed = false
        canLoadMoreDashboardFeed = true
        oldestLoadedDashboardPostDate = nil
        newestLoadedDashboardPostDate = nil
        isResolvingRoute = false
    }

    private func startAuthRequest(
        kind: AuthRequestKind,
        operation: @escaping @Sendable () async throws -> Void
    ) {
        guard activeAuthRequest == nil else {
            authDebug("Ignored \(kind) request because another auth request is already active.")
            return
        }

        authErrorMessage = nil
        activeAuthRequest = kind
        authDebugServiceCheckpoint = "idle"
        authDebugStartUptime = ProcessInfo.processInfo.systemUptime
        noteAuthCheckpoint("startAuthRequest kind=\(kind)", checkpoint: "request.start.\(kind)")

        activeAuthTask?.cancel()
        activeAuthTimeoutTimer?.invalidate()
        let timeoutTimer = Timer(timeInterval: 20, repeats: false) { [weak self] _ in
            self?.handleAuthRequestTimeout(kind: kind)
        }
        activeAuthTimeoutTimer = timeoutTimer
        RunLoop.main.add(timeoutTimer, forMode: .common)
        activeAuthTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await operation()
                self.finishAuthRequest(kind: kind, outcome: .success)
            } catch is CancellationError {
                self.finishAuthRequest(kind: kind, outcome: .cancelled)
            } catch {
                self.finishAuthRequest(kind: kind, outcome: .failed(error.localizedDescription))
            }
        }
    }

    private func startDirectStudentLoginSessionFlow(
        email: String,
        password: String
    ) {
        guard activeAuthRequest == nil else {
            authDebug("Ignored student login request because another auth request is already active.")
            return
        }
        guard
            let authBaseURL = supabaseAuthBaseURL,
            let anonKey = supabaseAnonKey
        else {
            authErrorMessage = "Pathivon could not prepare the authentication request."
            return
        }

        authErrorMessage = nil
        activeAuthRequest = .studentLogin
        authDebugStartUptime = ProcessInfo.processInfo.systemUptime
        noteAuthCheckpoint("startCallbackStudentLogin", checkpoint: "request.start.studentLogin")
        isResolvingRoute = true
        noteAuthCheckpoint("logIn.entered email=\(email)", checkpoint: "login.enter")
        noteAuthCheckpoint("logIn.beforeAuthService", checkpoint: "login.beforeAuthService")
        authDebugServiceCheckpoint = "direct.passwordGrant.prepare"

        var components = URLComponents(url: authBaseURL.appendingPathComponent("token"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "grant_type", value: "password")
        ]

        guard let url = components?.url else {
            failDirectStudentLogin(message: "Pathivon could not prepare the authentication request.")
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("auth-swift/0.0.0", forHTTPHeaderField: "X-Client-Info")
        request.setValue("2024-01-01", forHTTPHeaderField: "X-Supabase-Api-Version")
        request.httpShouldHandleCookies = false

        do {
            request.httpBody = try JSONEncoder().encode(DirectPasswordGrantRequest(email: email, password: password))
        } catch {
            failDirectStudentLogin(message: error.localizedDescription)
            return
        }

        let attemptID = UUID()
        activeStudentLoginAttemptID = attemptID
        activeStudentLoginTask?.cancel()
        activeStudentLoginURLSession = nil
        activeStudentLoginWatchdogTimer?.invalidate()
        activeStudentLoginWatchdogTimer = nil

        let configuration = URLSessionConfiguration.ephemeral
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 15
        let session = URLSession(configuration: configuration)
        activeStudentLoginURLSession = session

        let watchdog = Timer(timeInterval: 15, repeats: false) { [weak self] _ in
            guard let self, self.activeStudentLoginAttemptID == attemptID else { return }
            self.authDebugServiceCheckpoint = "direct.passwordGrant.watchdogFired"
            self.activeStudentLoginTask?.cancel()
            self.activeStudentLoginTask = nil
            self.activeStudentLoginURLSession = nil
            self.activeStudentLoginAttemptID = nil
            self.failDirectStudentLogin(message: "Pathivon could not complete authentication in time. Check your connection and try again.")
        }
        activeStudentLoginWatchdogTimer = watchdog
        RunLoop.main.add(watchdog, forMode: .common)
        authDebugServiceCheckpoint = "direct.passwordGrant.watchdogScheduled"

        authDebugServiceCheckpoint = "direct.passwordGrant.beforeNetwork"
        let task = session.dataTask(with: request) { [weak self] data, response, error in
            guard let self else { return }

            let result: (user: AuthenticatedUser?, checkpoint: String?, errorMessage: String?) = {
                if let error {
                    return (nil, nil, error.localizedDescription)
                }

                guard let data, let response else {
                    return (nil, nil, "Pathivon received an empty authentication response.")
                }

                guard let httpResponse = response as? HTTPURLResponse else {
                    return (nil, nil, "Pathivon received an invalid authentication response.")
                }

                let afterStatusCheckpoint = "direct.passwordGrant.afterStatus.\(httpResponse.statusCode)"

                guard (200..<300).contains(httpResponse.statusCode) else {
                    let apiError = try? JSONDecoder().decode(DirectGoTrueErrorResponse.self, from: data)
                    let message = apiError?.errorDescription ?? apiError?.message ?? "Authentication failed with status \(httpResponse.statusCode)."
                    return (nil, afterStatusCheckpoint, message)
                }

                guard
                    let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                    let accessToken = raw["access_token"] as? String,
                    let refreshToken = raw["refresh_token"] as? String
                else {
                    return (nil, afterStatusCheckpoint, "Pathivon received an incomplete authentication response.")
                }

                let userPayload = raw["user"] as? [String: Any]
                let rawUserID = userPayload?["id"] as? String
                let userID = rawUserID.flatMap(UUID.init(uuidString:)) ?? UUID()
                let resolvedEmail = (userPayload?["email"] as? String) ?? email

                return (
                    AuthenticatedUser(
                        id: userID,
                        email: resolvedEmail,
                        hasSession: true,
                        accessToken: accessToken,
                        refreshToken: refreshToken
                    ),
                    afterStatusCheckpoint
                    ,
                    nil
                )
            }()

            DispatchQueue.main.async {
                guard self.activeStudentLoginAttemptID == attemptID else { return }
                self.activeStudentLoginWatchdogTimer?.invalidate()
                self.activeStudentLoginWatchdogTimer = nil
                self.activeStudentLoginTask = nil
                self.activeStudentLoginURLSession = nil
                self.activeStudentLoginAttemptID = nil
                self.authDebugServiceCheckpoint = "direct.passwordGrant.afterNetwork"

                if let message = result.errorMessage {
                    self.failDirectStudentLogin(message: message)
                } else if let user = result.user {
                    self.authDebugServiceCheckpoint = result.checkpoint ?? self.authDebugServiceCheckpoint
                    self.authDebugServiceCheckpoint = "direct.passwordGrant.afterParse"
                    self.authDebugServiceCheckpoint = "direct.passwordGrant.beforeCommit"
                    self.activeAuthRequest = nil
                    Task { @MainActor in
                        await self.completeSuccessfulStudentLogin(user)
                        self.authDebugServiceCheckpoint = "direct.passwordGrant.afterCommit"
                        self.noteAuthCheckpoint("studentLogin callback success", checkpoint: "request.success.studentLogin")
                    }
                } else {
                    self.failDirectStudentLogin(message: "Pathivon could not complete authentication.")
                }
            }
        }

        authDebugServiceCheckpoint = "direct.passwordGrant.taskCreated"
        activeStudentLoginTask = task
        task.resume()
        authDebugServiceCheckpoint = "direct.passwordGrant.afterResume"
    }

    private func completeSuccessfulStudentLogin(_ user: AuthenticatedUser) async {
        noteAuthCheckpoint("logIn.afterAuthService hasSession=\(user.hasSession)", checkpoint: "login.afterAuthService")
        authenticatedUserID = user.id
        if profile.schoolEmail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            profile.schoolEmail = user.email
        } else {
            profile.schoolEmail = user.email
        }
        isOnboarded = profile.hasCompletedMyPathIntake
        noteAuthCheckpoint("logIn.beforeSetAuthenticated", checkpoint: "login.beforeSetAuthenticated")
        isAuthenticated = user.hasSession
        // Log-in is NOT account creation — no arrival ceremony. Rescope the
        // first-run flags to this account (they're per-account, not per-device).
        didCreateAccountThisSession = false
        restoreArrivalFlowState()
        restoreMyPath()
        noteAuthCheckpoint("logIn.afterSetAuthenticated auth=\(isAuthenticated)", checkpoint: "login.afterSetAuthenticated")
        authErrorMessage = nil
        persist()
        noteAuthCheckpoint("auth.minimalCommit", checkpoint: "auth.minimalCommit")

        if let accessToken = user.accessToken, let refreshToken = user.refreshToken {
            noteAuthCheckpoint("logIn.activateSession.start", checkpoint: "login.activateSession.start")
            do {
                try await authService.activateSession(accessToken: accessToken, refreshToken: refreshToken)
                noteAuthCheckpoint("logIn.activateSession.complete", checkpoint: "login.activateSession.complete")
            } catch {
                noteAuthCheckpoint("logIn.activateSession.failed \(error.localizedDescription)", checkpoint: "login.activateSession.failed")
            }
        } else {
            noteAuthCheckpoint("logIn.activateSession.skipped missingTokens", checkpoint: "login.activateSession.skipped")
        }

        noteAuthCheckpoint("logIn.profileFetch.start", checkpoint: "login.profileFetch.start")
        do {
            if let remoteProfile = try await profileService.fetchProfile(for: user.id) {
                profile = remoteProfile.profile
                isOnboarded = remoteProfile.isOnboarded
                accountModeration = remoteProfile.moderationPolicy
                persist()
                syncStatusMessage = "Profile loaded from Supabase."
                noteAuthCheckpoint("logIn.profileFetch.loaded onboarded=\(isOnboarded)", checkpoint: "login.profileFetch.loaded")
            } else {
                if !isOnboarded {
                    isOnboarded = true
                }

                if !profile.hasCompletedAccountSetup {
                    let fallbackHandle = Self.usernameBase(firstName: profile.firstName, lastName: profile.lastName)
                    let emailLocalPart = user.email.split(separator: "@").first.map(String.init) ?? ""
                    let normalizedEmailHandle = Self.normalizedUsername(from: emailLocalPart)

                    if profile.username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        profile.username = fallbackHandle.isEmpty ? normalizedEmailHandle : fallbackHandle
                    }

                    if profile.preferredName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        let derivedName = [profile.firstName, profile.lastName]
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                            .joined(separator: " ")
                        profile.preferredName = derivedName.isEmpty ? emailLocalPart : derivedName
                    }
                }

                persist()
                syncStatusMessage = "Signed in. No cloud profile found, so Pathivon used account defaults."
                noteAuthCheckpoint("logIn.profileFetch.noProfile", checkpoint: "login.profileFetch.noProfile")
            }
        } catch {
            syncStatusMessage = "Signed in. Run the Supabase profile schema SQL to enable cloud profile sync."
            noteAuthCheckpoint("logIn.profileFetch.failed \(error.localizedDescription)", checkpoint: "login.profileFetch.failed")
        }

        noteAuthCheckpoint("logIn.warmup.start", checkpoint: "login.warmup.start")
        await runPostAuthenticationWarmup(refreshMajorsFor: profile.school, includeCreatorApplication: true)
        noteAuthCheckpoint("logIn.warmup.end", checkpoint: "login.warmup.end")
        isResolvingRoute = false
        noteAuthCheckpoint("logIn.afterRouteState auth=\(isAuthenticated) route=\(isResolvingRoute)", checkpoint: "login.afterRouteState")
    }

    private enum AuthRequestOutcome {
        case success
        case cancelled
        case failed(String)
    }

    private func handleAuthRequestTimeout(kind: AuthRequestKind) {
        guard activeAuthRequest == kind else { return }
        noteAuthCheckpoint("\(kind) session timeout fired", checkpoint: "request.timeout.\(kind)")
        activeAuthTask?.cancel()
        activeAuthTask = nil
        activeAuthTimeoutTimer?.invalidate()
        activeAuthTimeoutTimer = nil
        activeAuthRequest = nil
        isResolvingRoute = false
        authErrorMessage = "Pathivon could not complete authentication in time. Check your connection and try again."
    }

    private func finishAuthRequest(kind: AuthRequestKind, outcome: AuthRequestOutcome) {
        activeAuthTimeoutTimer?.invalidate()
        activeAuthTimeoutTimer = nil
        if activeAuthRequest == kind {
            activeAuthRequest = nil
        }
        activeAuthTask = nil

        switch outcome {
        case .success:
            noteAuthCheckpoint("\(kind) request completed successfully", checkpoint: "request.success.\(kind)")
        case .cancelled:
            isResolvingRoute = false
            noteAuthCheckpoint("\(kind) request cancelled", checkpoint: "request.cancelled.\(kind)")
        case .failed(let message):
            isResolvingRoute = false
            noteAuthCheckpoint("\(kind) request failed: \(message)", checkpoint: "request.failed.\(kind)")
            authErrorMessage = message
        }

        noteAuthCheckpoint("finished \(kind) request", checkpoint: "request.finish.\(kind)")
    }

    var debugResolvedScreenName: String {
        if isBootstrappingSession {
            return "bootstrapLoading"
        }
        if !isAuthenticated {
            return "login"
        }
        if isResolvingRoute {
            return "routeLoading"
        }
        if isAdminSession {
            return "admin"
        }
        if isCreatorSession {
            return "creator"
        }
        if !isOnboarded {
            return "onboarding"
        }
        if !profile.hasCompletedAccountSetup {
            return "accountSetup"
        }
        return "mainTabs"
    }

    func noteResolvedScreen(_ screen: String) {
        guard authDebugResolvedScreen != screen else { return }
        authDebugResolvedScreen = screen
        authDebug("RootView resolved screen=\(screen)")
    }

    func noteAuthCheckpoint(_ message: String, checkpoint: String) {
        authDebugLastCheckpoint = checkpoint
        authDebug(message)
    }

    private func authDebug(_ message: String) {
#if DEBUG
        let uptime = ProcessInfo.processInfo.systemUptime
        let elapsed = authDebugStartUptime.map { uptime - $0 } ?? 0
        let line = "[AuthFlow][\(debugSessionID)][t+\(String(format: "%.3f", elapsed))s] \(message) | auth=\(isAuthenticated) route=\(isResolvingRoute) request=\(String(describing: activeAuthRequest)) screen=\(authDebugResolvedScreen) checkpoint=\(authDebugLastCheckpoint)"
        print(line)
        authFlowLogger.log("\(line)")
#endif
    }

    private func performDirectStudentLogin(email: String, password: String) async throws -> AuthenticatedUser {
        guard
            let authBaseURL = supabaseAuthBaseURL,
            let anonKey = supabaseAnonKey
        else {
            return try await authService.signIn(email: email, password: password)
        }

        noteAuthCheckpoint("directLogin.request.prepare", checkpoint: "login.direct.prepare")

        var components = URLComponents(url: authBaseURL.appendingPathComponent("token"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "grant_type", value: "password")
        ]

        guard let url = components?.url else {
            throw AuthServiceError.remote("Pathivon could not prepare the authentication request.")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("auth-swift/0.0.0", forHTTPHeaderField: "X-Client-Info")
        request.setValue("2024-01-01", forHTTPHeaderField: "X-Supabase-Api-Version")
        request.httpShouldHandleCookies = false
        request.httpBody = try JSONEncoder().encode(DirectPasswordGrantRequest(email: email, password: password))

        noteAuthCheckpoint("directLogin.request.start", checkpoint: "login.direct.start")
        let (data, response) = try await DirectAuthHTTPClient.perform(request: request)
        noteAuthCheckpoint("directLogin.request.response", checkpoint: "login.direct.response")

        guard let httpResponse = response as? HTTPURLResponse else {
            throw AuthServiceError.remote("Pathivon received an invalid authentication response.")
        }

        guard (200..<300).contains(httpResponse.statusCode) else {
            let apiError = try? JSONDecoder().decode(DirectGoTrueErrorResponse.self, from: data)
            let message = apiError?.errorDescription ?? apiError?.message ?? "Authentication failed with status \(httpResponse.statusCode)."
            throw AuthServiceError.remote(message)
        }

        let decoded = try JSONDecoder().decode(DirectPasswordGrantResponse.self, from: data)
        noteAuthCheckpoint("directLogin.request.decoded", checkpoint: "login.direct.decoded")
        return AuthenticatedUser(
            id: decoded.userID,
            email: decoded.email ?? email,
            hasSession: true,
            accessToken: decoded.accessToken,
            refreshToken: decoded.refreshToken
        )
    }

    func setAuthError(_ message: String?) {
        authErrorMessage = message
    }

    func forceStudentLoginTimeoutIfStillActive() {
        guard activeAuthRequest == .studentLogin else { return }
        noteAuthCheckpoint("student login ui fail-safe fired", checkpoint: "request.timeout.studentLogin.ui")
        activeStudentLoginTask?.cancel()
        activeStudentLoginTask = nil
        activeStudentLoginURLSession = nil
        activeStudentLoginAttemptID = nil
        activeStudentLoginWatchdogTimer?.invalidate()
        activeStudentLoginWatchdogTimer = nil
        activeAuthTask?.cancel()
        activeAuthTask = nil
        activeAuthTimeoutTimer?.invalidate()
        activeAuthTimeoutTimer = nil
        activeAuthRequest = nil
        isResolvingRoute = false
        authErrorMessage = "Pathivon could not complete authentication in time. Check your connection and try again."
    }

    private func failDirectStudentLogin(message: String) {
        activeAuthRequest = nil
        isResolvingRoute = false
        authErrorMessage = message
        noteAuthCheckpoint("studentLogin callback failed: \(message)", checkpoint: "request.failed.studentLogin")
    }

    var supabaseStatusText: String {
        guard let supabaseProjectHost else {
            return "Supabase is not configured."
        }

        return "Connected to \(supabaseProjectHost)"
    }

    func resyncFromSupabase() async {
        await refreshLookups()
        await refreshDashboardContent()
        await refreshCreatorApplication()

        guard let authenticatedUserID else {
            syncStatusMessage = "Lookup and content data refreshed. Sign in to sync profile data."
            return
        }

        do {
            if let remoteProfile = try await profileService.fetchProfile(for: authenticatedUserID) {
                profile = remoteProfile.profile
                isOnboarded = remoteProfile.isOnboarded
                accountModeration = remoteProfile.moderationPolicy
                persist()
                syncStatusMessage = "Profile, lookup, and content data refreshed from Supabase."
            } else {
                syncStatusMessage = "Lookup and content data refreshed. No cloud profile row found yet."
            }
        } catch {
            syncStatusMessage = "Lookup and content data refreshed, but profile sync failed."
        }
    }

    func refreshMajors(for schoolName: String) async {
        let normalizedSchoolName = SchoolDirectory.normalizedSchoolName(schoolName)
        let cacheKey = normalizedSchoolName.lowercased()

        guard
            !normalizedSchoolName.isEmpty,
            !SchoolDirectory.isOutOfCountrySelection(normalizedSchoolName)
        else {
            majorOptions = defaultMajorOptions
            pathOptions = defaultPathOptions(using: defaultMajorOptions)
            majorCoverageState = .generalFallback
            return
        }

        if let cachedMajors = schoolSpecificMajorCache[cacheKey] {
            majorOptions = cachedMajors
            pathOptions = schoolSpecificPathCache[cacheKey] ?? schoolSpecificPathOptions(using: cachedMajors)
            majorCoverageState = schoolSpecificMajorCoverageCache[cacheKey] ?? .schoolSpecificPrograms
            return
        }

        let knownUSInstitution = isKnownUSInstitution(named: normalizedSchoolName)
        majorCoverageState = .loading
        majorOptions = knownUSInstitution ? [] : defaultMajorOptions
        pathOptions = knownUSInstitution ? [] : defaultPathOptions(using: defaultMajorOptions)

        do {
            let scopedCatalog = try await lookupService.fetchSchoolMajorCatalog(forSchool: normalizedSchoolName)
            let scopedMajors = scopedCatalog.majors
            let scopedPaths = try await lookupService.fetchPaths(forSchool: normalizedSchoolName)

            if !scopedMajors.isEmpty {
                schoolSpecificMajorCache[cacheKey] = scopedMajors
                schoolSpecificPathCache[cacheKey] = scopedPaths.isEmpty
                    ? schoolSpecificPathOptions(using: scopedMajors)
                    : scopedPaths
                schoolSpecificMajorCoverageCache[cacheKey] = majorCoverageState(for: scopedCatalog.source)
                majorOptions = scopedMajors
                pathOptions = schoolSpecificPathCache[cacheKey] ?? schoolSpecificPathOptions(using: scopedMajors)
                majorCoverageState = schoolSpecificMajorCoverageCache[cacheKey] ?? .schoolSpecificPrograms
                return
            }
        } catch {
            // Fall through to the official field-of-study lookup before using the global fallback.
        }

        do {
            let officialMajors = try await officialProgramsService.fetchMajors(forSchool: normalizedSchoolName)
            let officialPaths = try await officialProgramsService.fetchPaths(forSchool: normalizedSchoolName)
            if !officialMajors.isEmpty {
                schoolSpecificMajorCache[cacheKey] = officialMajors
                schoolSpecificPathCache[cacheKey] = officialPaths.isEmpty
                    ? schoolSpecificPathOptions(using: officialMajors)
                    : officialPaths
                schoolSpecificMajorCoverageCache[cacheKey] = .nationalFallback
                majorOptions = officialMajors
                pathOptions = schoolSpecificPathCache[cacheKey] ?? schoolSpecificPathOptions(using: officialMajors)
                majorCoverageState = .nationalFallback
            } else {
                majorOptions = knownUSInstitution ? [] : defaultMajorOptions
                pathOptions = knownUSInstitution ? [] : defaultPathOptions(using: defaultMajorOptions)
                majorCoverageState = knownUSInstitution ? .unavailable : .generalFallback
            }
        } catch {
            majorOptions = knownUSInstitution ? [] : defaultMajorOptions
            pathOptions = knownUSInstitution ? [] : defaultPathOptions(using: defaultMajorOptions)
            majorCoverageState = knownUSInstitution ? .unavailable : .generalFallback
        }
    }

    private func persistProfileToSupabase() async -> Bool {
        guard let authenticatedUserID else {
            return false
        }

        do {
            try await profileService.saveProfile(
                profile,
                isOnboarded: isOnboarded,
                for: authenticatedUserID
            )
            syncStatusMessage = "Profile synced to Supabase."
            return true
        } catch {
            syncStatusMessage = "Supabase profile sync failed: \(error.localizedDescription)"
            return false
        }
    }

    private func refreshLookups() async {
        do {
            let catalog = try await lookupService.fetchCatalog()
            schoolOptions = ["Out of country"] + mergedUniqueValues(
                primary: catalog.schools,
                fallback: InstitutionDirectory.schools
            ).filter {
                $0.caseInsensitiveCompare("Out of country") != .orderedSame
            }
            defaultMajorOptions = mergedUniqueValues(
                primary: catalog.defaultMajors,
                fallback: OnboardingOptions.majors
            )
            await refreshMajors(for: profile.school)
        } catch {
            schoolOptions = OnboardingOptions.schools
            defaultMajorOptions = OnboardingOptions.majors
            majorOptions = defaultMajorOptions
            pathOptions = defaultPathOptions(using: defaultMajorOptions)
            majorCoverageState = .generalFallback
        }
    }

    private func runPostAuthenticationWarmup(
        refreshMajorsFor schoolName: String?,
        includeCreatorApplication: Bool
    ) async {
        await refreshLookups()

        if let schoolName, !schoolName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            await refreshMajors(for: schoolName)
        }

        await refreshDashboardContent()
        if includeCreatorApplication {
            await refreshCreatorApplication()
        }
        await refreshAdminStatus()
    }

    private func refreshDashboardContent() async {
        isLoadingDashboardFeed = true
        defer { isLoadingDashboardFeed = false }

        do {
            let page = try await contentService.fetchFeedPage(limit: dashboardFeedPageSize, publishedBefore: nil)
            mergeFeedPage(page, reset: true, prependNewer: false)
        } catch {
            dashboardCreators = DashboardContentStudio.seededCreators
            dashboardPosts = DashboardContentStudio.seededPosts
            hasLoadedDashboardFeed = true
            canLoadMoreDashboardFeed = false
            recalculateDashboardFeedBounds()
        }

        await refreshContentInteractionState()
    }

    private func mergeFeedPage(_ page: FeedPageResult, reset: Bool, prependNewer: Bool) {
        let fallbackCreators = page.creators.isEmpty && reset ? DashboardContentStudio.seededCreators : []
        let fallbackPosts = page.posts.isEmpty && reset ? DashboardContentStudio.seededPosts : []

        let incomingCreators = page.creators.isEmpty ? fallbackCreators : page.creators
        let incomingPosts = (page.posts.isEmpty ? fallbackPosts : page.posts)
            .filter { $0.moderationPolicy.isVisible(viewerIsAdult: viewerIsAdult) }

        if reset {
            dashboardCreators = dedupedCreators(incomingCreators)
            dashboardPosts = dedupedPosts(incomingPosts)
        } else {
            dashboardCreators = dedupedCreators(dashboardCreators + incomingCreators)
            dashboardPosts = dedupedPosts(prependNewer ? (incomingPosts + dashboardPosts) : (dashboardPosts + incomingPosts))
        }

        hasLoadedDashboardFeed = true
        canLoadMoreDashboardFeed = page.hasMore
        recalculateDashboardFeedBounds()
    }

    private func dedupedCreators(_ creators: [DashboardCreatorProfile]) -> [DashboardCreatorProfile] {
        var seen = Set<String>()
        return creators.filter { seen.insert($0.id).inserted }
    }

    private func dedupedPosts(_ posts: [DashboardContentPost]) -> [DashboardContentPost] {
        var seen = Set<String>()
        return posts
            .sorted { ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast) }
            .filter { seen.insert($0.id).inserted }
    }

    private var viewerIsAdult: Bool {
        guard let birthDate = profile.dateOfBirth else { return false }
        let years = Calendar.current.dateComponents([.year], from: birthDate, to: .now).year ?? 0
        return years >= 18
    }

    private var recommendationPosts: [DashboardContentPost] {
        let viewerKey = authenticatedUserID?.uuidString ?? guestDeviceID?.uuidString ?? "guest"
        return dashboardPosts.filter {
            $0.moderationPolicy.isRecommendationEligible(viewerKey: viewerKey, postID: $0.id)
        }
    }

    private func recalculateDashboardFeedBounds() {
        let publishedDates = dashboardPosts.compactMap(\.publishedAt)
        newestLoadedDashboardPostDate = publishedDates.max()
        oldestLoadedDashboardPostDate = publishedDates.min()
    }

    private func refreshContentInteractionState() async {
        guard isAuthenticated else {
            followedCreatorIDs = []
            followedStudentIDs = []
            savedMarketUpdateIDs = []
            savedCreatorPostIDs = []
            blockedCreatorIDs = []
            blockedPostIDs = []
            creatorFollowerCounts = [:]
            studentFollowerCounts = [:]
            userFollowingCounts = [:]
            commentCountsByPostID = [:]
            commentsByPostID = [:]
            likeCountsByPostID = [:]
            dislikeCountsByPostID = [:]
            currentUserReactionsByPostID = [:]
            repostCountsByPostID = [:]
            currentUserRepostedPostIDs = []
            contentInteractions = []
            lastOpenInteractionAtByPostID = [:]
            return
        }

        do {
            let interactionState = try await contentService.fetchInteractionState()
            followedCreatorIDs = interactionState.followedCreatorIDs
            followedStudentIDs = interactionState.followedStudentIDs
            savedMarketUpdateIDs = interactionState.savedMarketUpdateIDs
            savedCreatorPostIDs = interactionState.savedCreatorPostIDs
            blockedCreatorIDs = interactionState.blockedCreatorIDs
            blockedPostIDs = interactionState.blockedPostIDs
            creatorFollowerCounts = interactionState.followerCountsByCreatorID
            studentFollowerCounts = interactionState.followerCountsByStudentID
            userFollowingCounts = interactionState.followingCountsByUserID
            commentCountsByPostID = interactionState.commentCountsByPostID
            likeCountsByPostID = interactionState.likeCountsByPostID
            dislikeCountsByPostID = interactionState.dislikeCountsByPostID
            currentUserReactionsByPostID = interactionState.currentUserReactionsByPostID
            repostCountsByPostID = interactionState.repostCountsByPostID
            currentUserRepostedPostIDs = interactionState.currentUserRepostedPostIDs
            contentInteractions = interactionState.interactions
        } catch {
            followedCreatorIDs = []
            followedStudentIDs = []
            savedMarketUpdateIDs = []
            savedCreatorPostIDs = []
            blockedCreatorIDs = []
            blockedPostIDs = []
            creatorFollowerCounts = [:]
            studentFollowerCounts = [:]
            userFollowingCounts = [:]
            commentCountsByPostID = [:]
            likeCountsByPostID = [:]
            dislikeCountsByPostID = [:]
            currentUserReactionsByPostID = [:]
            repostCountsByPostID = [:]
            currentUserRepostedPostIDs = []
            contentInteractions = []
            lastOpenInteractionAtByPostID = [:]
        }
    }

    private func refreshAdminStatus() async {
        guard isAuthenticated else {
            adminStatus = nil
            pendingCreatorPosts = []
            contentReports = []
            creatorAccessRequests = []
            return
        }

        do {
            adminStatus = try await contentService.fetchAdminStatus()
            if adminStatus != nil {
                await refreshAdminQueues()
            } else {
                pendingCreatorPosts = []
                contentReports = []
                creatorAccessRequests = []
            }
        } catch {
            adminStatus = nil
            pendingCreatorPosts = []
            contentReports = []
            creatorAccessRequests = []
        }
    }

    func refreshAdminQueues() async {
        guard isAdminSession else {
            pendingCreatorPosts = []
            contentReports = []
            creatorAccessRequests = []
            return
        }

        do {
            if canPublishCreatorPosts {
                pendingCreatorPosts = try await contentService.fetchPendingCreatorPosts()
            } else {
                pendingCreatorPosts = []
            }

            if canModerateReports {
                contentReports = try await contentService.fetchContentReports()
            } else {
                contentReports = []
            }

            if canReviewCreators {
                creatorAccessRequests = try await contentService.fetchCreatorAccessRequests()
            } else {
                creatorAccessRequests = []
            }
        } catch {
            syncStatusMessage = "Admin queues could not be loaded: \(error.localizedDescription)"
        }
    }

    private func refreshCreatorApplication() async {
        guard let authenticatedUserID else {
            creatorApplication = nil
            return
        }

        do {
            creatorApplication = try await contentService.fetchCreatorApplication(for: authenticatedUserID)
        } catch {
            creatorApplication = nil
        }
    }

    func submitCreatorApplication(_ application: CreatorApplicationDraft) async {
        guard let authenticatedUserID else {
            syncStatusMessage = "Sign in before applying to become a trusted voice."
            return
        }

        isSubmittingCreatorApplication = true
        defer { isSubmittingCreatorApplication = false }

        do {
            creatorApplication = try await contentService.submitCreatorApplication(application, for: authenticatedUserID)
            syncStatusMessage = "Trusted voice application submitted."
        } catch {
            syncStatusMessage = "Trusted voice application could not be submitted."
        }
    }

    func submitCreatorAccessRequest(_ draft: CreatorAccessRequestDraft) async -> Bool {
        isSubmittingCreatorAccessRequest = true
        defer { isSubmittingCreatorAccessRequest = false }

        do {
            let submission = try await contentService.submitCreatorAccessRequest(draft)
            syncStatusMessage = "Access request received for \(submission.contactEmail)."
            return true
        } catch {
            syncStatusMessage = "Non-student access request could not be submitted: \(error.localizedDescription)"
            return false
        }
    }

    func claimApprovedCreatorAccess(contactEmail: String) async -> Bool {
        guard authenticatedUserID != nil else {
            authErrorMessage = "Sign in before claiming approved creator access."
            return false
        }

        do {
            try await contentService.claimApprovedCreatorAccess(
                contactEmail: contactEmail.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            await refreshCreatorApplication()
            syncStatusMessage = "Approved non-student access linked."
            return creatorApplication?.isVerifiedCreator == true
        } catch {
            authErrorMessage = error.localizedDescription
            syncStatusMessage = "Approved access could not be linked."
            return false
        }
    }

    func submitCreatorPost(_ draft: CreatorPostDraft) async {
        guard !isPostingRestricted else {
            syncStatusMessage = "This account cannot submit posts until the current restriction ends."
            return
        }

        guard let creatorProfileID = creatorApplication?.creatorProfileID, creatorApplication?.canPublish == true else {
            syncStatusMessage = "Only approved trusted voices can submit posts."
            return
        }

        isSubmittingCreatorPost = true
        defer { isSubmittingCreatorPost = false }

        do {
            let submission = try await contentService.submitCreatorPost(draft, creatorProfileID: creatorProfileID)
            syncStatusMessage = "\"\(submission.title)\" submitted for review."
        } catch {
            syncStatusMessage = "Creator post could not be submitted."
        }
    }

    func updateCreatorProfile(_ draft: CreatorProfileDraft) async -> Bool {
        guard let creatorProfileID = creatorApplication?.creatorProfileID else {
            syncStatusMessage = "No creator profile is linked to this account yet."
            return false
        }

        isPersistingCreatorProfile = true
        defer { isPersistingCreatorProfile = false }

        do {
            creatorApplication = try await contentService.updateCreatorProfile(draft, creatorProfileID: creatorProfileID)
            await refreshDashboardContent()
            syncStatusMessage = "Creator profile updated."
            return true
        } catch {
            syncStatusMessage = "Creator profile could not be updated: \(error.localizedDescription)"
            return false
        }
    }

    func isFollowingCreator(_ creatorID: String) -> Bool {
        followedCreatorIDs.contains(creatorID)
    }

    func followerCount(for creatorID: String) -> Int {
        creatorFollowerCounts[creatorID, default: 0]
    }

    func isFollowingStudent(_ authUserID: String) -> Bool {
        followedStudentIDs.contains(authUserID)
    }

    func studentFollowerCount(for authUserID: String) -> Int {
        studentFollowerCounts[authUserID, default: 0]
    }

    func followingCount(for authUserID: String) -> Int {
        userFollowingCounts[authUserID, default: 0]
    }

    func isBlockedCreator(_ creatorID: String) -> Bool {
        blockedCreatorIDs.contains(creatorID)
    }

    func isBlockedContent(_ post: DashboardContentPost) -> Bool {
        blockedPostIDs.contains(post.id)
    }

    func personalizedMarketUpdates() -> [DashboardContentMatch] {
        let base = DashboardContentStudio.marketUpdates(
            for: profile,
            posts: recommendationPosts,
            creators: dashboardCreators
        )
        return FeedPersonalizationService.personalize(
            matches: base,
            snapshot: personalizationSnapshot
        )
    }

    func personalizedTrustedVoices() -> [DashboardContentMatch] {
        let base = DashboardContentStudio.trustedVoices(
            for: profile,
            posts: recommendationPosts,
            creators: dashboardCreators
        )
        return FeedPersonalizationService.personalize(
            matches: base,
            snapshot: personalizationSnapshot
        )
    }

    func personalizedExploreFeed(selectedTopic: String?, searchText: String) -> [DashboardContentMatch] {
        let base = DashboardContentStudio.exploreFeed(
            for: profile,
            posts: recommendationPosts,
            creators: dashboardCreators,
            selectedTopic: selectedTopic,
            searchText: searchText
        )
        return FeedPersonalizationService.personalize(
            matches: base,
            snapshot: personalizationSnapshot
        )
    }

    func personalizedFeaturedCreators() -> [DashboardCreatorProfile] {
        let base = DashboardContentStudio.featuredCreators(
            for: profile,
            creators: dashboardCreators
        )
        return FeedPersonalizationService.personalizeCreators(
            creators: base,
            snapshot: personalizationSnapshot
        )
    }

    func personalizedTopicLabels() -> [String] {
        let fallback = DashboardContentStudio.topicLabels(
            for: profile
        )
        return FeedPersonalizationService.personalizedTopicLabels(
            fallbackLabels: fallback,
            snapshot: personalizationSnapshot
        )
    }

    // MARK: Explore topic preferences (founder spec 2026-07-06)
    //
    // Users curate the Explore topics row: added topics go to the front
    // (after the locked "For You"), and any topic except "For You" can be
    // removed. Device-local persistence via UserDefaults — no schema work.

    static let lockedExploreTopic = "For You"

    @Published private(set) var customExploreTopics: [String] = []
    @Published private(set) var removedExploreTopics: Set<String> = []

    private struct ExploreTopicPreferences: Codable {
        var custom: [String]
        var removed: [String]
    }

    /// The Explore topics row: locked "For You" first, then user-added
    /// topics, then the personalized defaults minus anything removed.
    func exploreTopicLabels() -> [String] {
        let base = personalizedTopicLabels()
        var labels = [Self.lockedExploreTopic]
        labels += customExploreTopics.filter { $0 != Self.lockedExploreTopic }
        labels += base.filter {
            $0 != Self.lockedExploreTopic
                && !removedExploreTopics.contains($0)
                && !customExploreTopics.contains($0)
        }
        return labels
    }

    /// Searchable catalog of addable topics, drawn from loaded content tags
    /// and topic labels. Excludes topics already on the row.
    func exploreTopicCatalog(matching query: String) -> [String] {
        var universe = Set<String>()
        for post in dashboardPosts {
            if !post.topicLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                universe.insert(post.topicLabel)
            }
            for tag in post.tags {
                universe.insert(Self.displayTopicName(fromTag: tag))
            }
        }
        universe.formUnion(personalizedTopicLabels())

        let current = Set(exploreTopicLabels())
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return universe
            .filter { !current.contains($0) && $0 != Self.lockedExploreTopic }
            .filter { trimmedQuery.isEmpty || $0.localizedCaseInsensitiveContains(trimmedQuery) }
            .sorted()
    }

    func addExploreTopic(_ topic: String) {
        let trimmed = topic.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != Self.lockedExploreTopic else { return }
        removedExploreTopics.remove(trimmed)
        customExploreTopics.removeAll { $0 == trimmed }
        customExploreTopics.insert(trimmed, at: 0)
        persistExploreTopics()
    }

    func removeExploreTopic(_ topic: String) {
        guard topic != Self.lockedExploreTopic else { return }
        customExploreTopics.removeAll { $0 == topic }
        removedExploreTopics.insert(topic)
        persistExploreTopics()
    }

    private static func displayTopicName(fromTag tag: String) -> String {
        tag.split(separator: "-")
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }

    private func persistExploreTopics() {
        let preferences = ExploreTopicPreferences(
            custom: customExploreTopics,
            removed: Array(removedExploreTopics)
        )
        guard let data = try? JSONEncoder().encode(preferences) else { return }
        defaults.set(data, forKey: StorageKeys.exploreTopics)
    }

    private func restoreExploreTopics() {
        guard
            let data = defaults.data(forKey: StorageKeys.exploreTopics),
            let preferences = try? JSONDecoder().decode(ExploreTopicPreferences.self, from: data)
        else { return }
        customExploreTopics = preferences.custom
        removedExploreTopics = Set(preferences.removed)
    }

    // MARK: First-run tour + feed-optimization (onboarding remodel P3/P4)
    //
    // Device-local, one-time flags plus the explicit cold-start feed seed.
    // Honest by construction: skipping the optimization costs the user nothing
    // and an empty seed is discarded rather than persisted.

    @Published private(set) var hasSeenFirstRunTour = false
    @Published private(set) var hasSeenFeedOptimization = false
    @Published private(set) var feedInterestSeed: FeedInterestSeed?

    /// Founder fix (2026-07-12): the first-run tour / feed-optimization flags
    /// are **per account**, not per device — a brand-new account on a device
    /// that already saw a first run must still get the tour and the
    /// "3 Quick questions" sheet. Keys are namespaced by the authenticated
    /// user ID; the un-suffixed legacy key only applies while no user is known.
    static func arrivalFlagKey(_ base: String, for userID: UUID?) -> String {
        guard let userID else { return base }
        return "\(base).\(userID.uuidString)"
    }

    private func arrivalKey(_ base: String) -> String {
        Self.arrivalFlagKey(base, for: authenticatedUserID)
    }

    /// Re-reads the arrival-flow flags for the *current* account. Called at
    /// init and again whenever `authenticatedUserID` changes (sign-up, log-in,
    /// cold-launch restore) so flags never leak across accounts.
    private func restoreArrivalFlowState() {
        hasSeenFirstRunTour = defaults.bool(forKey: arrivalKey(StorageKeys.firstRunTourSeen))
        hasSeenFeedOptimization = defaults.bool(forKey: arrivalKey(StorageKeys.feedOptimizationSeen))
        if let data = defaults.data(forKey: arrivalKey(StorageKeys.feedInterestSeed)),
           let seed = try? JSONDecoder().decode(FeedInterestSeed.self, from: data) {
            feedInterestSeed = seed
        } else {
            feedInterestSeed = nil
        }
    }

    func markFirstRunTourSeen() {
        guard !hasSeenFirstRunTour else { return }
        hasSeenFirstRunTour = true
        defaults.set(true, forKey: arrivalKey(StorageKeys.firstRunTourSeen))
    }

    /// Records the optimization step as seen and, if the user actually picked
    /// anything, persists the seed so the topic-match feed keys on it. A skip
    /// (empty seed) still marks the step seen but stores nothing.
    func completeFeedOptimization(seed: FeedInterestSeed) {
        hasSeenFeedOptimization = true
        defaults.set(true, forKey: arrivalKey(StorageKeys.feedOptimizationSeen))
        if seed.isEmpty {
            feedInterestSeed = nil
            defaults.removeObject(forKey: arrivalKey(StorageKeys.feedInterestSeed))
        } else {
            feedInterestSeed = seed
            if let data = try? JSONEncoder().encode(seed) {
                defaults.set(data, forKey: arrivalKey(StorageKeys.feedInterestSeed))
            }
        }
    }

    func skipFeedOptimization() {
        completeFeedOptimization(seed: FeedInterestSeed())
    }

    func personalizedHomeFeed() -> [DashboardContentMatch] {
        let base = DashboardContentStudio.exploreFeed(
            for: profile,
            posts: recommendationPosts,
            creators: dashboardCreators,
            selectedTopic: nil,
            searchText: "",
            limit: nil
        )
        return FeedPersonalizationService.personalize(
            matches: base,
            snapshot: personalizationSnapshot
        )
    }

    func ensureDashboardFeedLoaded() async {
        guard !hasLoadedDashboardFeed, !isLoadingDashboardFeed else { return }
        await refreshDashboardContent()
    }

    func refreshDashboardFeed() async {
        guard !isRefreshingDashboardFeed else { return }
        isRefreshingDashboardFeed = true
        defer { isRefreshingDashboardFeed = false }

        do {
            let page = try await contentService.fetchFeedRefresh(
                limit: dashboardFeedPageSize,
                publishedAfter: newestLoadedDashboardPostDate
            )
            mergeFeedPage(page, reset: false, prependNewer: true)
        } catch {
            syncStatusMessage = "Feed refresh failed: \(error.localizedDescription)"
        }

        await refreshContentInteractionState()
    }

    func loadMoreDashboardFeedIfNeeded(after postID: String?) async {
        guard let postID else { return }
        guard canLoadMoreDashboardFeed, !isLoadingMoreDashboardFeed else { return }
        guard dashboardPosts.contains(where: { $0.id == postID }) else { return }

        isLoadingMoreDashboardFeed = true
        defer { isLoadingMoreDashboardFeed = false }

        do {
            let page = try await contentService.fetchFeedPage(
                limit: dashboardFeedPageSize,
                publishedBefore: oldestLoadedDashboardPostDate
            )
            mergeFeedPage(page, reset: false, prependNewer: false)
        } catch {
            syncStatusMessage = "More feed content could not be loaded: \(error.localizedDescription)"
        }
    }

    func isSavedContent(_ post: DashboardContentPost) -> Bool {
        switch post.kind {
        case .marketUpdate:
            return savedMarketUpdateIDs.contains(post.id)
        case .educatorNote, .pathivonBrief:
            return savedCreatorPostIDs.contains(post.id)
        }
    }

    func commentCount(for postID: String) -> Int {
        commentCountsByPostID[postID, default: 0]
    }

    func likeCount(for postID: String) -> Int {
        likeCountsByPostID[postID, default: 0]
    }

    func dislikeCount(for postID: String) -> Int {
        dislikeCountsByPostID[postID, default: 0]
    }

    func currentReaction(for postID: String) -> PostReactionType? {
        currentUserReactionsByPostID[postID]
    }

    func repostCount(for postID: String) -> Int {
        repostCountsByPostID[postID, default: 0]
    }

    func hasReposted(_ postID: String) -> Bool {
        currentUserRepostedPostIDs.contains(postID)
    }

    func comments(for postID: String) -> [PostComment] {
        commentsByPostID[postID] ?? []
    }

    func fetchComments(for post: DashboardContentPost) async {
        guard post.kind != .marketUpdate else {
            commentsByPostID[post.id] = []
            return
        }

        guard let creatorPostID = UUID(uuidString: post.id) else {
            commentsByPostID[post.id] = []
            return
        }

        do {
            let comments = try await contentService.fetchComments(
                for: creatorPostID,
                offset: 0,
                limit: ContentPageSize.postActivity
            )
            commentsByPostID[post.id] = comments
            // A short page means we have them all; a full page means the
            // interaction-state count (if any) stays authoritative.
            if comments.count < ContentPageSize.postActivity {
                commentCountsByPostID[post.id] = comments.count
            } else {
                commentCountsByPostID[post.id] = max(commentCountsByPostID[post.id] ?? 0, comments.count)
            }
        } catch {
            commentsByPostID[post.id] = []
            syncStatusMessage = "Comments could not be loaded: \(error.localizedDescription)"
        }
    }

    /// Loads the next comment page for a post. Returns true while more pages
    /// may exist (the fetched page came back full).
    func fetchMoreComments(for post: DashboardContentPost) async -> Bool {
        guard post.kind != .marketUpdate, let creatorPostID = UUID(uuidString: post.id) else {
            return false
        }

        let loaded = commentsByPostID[post.id] ?? []
        do {
            let nextPage = try await contentService.fetchComments(
                for: creatorPostID,
                offset: loaded.count,
                limit: ContentPageSize.postActivity
            )
            let known = Set(loaded.map(\.id))
            commentsByPostID[post.id] = loaded + nextPage.filter { !known.contains($0.id) }
            let total = commentsByPostID[post.id]?.count ?? 0
            if nextPage.count < ContentPageSize.postActivity {
                commentCountsByPostID[post.id] = total
                return false
            }
            commentCountsByPostID[post.id] = max(commentCountsByPostID[post.id] ?? 0, total)
            return true
        } catch {
            syncStatusMessage = "Comments could not be loaded: \(error.localizedDescription)"
            return false
        }
    }

    func submitComment(_ body: String, for post: DashboardContentPost) async -> Bool {
        guard isAuthenticated else {
            syncStatusMessage = "Sign in before commenting."
            return false
        }

        guard post.kind != .marketUpdate else {
            syncStatusMessage = "Comments are not enabled for market updates."
            return false
        }

        guard let creatorPostID = UUID(uuidString: post.id) else {
            syncStatusMessage = "This post cannot accept comments yet."
            return false
        }

        let trimmedBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBody.isEmpty else {
            syncStatusMessage = "Write a comment before sending it."
            return false
        }

        do {
            let comment = try await contentService.submitComment(
                body: trimmedBody,
                creatorPostID: creatorPostID,
                creatorProfileID: creatorApplication?.creatorProfileID
            )
            commentsByPostID[post.id, default: []].append(comment)
            commentCountsByPostID[post.id, default: 0] += 1
            syncStatusMessage = "Comment posted."
            return true
        } catch {
            syncStatusMessage = "Comment could not be posted: \(error.localizedDescription)"
            return false
        }
    }

    func submitReport(
        reason: ContentReportReason,
        notes: String,
        for post: DashboardContentPost? = nil,
        comment: PostComment? = nil
    ) async -> Bool {
        guard isAuthenticated else {
            syncStatusMessage = "Sign in before reporting content."
            return false
        }

        let creatorPostID = post.flatMap { UUID(uuidString: $0.id) }
        let postCommentID = comment?.id

        guard creatorPostID != nil || postCommentID != nil else {
            syncStatusMessage = "This report target is not available yet."
            return false
        }

        do {
            try await contentService.submitReport(
                reason: reason,
                notes: notes,
                creatorPostID: creatorPostID,
                postCommentID: postCommentID
            )
            syncStatusMessage = "Report received."
            return true
        } catch {
            syncStatusMessage = "Report could not be submitted: \(error.localizedDescription)"
            return false
        }
    }

    func toggleReaction(_ reaction: PostReactionType, for post: DashboardContentPost) async {
        guard isAuthenticated else {
            syncStatusMessage = "Sign in before reacting to posts."
            return
        }

        guard post.kind != .marketUpdate else {
            syncStatusMessage = "Reactions are not enabled for market updates."
            return
        }

        guard let creatorPostID = UUID(uuidString: post.id) else {
            syncStatusMessage = "This post cannot accept reactions yet."
            return
        }

        let originalReaction = currentUserReactionsByPostID[post.id]
        let originalLikes = likeCountsByPostID[post.id, default: 0]
        let originalDislikes = dislikeCountsByPostID[post.id, default: 0]

        let nextReaction: PostReactionType? = originalReaction == reaction ? nil : reaction

        currentUserReactionsByPostID[post.id] = nextReaction
        likeCountsByPostID[post.id] = originalLikes
        dislikeCountsByPostID[post.id] = originalDislikes

        if originalReaction == .like {
            likeCountsByPostID[post.id] = max(0, likeCountsByPostID[post.id, default: 0] - 1)
        } else if originalReaction == .dislike {
            dislikeCountsByPostID[post.id] = max(0, dislikeCountsByPostID[post.id, default: 0] - 1)
        }

        if nextReaction == .like {
            likeCountsByPostID[post.id, default: 0] += 1
        } else if nextReaction == .dislike {
            dislikeCountsByPostID[post.id, default: 0] += 1
        }

        do {
            try await contentService.setReaction(nextReaction, creatorPostID: creatorPostID)
            if let nextReaction {
                await logInteraction(nextReaction == .like ? .like : .dislike, for: post)
            }
            syncStatusMessage = nextReaction == nil
                ? "Reaction removed."
                : (nextReaction == .like ? "Post liked." : "Post disliked.")
            await refreshContentInteractionState()
        } catch {
            currentUserReactionsByPostID[post.id] = originalReaction
            likeCountsByPostID[post.id] = originalLikes
            dislikeCountsByPostID[post.id] = originalDislikes
            syncStatusMessage = "Reaction could not be updated: \(error.localizedDescription)"
        }
    }


    func toggleRepost(for post: DashboardContentPost) async {
        guard isAuthenticated else {
            syncStatusMessage = "Sign in before reposting posts."
            return
        }

        guard post.kind != .marketUpdate else {
            syncStatusMessage = "Reposts are not enabled for market updates."
            return
        }

        guard let creatorPostID = UUID(uuidString: post.id) else {
            syncStatusMessage = "This post cannot be reposted yet."
            return
        }

        let wasReposted = currentUserRepostedPostIDs.contains(post.id)
        let originalCount = repostCountsByPostID[post.id, default: 0]

        if wasReposted {
            currentUserRepostedPostIDs.remove(post.id)
            repostCountsByPostID[post.id] = max(0, originalCount - 1)
        } else {
            currentUserRepostedPostIDs.insert(post.id)
            repostCountsByPostID[post.id] = originalCount + 1
        }

        do {
            try await contentService.setRepost(
                creatorPostID: creatorPostID,
                shouldRepost: !wasReposted
            )
            syncStatusMessage = wasReposted ? "Repost removed." : "Post reposted."
            await refreshContentInteractionState()
        } catch {
            if wasReposted {
                currentUserRepostedPostIDs.insert(post.id)
            } else {
                currentUserRepostedPostIDs.remove(post.id)
            }
            repostCountsByPostID[post.id] = originalCount
            syncStatusMessage = "Repost could not be updated: \(error.localizedDescription)"
        }
    }

    func reviewCreatorPost(_ post: AdminPendingCreatorPost, action: String, moderationNotes: String = "") async {
        guard canPublishCreatorPosts else {
            syncStatusMessage = "Post publishing access is required."
            return
        }

        do {
            try await contentService.reviewCreatorPost(
                postID: post.id,
                action: action,
                moderationNotes: moderationNotes
            )
            syncStatusMessage = action == "approve" ? "Creator post approved." : "Creator post rejected."
            await refreshAdminQueues()
            await refreshDashboardContent()
        } catch {
            syncStatusMessage = "Creator post review failed: \(error.localizedDescription)"
        }
    }

    func reviewContentReport(_ report: AdminContentReport, action: String) async {
        guard canModerateReports else {
            syncStatusMessage = "Report moderation access is required."
            return
        }

        do {
            try await contentService.reviewContentReport(reportID: report.id, action: action)
            syncStatusMessage = action == "resolve" ? "Report resolved." : "Report dismissed."
            await refreshAdminQueues()
        } catch {
            syncStatusMessage = "Report review failed: \(error.localizedDescription)"
        }
    }

    func reviewCreatorAccessRequest(_ request: AdminCreatorAccessRequest, action: String, reviewerNotes: String = "") async {
        guard canReviewCreators else {
            syncStatusMessage = "Creator review access is required."
            return
        }

        do {
            try await contentService.reviewCreatorAccessRequest(
                requestID: request.id,
                action: action,
                reviewerNotes: reviewerNotes
            )
            syncStatusMessage = action == "approve" ? "Access request approved." : "Access request rejected."
            await refreshAdminQueues()
        } catch {
            syncStatusMessage = "Access request review failed: \(error.localizedDescription)"
        }
    }

    func toggleCreatorFollow(creatorID: String) async {
        guard isAuthenticated else {
            syncStatusMessage = "Sign in before following creators."
            return
        }

        let wasFollowing = followedCreatorIDs.contains(creatorID)
        let originalCount = creatorFollowerCounts[creatorID, default: 0]

        if wasFollowing {
            followedCreatorIDs.remove(creatorID)
            creatorFollowerCounts[creatorID] = max(0, originalCount - 1)
        } else {
            followedCreatorIDs.insert(creatorID)
            creatorFollowerCounts[creatorID] = originalCount + 1
        }

        guard let creatorProfileID = UUID(uuidString: creatorID) else {
            syncStatusMessage = wasFollowing ? "Creator removed from following." : "Creator added to following."
            return
        }

        do {
            try await contentService.setCreatorFollow(
                creatorProfileID: creatorProfileID,
                shouldFollow: !wasFollowing
            )
            syncStatusMessage = wasFollowing ? "Creator removed from following." : "Creator added to following."
            await refreshContentInteractionState()
        } catch {
            if wasFollowing {
                followedCreatorIDs.insert(creatorID)
            } else {
                followedCreatorIDs.remove(creatorID)
            }
            creatorFollowerCounts[creatorID] = originalCount
            syncStatusMessage = "Creator follow could not be updated: \(error.localizedDescription)"
        }
    }

    func toggleStudentFollow(authUserID: String) async {
        guard isAuthenticated else {
            syncStatusMessage = "Sign in before following students."
            return
        }

        guard currentAuthUserID?.uuidString != authUserID else {
            syncStatusMessage = "You cannot follow your own student profile."
            return
        }

        let wasFollowing = followedStudentIDs.contains(authUserID)
        let originalCount = studentFollowerCounts[authUserID, default: 0]

        if wasFollowing {
            followedStudentIDs.remove(authUserID)
            studentFollowerCounts[authUserID] = max(0, originalCount - 1)
        } else {
            followedStudentIDs.insert(authUserID)
            studentFollowerCounts[authUserID] = originalCount + 1
        }

        guard let targetUserID = UUID(uuidString: authUserID) else {
            syncStatusMessage = wasFollowing ? "Student removed from following." : "Student added to following."
            return
        }

        do {
            try await contentService.setStudentFollow(targetUserID: targetUserID, shouldFollow: !wasFollowing)
            syncStatusMessage = wasFollowing ? "Student removed from following." : "Student added to following."
            await refreshContentInteractionState()
        } catch {
            if wasFollowing {
                followedStudentIDs.insert(authUserID)
            } else {
                followedStudentIDs.remove(authUserID)
            }
            studentFollowerCounts[authUserID] = originalCount
            syncStatusMessage = "Student follow could not be updated: \(error.localizedDescription)"
        }
    }

    func toggleSavedContent(_ post: DashboardContentPost) async {
        guard isAuthenticated else {
            syncStatusMessage = "Sign in before saving content."
            return
        }

        let isMarketUpdate = post.kind == .marketUpdate
        let wasSaved = isSavedContent(post)

        if isMarketUpdate {
            if wasSaved {
                savedMarketUpdateIDs.remove(post.id)
            } else {
                savedMarketUpdateIDs.insert(post.id)
            }
        } else {
            if wasSaved {
                savedCreatorPostIDs.remove(post.id)
            } else {
                savedCreatorPostIDs.insert(post.id)
            }
        }

        guard let targetID = UUID(uuidString: post.id) else {
            syncStatusMessage = wasSaved ? "Content removed from saved." : "Content saved."
            return
        }

        do {
            try await contentService.setSavedContent(
                contentType: post.contentType,
                targetID: targetID,
                shouldSave: !wasSaved
            )
            if !wasSaved {
                await logInteraction(.save, for: post)
            }
            syncStatusMessage = wasSaved ? "Content removed from saved." : "Content saved."
            await refreshContentInteractionState()
        } catch {
            if isMarketUpdate {
                if wasSaved {
                    savedMarketUpdateIDs.insert(post.id)
                } else {
                    savedMarketUpdateIDs.remove(post.id)
                }
            } else {
                if wasSaved {
                    savedCreatorPostIDs.insert(post.id)
                } else {
                    savedCreatorPostIDs.remove(post.id)
                }
            }
            syncStatusMessage = "Saved content could not be updated: \(error.localizedDescription)"
        }
    }

    func logContentOpen(_ post: DashboardContentPost) async {
        guard isAuthenticated else { return }

        if let lastOpenedAt = lastOpenInteractionAtByPostID[post.id],
           Date().timeIntervalSince(lastOpenedAt) < 20 {
            return
        }

        lastOpenInteractionAtByPostID[post.id] = Date()
        let recorded = await logInteraction(.open, for: post)
        if !recorded {
            lastOpenInteractionAtByPostID.removeValue(forKey: post.id)
        }
    }

    func blockContent(_ post: DashboardContentPost) async {
        guard isAuthenticated else {
            syncStatusMessage = "Sign in before blocking content."
            return
        }

        guard let targetID = UUID(uuidString: post.id) else {
            blockedPostIDs.insert(post.id)
            syncStatusMessage = "Content hidden."
            return
        }

        blockedPostIDs.insert(post.id)
        do {
            try await contentService.setBlockedContent(contentType: post.contentType, targetID: targetID, shouldBlock: true)
            await logInteraction(.block, for: post)
            syncStatusMessage = "Content hidden."
            await refreshContentInteractionState()
        } catch {
            blockedPostIDs.remove(post.id)
            syncStatusMessage = "Content could not be blocked: \(error.localizedDescription)"
        }
    }

    func blockCreator(creatorID: String) async {
        guard isAuthenticated else {
            syncStatusMessage = "Sign in before blocking creators."
            return
        }

        guard let creatorProfileID = UUID(uuidString: creatorID) else {
            blockedCreatorIDs.insert(creatorID)
            syncStatusMessage = "Creator hidden from your feed."
            return
        }

        blockedCreatorIDs.insert(creatorID)

        do {
            try await contentService.setBlockedCreator(creatorProfileID: creatorProfileID, shouldBlock: true)
            if let representativePost = dashboardPosts
                .filter({ $0.creatorID == creatorID })
                .max(by: { ($0.publishedAt ?? .distantPast) < ($1.publishedAt ?? .distantPast) }) {
                await logInteraction(.block, for: representativePost)
            }
            syncStatusMessage = "Creator hidden from your feed."
            await refreshContentInteractionState()
        } catch {
            blockedCreatorIDs.remove(creatorID)
            syncStatusMessage = "Creator could not be blocked: \(error.localizedDescription)"
        }
    }

    func fetchPublicStudentProfile(authUserID: UUID) async -> PublicStudentProfile? {
        do {
            return try await contentService.fetchPublicStudentProfile(authUserID: authUserID)
        } catch {
            syncStatusMessage = "Student profile could not be loaded: \(error.localizedDescription)"
            return nil
        }
    }

    func fetchFollowingList(for authUserID: UUID, offset: Int = 0) async -> [FollowListEntry] {
        do {
            return try await contentService.fetchFollowingList(
                for: authUserID,
                offset: offset,
                limit: ContentPageSize.follows
            )
        } catch {
            syncStatusMessage = "Following could not be loaded: \(error.localizedDescription)"
            return []
        }
    }

    private var personalizationSnapshot: FeedPersonalizationSnapshot {
        FeedPersonalizationSnapshot(
            // Onboarding remodel (P4): the explicit 3-tap cold-start seed unions
            // with the tags inferred from the (optional) heavy profile, so a
            // brand-new base account still gets a topic-matched first feed.
            onboardingTags: DashboardContentStudio
                .inferredInterestTags(for: profile)
                .union(feedInterestSeed?.derivedTags ?? []),
            followedCreatorIDs: followedCreatorIDs,
            savedContentIDs: savedMarketUpdateIDs.union(savedCreatorPostIDs),
            likedPostIDs: Set(
                currentUserReactionsByPostID.compactMap { key, value in
                    value == .like ? key : nil
                }
            ),
            dislikedPostIDs: Set(
                currentUserReactionsByPostID.compactMap { key, value in
                    value == .dislike ? key : nil
                }
            ),
            blockedCreatorIDs: blockedCreatorIDs,
            blockedPostIDs: blockedPostIDs,
            interactions: contentInteractions
        )
    }

    @discardableResult
    private func logInteraction(_ type: ContentInteractionType, for post: DashboardContentPost) async -> Bool {
        let interaction = UserContentInteraction(
            id: UUID(),
            authUserID: authenticatedUserID?.uuidString,
            contentID: post.id,
            contentType: post.contentType,
            creatorID: post.creatorID,
            interactionType: type,
            tags: post.tags,
            recordedAt: Date()
        )

        contentInteractions.insert(interaction, at: 0)
        contentInteractions = Array(contentInteractions.prefix(300))

        guard let targetID = UUID(uuidString: post.id) else {
            return false
        }

        let creatorProfileID = post.creatorID.flatMap(UUID.init(uuidString:))

        do {
            try await contentService.logContentInteraction(
                type: type,
                contentType: post.contentType,
                targetID: targetID,
                creatorProfileID: creatorProfileID,
                tags: post.tags
            )
            return true
        } catch {
            contentInteractions.removeAll { $0.id == interaction.id }
            syncStatusMessage = "Interaction history could not be updated: \(error.localizedDescription)"
            return false
        }
    }

    func fetchStudentFollowers(for authUserID: UUID, offset: Int = 0) async -> [FollowListEntry] {
        do {
            return try await contentService.fetchStudentFollowers(
                for: authUserID,
                offset: offset,
                limit: ContentPageSize.follows
            )
        } catch {
            syncStatusMessage = "Followers could not be loaded: \(error.localizedDescription)"
            return []
        }
    }

    func fetchCreatorFollowers(for creatorProfileID: UUID, offset: Int = 0) async -> [FollowListEntry] {
        do {
            return try await contentService.fetchCreatorFollowers(
                for: creatorProfileID,
                offset: offset,
                limit: ContentPageSize.follows
            )
        } catch {
            syncStatusMessage = "Followers could not be loaded: \(error.localizedDescription)"
            return []
        }
    }

    func fetchStudentCommentActivity(for authUserID: UUID, offset: Int = 0) async -> [StudentCommentActivity] {
        do {
            return try await contentService.fetchStudentCommentActivity(
                for: authUserID,
                offset: offset,
                limit: ContentPageSize.postActivity
            )
        } catch {
            syncStatusMessage = "Comments could not be loaded: \(error.localizedDescription)"
            return []
        }
    }

    func fetchStudentRepostActivity(for authUserID: UUID, offset: Int = 0) async -> [StudentRepostActivity] {
        do {
            return try await contentService.fetchStudentRepostActivity(
                for: authUserID,
                offset: offset,
                limit: ContentPageSize.postActivity
            )
        } catch {
            syncStatusMessage = "Reposts could not be loaded: \(error.localizedDescription)"
            return []
        }
    }

    var majorCoverageSummary: String? {
        switch majorCoverageState {
        case .idle:
            return nil
        case .loading:
            return "Loading school-specific majors..."
        case .officialOverride:
            return "Official catalog majors are loaded for this school."
        case .schoolSpecificPrograms:
            return "School-specific major data is loaded from Supabase."
        case .nationalFallback:
            return "Showing national program data for this school."
        case .generalFallback:
            return "Showing general major suggestions."
        case .unavailable:
            return "No school-specific major data is available yet for this school."
        }
    }

    private func majorCoverageState(for source: SchoolMajorSource) -> MajorCoverageState {
        switch source {
        case .officialOverride:
            return .officialOverride
        case .schoolSpecificPrograms:
            return .schoolSpecificPrograms
        case .nationalFallback:
            return .nationalFallback
        case .generalFallback:
            return .generalFallback
        }
    }

    private func mergedUniqueValues(primary: [String], fallback: [String]) -> [String] {
        var seen = Set<String>()
        var ordered: [String] = []

        for value in primary + fallback {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                continue
            }

            let key = trimmed.lowercased()
            if seen.insert(key).inserted {
                ordered.append(trimmed)
            }
        }

        return ordered
    }

    private func mergedUniquePathOptions(
        primary: [AcademicPathOption],
        fallback: [AcademicPathOption]
    ) -> [AcademicPathOption] {
        var seen = Set<String>()
        var ordered: [AcademicPathOption] = []

        for option in primary + fallback {
            let trimmed = option.label.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                continue
            }

            let key = "\(option.type.rawValue)::\(trimmed.lowercased())"
            if seen.insert(key).inserted {
                ordered.append(
                    AcademicPathOption(
                        label: trimmed,
                        type: option.type,
                        source: option.source
                    )
                )
            }
        }

        return ordered
    }

    private func isKnownUSInstitution(named schoolName: String) -> Bool {
        let normalizedSchoolName = schoolName.lowercased()
        return schoolOptions.contains(where: { $0.lowercased() == normalizedSchoolName }) ||
            InstitutionDirectory.schools.contains(where: { $0.lowercased() == normalizedSchoolName })
    }

    private func defaultPathOptions(using majors: [String]) -> [AcademicPathOption] {
        mergedUniquePathOptions(
            primary: OnboardingOptions.pathOptions,
            fallback: majors.map {
                AcademicPathOption(label: $0, type: .major, source: "default-major-fallback")
            }
        )
    }

    private func schoolSpecificPathOptions(using majors: [String]) -> [AcademicPathOption] {
        majors.map {
            AcademicPathOption(
                label: "Alternative major in \($0)",
                type: .major,
                source: "derived-from-school-majors"
            )
        }
    }
}

private struct DirectPasswordGrantRequest: Encodable {
    let email: String
    let password: String
}

private struct DirectPasswordGrantResponse: Decodable {
    let accessToken: String
    let refreshToken: String
    let user: DirectPasswordGrantUser?

    private enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case user
    }

    var userID: UUID {
        user?.id ?? UUID()
    }

    var email: String? {
        user?.email
    }
}

private struct DirectPasswordGrantUser: Decodable {
    let id: UUID
    let email: String?
}

private struct DirectGoTrueErrorResponse: Decodable {
    let message: String?
    let errorDescription: String?

    private enum CodingKeys: String, CodingKey {
        case message
        case errorDescription = "error_description"
    }
}

private enum DirectAuthHTTPClient {
    static func performStudentLogin(
        authBaseURL: URL?,
        anonKey: String?,
        email: String,
        password: String,
        completion: @escaping @Sendable (Result<AuthenticatedUser, Error>) -> Void
    ) -> DirectStudentLoginRequest {
        guard
            let authBaseURL,
            let anonKey
        else {
            completion(.failure(AuthServiceError.remote("Pathivon could not prepare the authentication request.")))
            return DirectStudentLoginRequest(task: nil)
        }

        var components = URLComponents(url: authBaseURL.appendingPathComponent("token"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "grant_type", value: "password")
        ]

        guard let url = components?.url else {
            completion(.failure(AuthServiceError.remote("Pathivon could not prepare the authentication request.")))
            return DirectStudentLoginRequest(task: nil)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("auth-swift/0.0.0", forHTTPHeaderField: "X-Client-Info")
        request.setValue("2024-01-01", forHTTPHeaderField: "X-Supabase-Api-Version")
        request.httpShouldHandleCookies = false

        do {
            request.httpBody = try JSONEncoder().encode(DirectPasswordGrantRequest(email: email, password: password))
        } catch {
            completion(.failure(error))
            return DirectStudentLoginRequest(task: nil)
        }

        let finishBox = DirectStudentLoginFinishBox(completion: completion)
        let task = URLSession.shared.dataTask(with: request) { data, response, error in
            finishBox.finish {
                if let error {
                    throw error
                }

                guard let data, let response else {
                    throw AuthServiceError.remote("Pathivon received an empty authentication response.")
                }

                guard let httpResponse = response as? HTTPURLResponse else {
                    throw AuthServiceError.remote("Pathivon received an invalid authentication response.")
                }

                guard (200..<300).contains(httpResponse.statusCode) else {
                    let apiError = try? JSONDecoder().decode(DirectGoTrueErrorResponse.self, from: data)
                    let message = apiError?.errorDescription ?? apiError?.message ?? "Authentication failed with status \(httpResponse.statusCode)."
                    throw AuthServiceError.remote(message)
                }

                let decoded = try JSONDecoder().decode(DirectPasswordGrantResponse.self, from: data)
                return AuthenticatedUser(
                    id: decoded.userID,
                    email: decoded.email ?? email,
                    hasSession: true,
                    accessToken: decoded.accessToken,
                    refreshToken: decoded.refreshToken
                )
            }
        }
        let timeoutWorkItem = DispatchWorkItem {
            task.cancel()
            finishBox.finish {
                throw AuthServiceError.remote("Pathivon could not complete authentication in time. Check your connection and try again.")
            }
        }
        finishBox.timeoutWorkItem = timeoutWorkItem
        task.resume()
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 15, execute: timeoutWorkItem)
        return DirectStudentLoginRequest(task: task, timeoutWorkItem: timeoutWorkItem)
    }

    static func perform(request: URLRequest) async throws -> (Data, URLResponse) {
        try await withCheckedThrowingContinuation { continuation in
            let finishBox = DirectAuthFinishBox()
        let task = URLSession.shared.dataTask(with: request) { data, response, error in
                finishBox.finish(
                    continuation: continuation,
                    timer: finishBox.timer
                ) {
                    if let error {
                        throw error
                    }

                    guard let data, let response else {
                        throw AuthServiceError.remote("Pathivon received an empty authentication response.")
                    }

                    return (data, response)
                }
            }

            let timer = DispatchSource.makeTimerSource(queue: .global(qos: .userInitiated))
            timer.schedule(deadline: .now() + 15)
            timer.setEventHandler {
                task.cancel()
                finishBox.finish(
                    continuation: continuation,
                    timer: timer
                ) {
                    throw AuthServiceError.remote("Pathivon could not complete authentication in time. Check your connection and try again.")
                }
            }

            finishBox.timer = timer
            task.resume()
            timer.resume()
        }
    }
}

private final class DirectStudentLoginRequest: @unchecked Sendable {
    private let task: URLSessionDataTask?
    private let timeoutWorkItem: DispatchWorkItem?

    init(task: URLSessionDataTask?, timeoutWorkItem: DispatchWorkItem? = nil) {
        self.task = task
        self.timeoutWorkItem = timeoutWorkItem
    }

    func cancel() {
        task?.cancel()
        timeoutWorkItem?.cancel()
    }
}

private final class DirectStudentLoginFinishBox: @unchecked Sendable {
    private let lock = NSLock()
    private var hasFinished = false
    private let completion: @Sendable (Result<AuthenticatedUser, Error>) -> Void
    var timeoutWorkItem: DispatchWorkItem?

    init(completion: @escaping @Sendable (Result<AuthenticatedUser, Error>) -> Void) {
        self.completion = completion
    }

    func finish(_ result: () throws -> AuthenticatedUser) {
        lock.lock()
        defer { lock.unlock() }
        guard !hasFinished else { return }
        hasFinished = true
        timeoutWorkItem?.cancel()
        timeoutWorkItem = nil
        do {
            completion(.success(try result()))
        } catch {
            completion(.failure(error))
        }
    }
}

private final class DirectAuthFinishBox: @unchecked Sendable {
    private let lock = NSLock()
    private var hasFinished = false
    var timer: DispatchSourceTimer?

    func finish<T>(
        continuation: CheckedContinuation<T, Error>,
        timer: DispatchSourceTimer?,
        _ result: () throws -> T
    ) {
        lock.lock()
        defer { lock.unlock() }

        guard !hasFinished else { return }
        hasFinished = true
        timer?.cancel()
        self.timer = nil

        do {
            continuation.resume(returning: try result())
        } catch {
            continuation.resume(throwing: error)
        }
    }
}

private struct DeviceGuestIdentityStore {
    private let service = "com.projectgrad.pathivon.device"
    private let account = "guest-id"

    func guestDeviceID() -> UUID {
        if let existing = retrieve(), let uuid = UUID(uuidString: existing) {
            return uuid
        }

        let created = UUID()
        store(created.uuidString)
        return created
    }

    private func retrieve() -> String? {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne
        ]

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }

        return String(data: data, encoding: .utf8)
    }

    private func store(_ value: String) {
        let data = Data(value.utf8)
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account
        ]

        let attributes: [CFString: Any] = [
            kSecValueData: data
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData] = data
            SecItemAdd(addQuery as CFDictionary, nil)
        }
    }
}
