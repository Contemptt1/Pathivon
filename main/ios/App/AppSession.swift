import Combine
import Foundation
import Supabase

@MainActor
final class AppSession: ObservableObject {
    enum MajorCoverageState {
        case idle
        case loading
        case officialOverride
        case schoolSpecificPrograms
        case nationalFallback
        case generalFallback
        case unavailable
    }

    enum ScenarioDisplayMode: Equatable {
        case live
        case saved(UUID)
    }

    private enum StorageKeys {
        static let session = "pathivon.session"
    }

    private let defaults: UserDefaults
    private let authService: AuthServicing
    private let profileService: ProfileServicing
    private let lookupService: LookupServicing
    private let contentService: ContentServicing
    private let officialProgramsService: OfficialProgramsServicing
    private let scenarioEngine = PathScenarioEngine()
    private let supabaseProjectHost: String?
    private var authenticatedUserID: UUID?
    private var defaultMajorOptions = OnboardingOptions.majors
    private var schoolSpecificMajorCache: [String: [String]] = [:]
    private var schoolSpecificPathCache: [String: [AcademicPathOption]] = [:]
    private var schoolSpecificMajorCoverageCache: [String: MajorCoverageState] = [:]
    private var lastPersistedRecommendationSignature: String?

    @Published var isAuthenticated = false
    @Published var isOnboarded = false
    @Published var profile = StudentProfile.sample
    @Published var authErrorMessage: String?
    @Published var syncStatusMessage: String?
    @Published var schoolOptions = OnboardingOptions.schools
    @Published var majorOptions = OnboardingOptions.majors
    @Published var pathOptions = OnboardingOptions.pathOptions
    @Published var majorCoverageState: MajorCoverageState = .idle
    @Published var currentScenario: PathScenario?
    @Published var savedScenarios: [SavedPathScenario] = []
    @Published var recommendationRuns: [RecommendationRun] = []
    @Published var scenarioDisplayMode: ScenarioDisplayMode = .live
    @Published var selectedRecommendationRunID: UUID?
    @Published var isPersistingProfile = false
    @Published var isResolvingRoute = false
    @Published var dashboardCreators: [DashboardCreatorProfile] = DashboardContentStudio.seededCreators
    @Published var dashboardPosts: [DashboardContentPost] = DashboardContentStudio.seededPosts
    @Published var followedCreatorIDs: Set<String> = []
    @Published var followedStudentIDs: Set<String> = []
    @Published var savedMarketUpdateIDs: Set<String> = []
    @Published var savedCreatorPostIDs: Set<String> = []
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
    @Published var creatorApplication: CreatorApplicationSummary?
    @Published var adminStatus: AdminStatus?
    @Published var pendingCreatorPosts: [AdminPendingCreatorPost] = []
    @Published var contentReports: [AdminContentReport] = []
    @Published var creatorAccessRequests: [AdminCreatorAccessRequest] = []
    @Published var isSubmittingCreatorApplication = false
    @Published var isSubmittingCreatorAccessRequest = false
    @Published var isSubmittingCreatorPost = false
    @Published var isPersistingCreatorProfile = false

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

    private var liveScenario: PathScenario?

    init(
        defaults: UserDefaults = .standard,
        authService: AuthServicing? = nil
    ) {
        self.defaults = defaults
        if let authService {
            self.authService = authService
            self.profileService = DemoProfileService()
            self.lookupService = DemoLookupService()
            self.contentService = DemoContentService()
            self.officialProgramsService = DemoOfficialProgramsService()
            self.supabaseProjectHost = nil
        } else {
            do {
                let config = try SupabaseConfig.loadFromBundle()
                let client = SupabaseClient(
                    supabaseURL: config.url,
                    supabaseKey: config.anonKey
                )
                self.authService = SupabaseAuthService(client: client)
                self.profileService = SupabaseProfileService(client: client)
                self.lookupService = SupabaseLookupService(client: client)
                self.contentService = SupabaseContentService(client: client)
                self.officialProgramsService = CollegeScorecardProgramsService()
                self.supabaseProjectHost = config.projectHost
                self.syncStatusMessage = "Cloud profile sync ready."
            } catch {
                self.authService = DemoAuthService(
                    errorMessage: error.localizedDescription
                )
                self.profileService = DemoProfileService()
                self.lookupService = DemoLookupService()
                self.contentService = DemoContentService()
                self.officialProgramsService = DemoOfficialProgramsService()
                self.supabaseProjectHost = nil
                self.authErrorMessage = error.localizedDescription
                self.syncStatusMessage = "Using local-only profile storage."
            }
        }
        restore()
        refreshScenario()
        Task {
            await refreshLookups()
            await refreshDashboardContent()
            await refreshAdminStatus()
        }
    }

    func signUp(email: String, password: String, schoolName: String, dateOfBirth: Date) async throws {
        isResolvingRoute = true
        defer { isResolvingRoute = false }
        let user = try await authService.signUp(email: email, password: password)
        authenticatedUserID = user.id
        lastPersistedRecommendationSignature = nil
        selectedRecommendationRunID = nil
        profile = StudentProfile.sample
        profile.schoolEmail = user.email
        profile.dateOfBirth = dateOfBirth
        profile.school = schoolName
        profile.verifiedSchoolName = schoolName
        profile.isSchoolVerified = SchoolDirectory.isVerifiedSchoolEmail(
            email: user.email,
            schoolName: schoolName
        )
        isOnboarded = false
        isAuthenticated = user.hasSession
        authErrorMessage = user.hasSession
            ? nil
            : "Check your email to confirm your account, then log in."
        if user.hasSession {
            do {
                try await profileService.saveProfile(profile, isOnboarded: isOnboarded, for: user.id)
                syncStatusMessage = "Profile synced to Supabase."
            } catch {
                syncStatusMessage = "Supabase connected, but initial profile sync failed."
            }
        }
        await refreshMajors(for: schoolName)
        await refreshDashboardContent()
        await refreshCreatorApplication()
        await refreshAdminStatus()
        refreshScenario()
        await refreshSavedScenarios()
        await refreshRecommendationRuns()
        persist()
    }

    func logIn(email: String, password: String) async throws {
        isResolvingRoute = true
        defer { isResolvingRoute = false }
        let user = try await authService.signIn(email: email, password: password)
        authenticatedUserID = user.id
        lastPersistedRecommendationSignature = nil
        selectedRecommendationRunID = nil
        profile = StudentProfile.sample
        profile.schoolEmail = user.email
        isOnboarded = false
        isAuthenticated = user.hasSession
        authErrorMessage = nil
        do {
            if let remoteProfile = try await profileService.fetchProfile(for: user.id) {
                profile = remoteProfile.profile
                isOnboarded = remoteProfile.isOnboarded
                syncStatusMessage = "Profile loaded from Supabase."
            } else {
                syncStatusMessage = "Signed in. No cloud profile found yet."
            }
        } catch {
            syncStatusMessage = "Signed in. Run the Supabase profile schema SQL to enable cloud profile sync."
        }
        await refreshLookups()
        await refreshDashboardContent()
        await refreshCreatorApplication()
        await refreshAdminStatus()
        refreshScenario()
        await refreshSavedScenarios()
        await refreshRecommendationRuns()
        persist()
    }

    func logInNonStudent(email: String, password: String) async throws {
        try await logIn(email: email, password: password)

        if creatorApplication == nil {
            _ = await claimApprovedCreatorAccess(contactEmail: email)
        }

        guard isCreatorSession else {
            await signOut()
            throw AuthServiceError.remote("This account is not approved for non-student Pathivon access yet.")
        }
    }

    func signUpNonStudent(email: String, password: String) async throws {
        isResolvingRoute = true
        defer { isResolvingRoute = false }
        let user = try await authService.signUp(email: email, password: password)
        authenticatedUserID = user.id
        lastPersistedRecommendationSignature = nil
        selectedRecommendationRunID = nil
        profile = StudentProfile.sample
        profile.schoolEmail = user.email
        isOnboarded = false
        isAuthenticated = user.hasSession
        authErrorMessage = user.hasSession
            ? nil
            : "Check your email to confirm your non-student account, then sign in."

        await refreshLookups()
        await refreshDashboardContent()
        await refreshAdminStatus()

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
        refreshScenario()
        persist()
        isPersistingProfile = true
        defer { isPersistingProfile = false }

        await refreshMajors(for: profile.school)
        isOnboarded = profile.hasCompletedOnboarding
        let didPersist = await persistProfileToSupabase()

        guard didPersist else {
            return
        }

        await persistRecommendationRunIfNeeded(source: .onboarding)
        persist()
    }

    func completeAccountSetup(username: String, preferredName: String, avatarImageData: Data?) async {
        profile.username = Self.normalizedUsername(from: username)
        profile.preferredName = preferredName.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.avatarImageData = avatarImageData
        refreshScenario()
        persist()
        isPersistingProfile = true
        defer { isPersistingProfile = false }
        let didPersist = await persistProfileToSupabase()
        guard didPersist else {
            return
        }

        await persistRecommendationRunIfNeeded(source: .accountSetup)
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
        isOnboarded = profile.hasCompletedOnboarding
        refreshScenario()
        persist()
        Task {
            await refreshMajors(for: profile.school)
            let didPersist = await persistProfileToSupabase()
            guard didPersist else {
                return
            }

            await persistRecommendationRunIfNeeded(source: .profileUpdate)
        }
    }

    func signOut() async {
        try? await authService.signOut()
        authenticatedUserID = nil
        lastPersistedRecommendationSignature = nil
        isAuthenticated = false
        liveScenario = nil
        currentScenario = nil
        scenarioDisplayMode = .live
        savedScenarios = []
        recommendationRuns = []
        selectedRecommendationRunID = nil
        creatorApplication = nil
        adminStatus = nil
        pendingCreatorPosts = []
        contentReports = []
        creatorAccessRequests = []
        followedCreatorIDs = []
        followedStudentIDs = []
        savedMarketUpdateIDs = []
        savedCreatorPostIDs = []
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
        syncStatusMessage = supabaseProjectHost == nil
            ? "Using local-only profile storage."
            : "Signed out. Cloud profile sync paused."
        persist()
    }

    func resetDemoState() {
        authenticatedUserID = nil
        lastPersistedRecommendationSignature = nil
        isAuthenticated = false
        isOnboarded = false
        profile = .sample
        liveScenario = nil
        currentScenario = nil
        scenarioDisplayMode = .live
        savedScenarios = []
        recommendationRuns = []
        selectedRecommendationRunID = nil
        creatorApplication = nil
        adminStatus = nil
        pendingCreatorPosts = []
        contentReports = []
        creatorAccessRequests = []
        followedCreatorIDs = []
        followedStudentIDs = []
        savedMarketUpdateIDs = []
        savedCreatorPostIDs = []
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

    private func restore() {
        guard
            let data = defaults.data(forKey: StorageKeys.session),
            let snapshot = try? JSONDecoder().decode(SessionSnapshot.self, from: data)
        else {
            return
        }

        // Require a fresh login on launch while retaining the prototype profile state.
        isAuthenticated = false
        isOnboarded = snapshot.isOnboarded
        profile = snapshot.profile
        refreshScenario()
    }

    func setAuthError(_ message: String?) {
        authErrorMessage = message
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
                refreshScenario()
                await refreshSavedScenarios()
                await refreshRecommendationRuns()
                await persistRecommendationRunIfNeeded(source: .resync)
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
                refreshScenario()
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
        refreshScenario()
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
            refreshScenario()
        }
    }

    private func refreshDashboardContent() async {
        do {
            let payload = try await contentService.fetchDashboardContent()
            dashboardCreators = payload.creators.isEmpty ? DashboardContentStudio.seededCreators : payload.creators
            dashboardPosts = payload.posts.isEmpty ? DashboardContentStudio.seededPosts : payload.posts
        } catch {
            dashboardCreators = DashboardContentStudio.seededCreators
            dashboardPosts = DashboardContentStudio.seededPosts
        }

        await refreshContentInteractionState()
    }

    private func refreshContentInteractionState() async {
        guard isAuthenticated else {
            followedCreatorIDs = []
            followedStudentIDs = []
            savedMarketUpdateIDs = []
            savedCreatorPostIDs = []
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
            return
        }

        do {
            let interactionState = try await contentService.fetchInteractionState()
            followedCreatorIDs = interactionState.followedCreatorIDs
            followedStudentIDs = interactionState.followedStudentIDs
            savedMarketUpdateIDs = interactionState.savedMarketUpdateIDs
            savedCreatorPostIDs = interactionState.savedCreatorPostIDs
            creatorFollowerCounts = interactionState.followerCountsByCreatorID
            studentFollowerCounts = interactionState.followerCountsByStudentID
            userFollowingCounts = interactionState.followingCountsByUserID
            commentCountsByPostID = interactionState.commentCountsByPostID
            likeCountsByPostID = interactionState.likeCountsByPostID
            dislikeCountsByPostID = interactionState.dislikeCountsByPostID
            currentUserReactionsByPostID = interactionState.currentUserReactionsByPostID
            repostCountsByPostID = interactionState.repostCountsByPostID
            currentUserRepostedPostIDs = interactionState.currentUserRepostedPostIDs
        } catch {
            followedCreatorIDs = []
            followedStudentIDs = []
            savedMarketUpdateIDs = []
            savedCreatorPostIDs = []
            creatorFollowerCounts = [:]
            studentFollowerCounts = [:]
            userFollowingCounts = [:]
            commentCountsByPostID = [:]
            likeCountsByPostID = [:]
            dislikeCountsByPostID = [:]
            currentUserReactionsByPostID = [:]
            repostCountsByPostID = [:]
            currentUserRepostedPostIDs = []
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
            let comments = try await contentService.fetchComments(for: creatorPostID)
            commentsByPostID[post.id] = comments
            commentCountsByPostID[post.id] = comments.count
        } catch {
            commentsByPostID[post.id] = []
            syncStatusMessage = "Comments could not be loaded: \(error.localizedDescription)"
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

        let contentType = isMarketUpdate ? "market_update" : "creator_post"

        do {
            try await contentService.setSavedContent(
                contentType: contentType,
                targetID: targetID,
                shouldSave: !wasSaved
            )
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

    func fetchPublicStudentProfile(authUserID: UUID) async -> PublicStudentProfile? {
        do {
            return try await contentService.fetchPublicStudentProfile(authUserID: authUserID)
        } catch {
            syncStatusMessage = "Student profile could not be loaded: \(error.localizedDescription)"
            return nil
        }
    }

    func fetchFollowingList(for authUserID: UUID) async -> [FollowListEntry] {
        do {
            return try await contentService.fetchFollowingList(for: authUserID)
        } catch {
            syncStatusMessage = "Following could not be loaded: \(error.localizedDescription)"
            return []
        }
    }

    func fetchStudentFollowers(for authUserID: UUID) async -> [FollowListEntry] {
        do {
            return try await contentService.fetchStudentFollowers(for: authUserID)
        } catch {
            syncStatusMessage = "Followers could not be loaded: \(error.localizedDescription)"
            return []
        }
    }

    func fetchCreatorFollowers(for creatorProfileID: UUID) async -> [FollowListEntry] {
        do {
            return try await contentService.fetchCreatorFollowers(for: creatorProfileID)
        } catch {
            syncStatusMessage = "Followers could not be loaded: \(error.localizedDescription)"
            return []
        }
    }

    func fetchStudentCommentActivity(for authUserID: UUID) async -> [StudentCommentActivity] {
        do {
            return try await contentService.fetchStudentCommentActivity(for: authUserID)
        } catch {
            syncStatusMessage = "Comments could not be loaded: \(error.localizedDescription)"
            return []
        }
    }

    func fetchStudentRepostActivity(for authUserID: UUID) async -> [StudentRepostActivity] {
        do {
            return try await contentService.fetchStudentRepostActivity(for: authUserID)
        } catch {
            syncStatusMessage = "Reposts could not be loaded: \(error.localizedDescription)"
            return []
        }
    }

    func saveCurrentScenario() async {
        guard
            let authenticatedUserID,
            let currentScenario
        else {
            syncStatusMessage = "Sign in and finish onboarding before saving a scenario."
            return
        }

        do {
            let savedScenario = scenarioEngine.makeSavedScenario(from: currentScenario, profile: profile)
            try await profileService.saveScenario(savedScenario, for: authenticatedUserID)
            await refreshSavedScenarios()
            syncStatusMessage = "Scenario saved to Supabase."
        } catch {
            syncStatusMessage = "The scenario could not be saved."
        }
    }

    func openSavedScenario(_ savedScenario: SavedPathScenario) {
        currentScenario = savedScenario.scenario
        scenarioDisplayMode = .saved(savedScenario.id)
        syncStatusMessage = "Viewing saved scenario from \(Self.savedScenarioDateFormatter.string(from: savedScenario.createdAt))."
    }

    func returnToLiveScenario() {
        scenarioDisplayMode = .live
        currentScenario = liveScenario
        syncStatusMessage = "Showing your current live recommendation."
    }

    func selectRecommendationRunForComparison(_ run: RecommendationRun) {
        selectedRecommendationRunID = run.id
        syncStatusMessage = "Compare is now focused on the \(run.primaryPathLabel) run from \(Self.savedScenarioDateFormatter.string(from: run.createdAt))."
    }

    private func refreshSavedScenarios() async {
        guard let authenticatedUserID else {
            savedScenarios = []
            return
        }

        do {
            savedScenarios = try await profileService.fetchSavedScenarios(for: authenticatedUserID)
        } catch {
            savedScenarios = []
        }
    }

    private func refreshRecommendationRuns() async {
        guard let authenticatedUserID else {
            recommendationRuns = []
            return
        }

        do {
            recommendationRuns = try await profileService.fetchRecommendationRuns(for: authenticatedUserID)
        } catch {
            recommendationRuns = []
        }
    }

    private func refreshScenario() {
        let generatedScenario = scenarioEngine.generateScenario(
            for: profile,
            availableMajors: majorOptions,
            availablePaths: pathOptions
        )
        liveScenario = generatedScenario

        if case .live = scenarioDisplayMode {
            currentScenario = generatedScenario
        }
    }

    private func persistRecommendationRunIfNeeded(source: RecommendationRunSource) async {
        guard
            let authenticatedUserID,
            let scenario = liveScenario,
            profile.hasCompletedOnboarding
        else {
            return
        }

        let signature = recommendationSignature(for: scenario)
        guard signature != lastPersistedRecommendationSignature else {
            return
        }

        do {
            try await profileService.saveRecommendationRun(
                profile: profile,
                scenario: scenario,
                source: source,
                for: authenticatedUserID
            )
            lastPersistedRecommendationSignature = signature
            await refreshRecommendationRuns()
        } catch {
            syncStatusMessage = "Profile synced, but recommendation history could not be stored."
        }
    }

    private func recommendationSignature(for scenario: PathScenario) -> String {
        [
            profile.school,
            profile.academicStartingPoint?.rawValue ?? "",
            profile.standing,
            profile.currentMajorValue,
            profile.alternateMajor,
            profile.alternatePathType.rawValue,
            profile.additionalPaths.joined(separator: "|"),
            profile.additionalPathTypes.map(\.rawValue).joined(separator: "|"),
            profile.graduationYear,
            profile.primaryGoal,
            profile.preferredLocationState,
            profile.preferredLocationCity,
            profile.willingToRelocate?.rawValue ?? "",
            profile.costSensitivity?.rawValue ?? "",
            scenario.primaryRecommendation.label,
            scenario.primaryRecommendation.summary,
            String(scenario.primaryRecommendation.scores.total),
            scenario.backupRecommendation?.label ?? "",
            scenario.confidenceLabel,
            String(scenario.confidenceValue),
            scenario.comparison.summary
        ]
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        .joined(separator: "|")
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

    private static let savedScenarioDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
}
