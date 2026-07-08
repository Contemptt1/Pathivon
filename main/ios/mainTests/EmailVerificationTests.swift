import XCTest
@testable import main

/// D12 email OTP verification (blueprint §3.2). Covers the two guarantees the
/// approval memo makes: server persistence stays inert until the
/// `school_email_verified_at` migration is approved and run, and the flow
/// never blocks sign-up/onboarding regardless of send/verify outcome.
final class SchoolEmailVerificationConfigTests: XCTestCase {

    func testServerPersistenceStaysOffUntilMigrationIsApplied() {
        XCTAssertFalse(
            SchoolEmailVerificationConfig.serverPersistenceEnabled,
            "The live migration is not approved — flipping this before school_email_verified_at exists in Supabase would break every profile upsert"
        )
    }
}

/// The live-send kill switch (2026-07-08 backup-push follow-up). The D12
/// approval memo scoped OTP delivery to local implementation only — this
/// flag is what actually keeps `sendEmailOTP`/`verifyEmailOTP` from reaching
/// Supabase on a real device/TestFlight build until a founder separately
/// approves flipping it.
final class EmailOTPConfigTests: XCTestCase {

    func testSendingDisabledByDefault() {
        XCTAssertFalse(
            EmailOTPConfig.sendingEnabled,
            "Live OTP sending must stay off until the founder separately approves shipping it"
        )
    }

    private func makeDisabledAuthService() -> SupabaseAuthService {
        let config = SupabaseConfig(url: URL(string: "https://example.supabase.co")!, anonKey: "test-anon-key")
        let client = SupabaseClientFactory.makeClient(config: config)
        return SupabaseAuthService(
            client: client,
            authBaseURL: config.url.appendingPathComponent("auth/v1"),
            anonKey: config.anonKey
        )
    }

    func testSendEmailOTPThrowsDisabledWithoutNetworkCall() async {
        let service = makeDisabledAuthService()
        do {
            try await service.sendEmailOTP(email: "student@example.edu")
            XCTFail("Expected sendEmailOTP to throw while EmailOTPConfig.sendingEnabled is false")
        } catch AuthServiceError.otpSendingDisabled {
            // Expected: the guard fires before any Supabase network call.
        } catch {
            XCTFail("Expected AuthServiceError.otpSendingDisabled, got \(error)")
        }
    }

    func testVerifyEmailOTPThrowsDisabledWithoutNetworkCall() async {
        let service = makeDisabledAuthService()
        do {
            try await service.verifyEmailOTP(email: "student@example.edu", code: "123456")
            XCTFail("Expected verifyEmailOTP to throw while EmailOTPConfig.sendingEnabled is false")
        } catch AuthServiceError.otpSendingDisabled {
            // Expected: the guard fires before any Supabase network call.
        } catch {
            XCTFail("Expected AuthServiceError.otpSendingDisabled, got \(error)")
        }
    }
}

/// End-to-end proof against the real (non-mock) auth service: with the
/// kill switch off, a real student sign-up never sends a live email and
/// never presents the verification cover.
@MainActor
final class AppSessionRealAuthEmailOTPGateTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "pathivon.tests.emailOTPGate.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testBeginEmailVerificationNeverPresentsSheetWithRealServiceWhileDisabled() async {
        let config = SupabaseConfig(url: URL(string: "https://example.supabase.co")!, anonKey: "test-anon-key")
        let client = SupabaseClientFactory.makeClient(config: config)
        let realAuthService = SupabaseAuthService(
            client: client,
            authBaseURL: config.url.appendingPathComponent("auth/v1"),
            anonKey: config.anonKey
        )
        let session = AppSession(defaults: defaults, authService: realAuthService)
        session.profile.schoolEmail = "student@example.edu"

        await session.beginEmailVerification()

        XCTAssertFalse(
            session.isPresentingEmailVerification,
            "The verification cover must not appear from a real send while EmailOTPConfig.sendingEnabled is false"
        )
        XCTAssertNil(session.emailVerificationResendAvailableAt)
        XCTAssertNil(session.profile.schoolEmailVerifiedAt)
    }
}

final class StudentProfileEmailVerificationCodableTests: XCTestCase {

    func testNewProfilesStartUnverified() {
        XCTAssertNil(StudentProfile.sample.schoolEmailVerifiedAt)
    }

    #if DEBUG
    func testDebugAutoLoginStudentStartsUnverified() {
        XCTAssertNil(
            StudentProfile.debugAutoLoginStudent.schoolEmailVerifiedAt,
            "Debug session state should not silently pre-verify — the -PathivonDebugEmailVerification hook is how screenshots reach that state"
        )
    }
    #endif

    func testCodableRoundTripPreservesVerifiedTimestamp() throws {
        var profile = StudentProfile.sample
        let verifiedAt = Date(timeIntervalSince1970: 1_800_000_000)
        profile.schoolEmailVerifiedAt = verifiedAt

        let data = try JSONEncoder().encode(profile)
        let decoded = try JSONDecoder().decode(StudentProfile.self, from: data)

        XCTAssertEqual(decoded.schoolEmailVerifiedAt, verifiedAt)
    }

    func testDecodingToleratesSnapshotsWithoutTheField() throws {
        // Mirrors what a live Supabase select(*) returns today: the column
        // doesn't exist yet, so it's simply absent from the payload.
        let data = try JSONEncoder().encode(StudentProfile.sample)
        var json = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        json.removeValue(forKey: "schoolEmailVerifiedAt")
        let strippedData = try JSONSerialization.data(withJSONObject: json)

        let decoded = try JSONDecoder().decode(StudentProfile.self, from: strippedData)
        XCTAssertNil(decoded.schoolEmailVerifiedAt)
    }
}

@MainActor
final class AppSessionEmailVerificationTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        // A unique suite per test, not a shared/reused name: UserDefaults
        // caches suite instances in-process, so removePersistentDomain on a
        // reused name is unreliable for isolation between test methods.
        suiteName = "pathivon.tests.emailVerification.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testFailedSendNeverPresentsTheSheet() async {
        let auth = MockAuthService()
        auth.sendOTPResult = .failure(AuthServiceError.remote("simulated send failure"))
        let session = AppSession(defaults: defaults, authService: auth)
        session.profile.schoolEmail = "student@example.edu"

        await session.beginEmailVerification()

        XCTAssertFalse(
            session.isPresentingEmailVerification,
            "A failed OTP send must never force the verification screen open — sign-up stays unaffected"
        )
        XCTAssertNil(session.profile.schoolEmailVerifiedAt)
    }

    func testSuccessfulSendPresentsSheetAndStartsCooldown() async {
        let auth = MockAuthService()
        let session = AppSession(defaults: defaults, authService: auth)
        session.profile.schoolEmail = "student@example.edu"

        await session.beginEmailVerification()

        XCTAssertTrue(session.isPresentingEmailVerification)
        XCTAssertEqual(auth.sendOTPCallCount, 1)
        XCTAssertNotNil(session.emailVerificationResendAvailableAt)
    }

    func testWrongCodeShowsErrorAndStaysOnScreen() async {
        let auth = MockAuthService()
        auth.verifyOTPResult = .failure(AuthServiceError.remote("invalid code"))
        let session = AppSession(defaults: defaults, authService: auth)
        session.profile.schoolEmail = "student@example.edu"
        session.isPresentingEmailVerification = true

        await session.submitEmailVerificationCode("000000")

        XCTAssertNotNil(session.emailVerificationErrorMessage)
        XCTAssertTrue(
            session.isPresentingEmailVerification,
            "An invalid code stays on-screen for retry rather than silently dismissing"
        )
        XCTAssertNil(session.profile.schoolEmailVerifiedAt)
    }

    func testCorrectCodeCompletesVerificationAndDismisses() async {
        let auth = MockAuthService()
        let session = AppSession(defaults: defaults, authService: auth)
        session.profile.schoolEmail = "student@example.edu"
        session.isPresentingEmailVerification = true

        await session.submitEmailVerificationCode("123456")

        XCTAssertFalse(session.isPresentingEmailVerification)
        XCTAssertNotNil(session.profile.schoolEmailVerifiedAt)
        XCTAssertNil(session.emailVerificationErrorMessage)
        XCTAssertEqual(auth.verifyOTPCallCount, 1)
    }

    func testSkipDismissesWithoutMarkingVerified() {
        let auth = MockAuthService()
        let session = AppSession(defaults: defaults, authService: auth)
        session.isPresentingEmailVerification = true
        session.emailVerificationErrorMessage = "stale error"

        session.skipEmailVerification()

        XCTAssertFalse(session.isPresentingEmailVerification)
        XCTAssertNil(session.emailVerificationErrorMessage)
        XCTAssertNil(session.profile.schoolEmailVerifiedAt, "Skipping never marks the email verified")
    }
}

private final class MockAuthService: AuthServicing, @unchecked Sendable {
    var sendOTPResult: Result<Void, Error> = .success(())
    var verifyOTPResult: Result<Void, Error> = .success(())
    private(set) var sendOTPCallCount = 0
    private(set) var verifyOTPCallCount = 0

    func restoreSession() async throws -> AuthenticatedUser? { nil }

    func signUp(email: String, password: String) async throws -> AuthenticatedUser {
        AuthenticatedUser(id: UUID(), email: email, hasSession: true, accessToken: "token", refreshToken: "refresh")
    }

    func signIn(email: String, password: String) async throws -> AuthenticatedUser {
        AuthenticatedUser(id: UUID(), email: email, hasSession: true, accessToken: "token", refreshToken: "refresh")
    }

    func activateSession(accessToken: String, refreshToken: String) async throws {}
    func signOut() async throws {}
    func clearPersistedSession() async {}

    func sendEmailOTP(email: String) async throws {
        sendOTPCallCount += 1
        if case .failure(let error) = sendOTPResult { throw error }
    }

    func verifyEmailOTP(email: String, code: String) async throws {
        verifyOTPCallCount += 1
        if case .failure(let error) = verifyOTPResult { throw error }
    }
}
