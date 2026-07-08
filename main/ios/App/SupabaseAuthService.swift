import Foundation
import OSLog
import Supabase

private let authServiceLogger = Logger(subsystem: "com.projectgrad.pathivon", category: "AuthService")

enum PathivonAuthStorage {
    static let sessionKey = "com.projectgrad.pathivon.auth.session"
}

// MARK: — D12 email OTP verification: live-send gate
//
// Mirrors PaywallConfig.purchasesEnabled / SchoolEmailVerificationConfig
// .serverPersistenceEnabled: default OFF, flips only on a separate founder
// decision. While false, sendEmailOTP/verifyEmailOTP never reach Supabase —
// they fail closed before any network call. AppSession.beginEmailVerification()
// only presents the verification cover after a successful send, so a
// disabled flag also keeps that screen from ever appearing for a real
// sign-up; the flow stays non-blocking either way (see AppSession.swift).
// DEBUG screenshot hooks (-PathivonDebugEmailVerification /
// -PathivonDebugAutoVerifyEmailOTP) bypass this service entirely and are
// unaffected by this flag.
enum EmailOTPConfig {
    static let sendingEnabled = false
}

enum SupabaseClientFactory {
    static func makeClient(config: SupabaseConfig) -> SupabaseClient {
        SupabaseClient(
            supabaseURL: config.url,
            supabaseKey: config.anonKey,
            options: SupabaseClientOptions(
                auth: .init(
                    storage: AuthClient.Configuration.defaultLocalStorage,
                    storageKey: PathivonAuthStorage.sessionKey,
                    autoRefreshToken: true
                )
            )
        )
    }
}

struct AuthenticatedUser: Sendable {
    let id: UUID
    let email: String
    let hasSession: Bool
    let accessToken: String?
    let refreshToken: String?
}

protocol AuthServicing: Sendable {
    func restoreSession() async throws -> AuthenticatedUser?
    func signUp(email: String, password: String) async throws -> AuthenticatedUser
    func signIn(email: String, password: String) async throws -> AuthenticatedUser
    func activateSession(accessToken: String, refreshToken: String) async throws
    func signOut() async throws
    func clearPersistedSession() async
    /// D12: sends a 6-digit email OTP to an already-registered address.
    /// `shouldCreateUser` is false — this never creates an account, only
    /// re-proves ownership of one that already exists.
    func sendEmailOTP(email: String) async throws
    /// D12: confirms the 6-digit code sent by `sendEmailOTP`.
    func verifyEmailOTP(email: String, code: String) async throws
}

final class SupabaseAuthService: AuthServicing, @unchecked Sendable {
    private let client: SupabaseClient
    private let authBaseURL: URL
    private let anonKey: String
    private let urlSession: URLSession
    private let localStorage: any AuthLocalStorage
    private let storageKey: String
    private let clientInfoHeader = "auth-swift/0.0.0"
    private let apiVersionHeader = "2024-01-01"
    private var checkpointSink: (@Sendable (String) -> Void)?

    init(config: SupabaseConfig) {
        self.client = SupabaseClientFactory.makeClient(config: config)
        self.authBaseURL = config.url.appendingPathComponent("auth/v1")
        self.anonKey = config.anonKey
        self.localStorage = AuthClient.Configuration.defaultLocalStorage
        self.storageKey = PathivonAuthStorage.sessionKey
        let configuration = URLSessionConfiguration.ephemeral
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 15
        self.urlSession = URLSession(configuration: configuration)
    }

    init(
        client: SupabaseClient,
        authBaseURL: URL,
        anonKey: String,
        urlSession: URLSession? = nil,
        localStorage: (any AuthLocalStorage)? = nil,
        storageKey: String = PathivonAuthStorage.sessionKey
    ) {
        self.client = client
        self.authBaseURL = authBaseURL
        self.anonKey = anonKey
        self.localStorage = localStorage ?? AuthClient.Configuration.defaultLocalStorage
        self.storageKey = storageKey
        if let urlSession {
            self.urlSession = urlSession
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.waitsForConnectivity = false
            configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            configuration.timeoutIntervalForRequest = 15
            configuration.timeoutIntervalForResource = 15
            self.urlSession = URLSession(configuration: configuration)
        }
    }

    convenience init() throws {
        try self.init(config: SupabaseConfig.loadFromBundle())
    }

    func setCheckpointSink(_ sink: @escaping @Sendable (String) -> Void) {
        checkpointSink = sink
    }

    func restoreSession() async throws -> AuthenticatedUser? {
        let start = ProcessInfo.processInfo.systemUptime
        authDebug("restoreSession.enter")
        do {
            let session = try await client.auth.session
            authDebug("restoreSession.afterClient user=\(session.user.id)", start: start)
            return AuthenticatedUser(
                id: session.user.id,
                email: session.user.email ?? "",
                hasSession: true,
                accessToken: session.accessToken,
                refreshToken: session.refreshToken
            )
        } catch let error as AuthError where error == .sessionMissing {
            authDebug("restoreSession.missing", start: start)
            return nil
        }
    }

    func signUp(email: String, password: String) async throws -> AuthenticatedUser {
        let start = ProcessInfo.processInfo.systemUptime
        authDebug("signUp.enter email=\(email)")
        do {
            let user = try await runWithTimeout(label: "signUp(\(email))") { [self] in
                self.authDebug("signUp.beforeClient email=\(email)", start: start)
                let response = try await self.client.auth.signUp(
                    email: email,
                    password: password
                )
                self.authDebug("signUp.afterClient email=\(email) hasSession=\(response.session != nil)", start: start)

                let user = AuthenticatedUser(
                    id: response.user.id,
                    email: response.user.email ?? email,
                    hasSession: response.session != nil,
                    accessToken: response.session?.accessToken,
                    refreshToken: response.session?.refreshToken
                )
                self.authDebug("signUp.afterMapping email=\(email) user=\(user.id)", start: start)
                return user
            }
            authDebug("signUp.return email=\(email) hasSession=\(user.hasSession)", start: start)
            return user
        } catch let error as AuthError {
            authDebug("signUp.authError email=\(email) error=\(error.localizedDescription)", start: start)
            throw mapAuthError(error)
        } catch is AuthRequestTimeoutError {
            authDebug("signUp.timeout email=\(email)", start: start)
            throw AuthServiceError.remote("Pathivon could not reach authentication in time. Check your connection and try again.")
        } catch {
            authDebug("signUp.otherError email=\(email) error=\(error.localizedDescription)", start: start)
            throw error
        }
    }

    func signIn(email: String, password: String) async throws -> AuthenticatedUser {
        let start = ProcessInfo.processInfo.systemUptime
        checkpointSink?("auth.signIn.enter")
        authDebug("signIn.enter email=\(email)")
        do {
            let user = try await runWithTimeout(label: "signIn(\(email))") { [self] in
                checkpointSink?("auth.signIn.beforePasswordGrant")
                authDebug("signIn.beforePasswordGrant email=\(email)", start: start)
                return try await performPasswordGrant(
                    email: email,
                    password: password
                )
            }
            checkpointSink?("auth.signIn.afterPasswordGrant")
            authDebug("signIn.afterPasswordGrant email=\(email) accessTokenReceived=true", start: start)
            checkpointSink?("auth.signIn.afterMapping")
            authDebug("signIn.afterMapping email=\(email) hasSession=\(user.hasSession)", start: start)
            checkpointSink?("auth.signIn.return")
            authDebug("signIn.return email=\(email) hasSession=\(user.hasSession)", start: start)
            return user
        } catch let error as AuthError {
            checkpointSink?("auth.signIn.authError")
            authDebug("signIn.authError email=\(email) error=\(error.localizedDescription)", start: start)
            throw mapAuthError(error)
        } catch is AuthRequestTimeoutError {
            checkpointSink?("auth.signIn.timeout")
            authDebug("signIn.timeout email=\(email)", start: start)
            throw AuthServiceError.remote("Pathivon could not reach authentication in time. Check your connection and try again.")
        } catch {
            checkpointSink?("auth.signIn.otherError")
            authDebug("signIn.otherError email=\(email) error=\(error.localizedDescription)", start: start)
            throw error
        }
    }

    func signInWithCompletion(
        email: String,
        password: String,
        completion: @escaping @Sendable (Result<AuthenticatedUser, Error>) -> Void
    ) -> PasswordGrantRequestHandle {
        let start = ProcessInfo.processInfo.systemUptime
        checkpointSink?("auth.signIn.enter")
        checkpointSink?("auth.signIn.beforePasswordGrant")
        authDebug("signInWithCompletion.enter email=\(email)")

        do {
            let request = try makePasswordGrantRequest(email: email, password: password)
            checkpointSink?("auth.passwordGrant.beforeNetwork")
            authDebug("signInWithCompletion.beforeNetwork email=\(email)", start: start)

            let finishBox = PasswordGrantCompletionBox { [weak self] result in
                switch result {
                case .success(let user):
                    self?.checkpointSink?("auth.signIn.return")
                    self?.authDebug("signInWithCompletion.return email=\(email) hasSession=\(user.hasSession)", start: start)
                case .failure(let error):
                    self?.checkpointSink?("auth.signIn.otherError")
                    self?.authDebug("signInWithCompletion.error email=\(email) error=\(error.localizedDescription)", start: start)
                }
                completion(result)
            }

            let task = URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
                self?.checkpointSink?("auth.passwordGrant.afterNetwork")
                self?.authDebug("signInWithCompletion.afterNetwork email=\(email)", start: start)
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

                    self?.checkpointSink?("auth.passwordGrant.afterStatus.\(httpResponse.statusCode)")
                    self?.authDebug("signInWithCompletion.afterStatus email=\(email) status=\(httpResponse.statusCode)", start: start)

                    guard (200..<300).contains(httpResponse.statusCode) else {
                        let apiError = try? JSONDecoder().decode(GoTrueErrorResponse.self, from: data)
                        let message = apiError?.errorDescription ?? apiError?.message ?? "Authentication failed with status \(httpResponse.statusCode)."
                        throw AuthServiceError.remote(message)
                    }

                    let user = try self?.parseAuthenticatedUser(from: data, fallbackEmail: email) ?? {
                        throw AuthServiceError.remote("Pathivon could not parse the authentication response.")
                    }()
                    self?.checkpointSink?("auth.passwordGrant.afterParse")
                    self?.checkpointSink?("auth.signIn.afterPasswordGrant")
                    self?.checkpointSink?("auth.signIn.afterMapping")
                    return user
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
            return PasswordGrantRequestHandle(cancelAction: {
                task.cancel()
                timeoutWorkItem.cancel()
            })
        } catch {
            checkpointSink?("auth.signIn.otherError")
            completion(.failure(error))
            return PasswordGrantRequestHandle(cancelAction: {})
        }
    }

    func signOut() async throws {
        do {
            try await client.auth.signOut()
        } catch {
            await clearPersistedSession()
            throw error
        }
    }

    func clearPersistedSession() async {
        try? localStorage.remove(key: storageKey)
    }

    func activateSession(accessToken: String, refreshToken: String) async throws {
        let start = ProcessInfo.processInfo.systemUptime
        authDebug("activateSession.enter", start: start)
        _ = try await client.auth.setSession(
            accessToken: accessToken,
            refreshToken: refreshToken
        )
        authDebug("activateSession.complete", start: start)
    }

    func sendEmailOTP(email: String) async throws {
        guard EmailOTPConfig.sendingEnabled else {
            authDebug("sendEmailOTP.disabled email=\(email)")
            throw AuthServiceError.otpSendingDisabled
        }
        let start = ProcessInfo.processInfo.systemUptime
        authDebug("sendEmailOTP.enter email=\(email)", start: start)
        do {
            try await client.auth.signInWithOTP(email: email, shouldCreateUser: false)
            authDebug("sendEmailOTP.success email=\(email)", start: start)
        } catch let error as AuthError {
            authDebug("sendEmailOTP.authError email=\(email) error=\(error.localizedDescription)", start: start)
            throw mapAuthError(error)
        }
    }

    func verifyEmailOTP(email: String, code: String) async throws {
        guard EmailOTPConfig.sendingEnabled else {
            authDebug("verifyEmailOTP.disabled email=\(email)")
            throw AuthServiceError.otpSendingDisabled
        }
        let start = ProcessInfo.processInfo.systemUptime
        authDebug("verifyEmailOTP.enter email=\(email)", start: start)
        do {
            _ = try await client.auth.verifyOTP(email: email, token: code, type: .email)
            authDebug("verifyEmailOTP.success email=\(email)", start: start)
        } catch let error as AuthError {
            authDebug("verifyEmailOTP.authError email=\(email) error=\(error.localizedDescription)", start: start)
            throw mapAuthError(error)
        }
    }

    private func mapAuthError(_ error: AuthError) -> Error {
        switch error {
        case .api(let message, let errorCode, _, _):
            if errorCode == .emailNotConfirmed {
                return AuthServiceError.emailNotConfirmed
            }

            if errorCode == .overEmailSendRateLimit {
                return AuthServiceError.rateLimited(
                    "Supabase is rate limiting verification emails. Wait a few minutes and try again, or disable email confirmations in your Supabase Auth settings for local testing."
                )
            }

            return AuthServiceError.remote(message)
        default:
            return error
        }
    }

    private func runWithTimeout(
        seconds: Double = 15,
        label: String,
        operation: @escaping @Sendable () async throws -> AuthenticatedUser
    ) async throws -> AuthenticatedUser {
        let start = ProcessInfo.processInfo.systemUptime
        return try await withThrowingTaskGroup(of: AuthenticatedUser.self) { group in
            group.addTask {
                self.authDebug("\(label).operationTask.start", start: start)
                return try await operation()
            }

            group.addTask {
                self.authDebug("\(label).timeoutTask.start seconds=\(seconds)", start: start)
                try await Task.sleep(for: .seconds(seconds))
                self.authDebug("\(label).timeoutTask.fire", start: start)
                throw AuthRequestTimeoutError()
            }

            let result = try await group.next()!
            self.authDebug("\(label).group.next.returned", start: start)
            group.cancelAll()
            return result
        }
    }

    private func makePasswordGrantRequest(email: String, password: String) throws -> URLRequest {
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
        request.setValue(clientInfoHeader, forHTTPHeaderField: "X-Client-Info")
        request.setValue(apiVersionHeader, forHTTPHeaderField: "X-Supabase-Api-Version")
        request.httpShouldHandleCookies = false
        request.httpBody = try JSONEncoder().encode(PasswordGrantRequest(email: email, password: password))
        return request
    }

    private func performPasswordGrant(email: String, password: String) async throws -> AuthenticatedUser {
        let start = ProcessInfo.processInfo.systemUptime
        let request = try makePasswordGrantRequest(email: email, password: password)
        checkpointSink?("auth.passwordGrant.beforeNetwork")
        authDebug("passwordGrant.beforeNetwork email=\(email)", start: start)
        let (data, response) = try await urlSession.data(for: request)
        checkpointSink?("auth.passwordGrant.afterNetwork")
        authDebug("passwordGrant.afterNetwork email=\(email) bytes=\(data.count)", start: start)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AuthServiceError.remote("Pathivon received an invalid authentication response.")
        }

        checkpointSink?("auth.passwordGrant.afterStatus.\(httpResponse.statusCode)")
        authDebug("passwordGrant.afterStatus email=\(email) status=\(httpResponse.statusCode)", start: start)

        guard (200..<300).contains(httpResponse.statusCode) else {
            let apiError = try? JSONDecoder().decode(GoTrueErrorResponse.self, from: data)
            let message = apiError?.errorDescription ?? apiError?.message ?? "Authentication failed with status \(httpResponse.statusCode)."
            throw AuthServiceError.remote(message)
        }

        let user = try parseAuthenticatedUser(from: data, fallbackEmail: email)
        checkpointSink?("auth.passwordGrant.afterParse")
        authDebug("passwordGrant.afterParse email=\(email) user=\(user.id)", start: start)
        return user
    }

    private func parseAuthenticatedUser(from data: Data, fallbackEmail: String) throws -> AuthenticatedUser {
        guard
            let raw = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let accessToken = raw["access_token"] as? String,
            let refreshToken = raw["refresh_token"] as? String
        else {
            throw AuthServiceError.remote("Pathivon received an incomplete authentication response.")
        }

        let userPayload = raw["user"] as? [String: Any]
        let rawUserID = userPayload?["id"] as? String
        let userID = rawUserID.flatMap(UUID.init(uuidString:)) ?? UUID()
        let email = (userPayload?["email"] as? String) ?? fallbackEmail

        return AuthenticatedUser(
            id: userID,
            email: email,
            hasSession: true,
            accessToken: accessToken,
            refreshToken: refreshToken
        )
    }
    private func authDebug(_ message: String, start: TimeInterval? = nil) {
#if DEBUG
        let uptime = ProcessInfo.processInfo.systemUptime
        let elapsed = start.map { uptime - $0 } ?? 0
        let line = "[SupabaseAuth][t+\(String(format: "%.3f", elapsed))s] \(message)"
        print(line)
        authServiceLogger.log("\(line)")
#endif
    }
}

final class PasswordGrantRequestHandle: @unchecked Sendable {
    private let cancelAction: () -> Void

    init(cancelAction: @escaping () -> Void) {
        self.cancelAction = cancelAction
    }

    func cancel() {
        cancelAction()
    }
}

private final class PasswordGrantCompletionBox: @unchecked Sendable {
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

private struct PasswordGrantRequest: Encodable {
    let email: String
    let password: String
}

private struct PasswordGrantResponse: Decodable {
    let accessToken: String
    let refreshToken: String
    let expiresIn: Double?
    let tokenType: String?
    let user: PasswordGrantUser?

    private enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
        case tokenType = "token_type"
        case user
    }

    var userID: UUID {
        user?.id ?? UUID()
    }

    var email: String? {
        user?.email
    }
}

private struct PasswordGrantUser: Decodable {
    let id: UUID
    let email: String?
}

private struct GoTrueErrorResponse: Decodable {
    let message: String?
    let error: String?
    let errorDescription: String?

    private enum CodingKeys: String, CodingKey {
        case message
        case error
        case errorDescription = "error_description"
    }
}

final class DemoAuthService: AuthServicing, @unchecked Sendable {
    private let errorMessage: String

    init(errorMessage: String) {
        self.errorMessage = errorMessage
    }

    func restoreSession() async throws -> AuthenticatedUser? {
        throw AuthServiceError.unavailable(errorMessage)
    }

    func signUp(email: String, password: String) async throws -> AuthenticatedUser {
        throw AuthServiceError.unavailable(errorMessage)
    }

    func signIn(email: String, password: String) async throws -> AuthenticatedUser {
        throw AuthServiceError.unavailable(errorMessage)
    }

    func activateSession(accessToken: String, refreshToken: String) async throws {}

    func signOut() async throws {}

    func clearPersistedSession() async {}

    func sendEmailOTP(email: String) async throws {
        throw AuthServiceError.unavailable(errorMessage)
    }

    func verifyEmailOTP(email: String, code: String) async throws {
        throw AuthServiceError.unavailable(errorMessage)
    }
}

enum AuthServiceError: LocalizedError {
    case unavailable(String)
    case emailNotConfirmed
    case rateLimited(String)
    case remote(String)
    case otpSendingDisabled

    var errorDescription: String? {
        switch self {
        case .unavailable(let message):
            return message
        case .emailNotConfirmed:
            return "Email not confirmed. Check your inbox, tap the Supabase verification link, then log in again."
        case .rateLimited(let message):
            return message
        case .remote(let message):
            return message
        case .otpSendingDisabled:
            return "Email OTP sending is disabled in this build (EmailOTPConfig.sendingEnabled = false)."
        }
    }
}

private struct AuthRequestTimeoutError: Error {}
