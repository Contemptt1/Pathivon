import Foundation
import Supabase

struct AuthenticatedUser {
    let id: UUID
    let email: String
    let hasSession: Bool
}

@MainActor
protocol AuthServicing {
    func restoreSession() async throws -> AuthenticatedUser?
    func signUp(email: String, password: String) async throws -> AuthenticatedUser
    func signIn(email: String, password: String) async throws -> AuthenticatedUser
    func signOut() async throws
}

@MainActor
final class SupabaseAuthService: AuthServicing {
    private let client: SupabaseClient

    init(config: SupabaseConfig) {
        self.client = SupabaseClient(
            supabaseURL: config.url,
            supabaseKey: config.anonKey
        )
    }

    init(client: SupabaseClient) {
        self.client = client
    }

    convenience init() throws {
        try self.init(config: SupabaseConfig.loadFromBundle())
    }

    func restoreSession() async throws -> AuthenticatedUser? {
        let session = try await client.auth.session
        return AuthenticatedUser(
            id: session.user.id,
            email: session.user.email ?? "",
            hasSession: true
        )
    }

    func signUp(email: String, password: String) async throws -> AuthenticatedUser {
        do {
            let response = try await client.auth.signUp(
                email: email,
                password: password
            )

            return AuthenticatedUser(
                id: response.user.id,
                email: response.user.email ?? email,
                hasSession: response.session != nil
            )
        } catch let error as AuthError {
            throw mapAuthError(error)
        }
    }

    func signIn(email: String, password: String) async throws -> AuthenticatedUser {
        do {
            let session = try await client.auth.signIn(
                email: email,
                password: password
            )

            return AuthenticatedUser(
                id: session.user.id,
                email: session.user.email ?? email,
                hasSession: true
            )
        } catch let error as AuthError {
            throw mapAuthError(error)
        }
    }

    func signOut() async throws {
        try await client.auth.signOut()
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
}

@MainActor
final class DemoAuthService: AuthServicing {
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

    func signOut() async throws {}
}

enum AuthServiceError: LocalizedError {
    case unavailable(String)
    case emailNotConfirmed
    case rateLimited(String)
    case remote(String)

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
        }
    }
}
