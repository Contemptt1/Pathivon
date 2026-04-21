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

    private enum StorageKeys {
        static let session = "pathivon.session"
    }

    private let defaults: UserDefaults
    private let authService: AuthServicing
    private let profileService: ProfileServicing
    private let lookupService: LookupServicing
    private let officialProgramsService: OfficialProgramsServicing
    private let scenarioEngine = PathScenarioEngine()
    private let supabaseProjectHost: String?
    private var authenticatedUserID: UUID?
    private var defaultMajorOptions = OnboardingOptions.majors
    private var schoolSpecificMajorCache: [String: [String]] = [:]
    private var schoolSpecificPathCache: [String: [AcademicPathOption]] = [:]
    private var schoolSpecificMajorCoverageCache: [String: MajorCoverageState] = [:]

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
    @Published var isPersistingProfile = false
    @Published var isResolvingRoute = false

    init(
        defaults: UserDefaults = .standard,
        authService: AuthServicing? = nil
    ) {
        self.defaults = defaults
        if let authService {
            self.authService = authService
            self.profileService = DemoProfileService()
            self.lookupService = DemoLookupService()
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
                self.officialProgramsService = CollegeScorecardProgramsService()
                self.supabaseProjectHost = config.projectHost
                self.syncStatusMessage = "Cloud profile sync ready."
            } catch {
                self.authService = DemoAuthService(
                    errorMessage: error.localizedDescription
                )
                self.profileService = DemoProfileService()
                self.lookupService = DemoLookupService()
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
        }
    }

    func signUp(email: String, password: String, schoolName: String, dateOfBirth: Date) async throws {
        isResolvingRoute = true
        defer { isResolvingRoute = false }
        let user = try await authService.signUp(email: email, password: password)
        authenticatedUserID = user.id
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
        refreshScenario()
        await refreshSavedScenarios()
        persist()
    }

    func logIn(email: String, password: String) async throws {
        isResolvingRoute = true
        defer { isResolvingRoute = false }
        let user = try await authService.signIn(email: email, password: password)
        authenticatedUserID = user.id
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
        refreshScenario()
        await refreshSavedScenarios()
        persist()
    }

    func finishOnboarding(with profile: StudentProfile) async {
        self.profile = profile
        refreshScenario()
        persist()
        isPersistingProfile = true
        defer { isPersistingProfile = false }

        await refreshMajors(for: profile.school)
        let didPersist = await persistProfileToSupabase()

        guard didPersist else {
            return
        }

        isOnboarded = profile.hasCompletedOnboarding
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
        _ = await persistProfileToSupabase()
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
            _ = await persistProfileToSupabase()
        }
    }

    func signOut() async {
        try? await authService.signOut()
        authenticatedUserID = nil
        isAuthenticated = false
        savedScenarios = []
        syncStatusMessage = supabaseProjectHost == nil
            ? "Using local-only profile storage."
            : "Signed out. Cloud profile sync paused."
        persist()
    }

    func resetDemoState() {
        authenticatedUserID = nil
        isAuthenticated = false
        isOnboarded = false
        profile = .sample
        currentScenario = nil
        savedScenarios = []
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

        guard let authenticatedUserID else {
            syncStatusMessage = "Lookup data refreshed. Sign in to sync profile data."
            return
        }

        do {
            if let remoteProfile = try await profileService.fetchProfile(for: authenticatedUserID) {
                profile = remoteProfile.profile
                isOnboarded = remoteProfile.isOnboarded
                refreshScenario()
                await refreshSavedScenarios()
                persist()
                syncStatusMessage = "Profile and lookup data refreshed from Supabase."
            } else {
                syncStatusMessage = "Lookup data refreshed. No cloud profile row found yet."
            }
        } catch {
            syncStatusMessage = "Lookup data refreshed, but profile sync failed."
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

    private func refreshScenario() {
        currentScenario = scenarioEngine.generateScenario(
            for: profile,
            availableMajors: majorOptions,
            availablePaths: pathOptions
        )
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
