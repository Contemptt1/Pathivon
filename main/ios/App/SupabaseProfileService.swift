import Foundation
import Supabase

// MARK: — D12 email OTP verification: server-persistence gate
//
// `user_profiles.school_email_verified_at` is a documented target column
// (docs/supabase-profile-schema.sql), not yet applied to production — see
// operations/approvals/2026-07-07-email-otp-verification-decision.md. The
// verified timestamp is proven client-side via Supabase Auth OTP either way;
// this flag only controls whether that timestamp is also written to
// `user_profiles`. Flip to true only after the migration has been run.
// Mirrors the `PaywallConfig.purchasesEnabled` "inert until flip" pattern.
enum SchoolEmailVerificationConfig {
    static let serverPersistenceEnabled = false
}

struct RemoteStudentProfile {
    let profile: StudentProfile
    let isOnboarded: Bool
}

@MainActor
protocol ProfileServicing {
    func fetchProfile(for authUserID: UUID) async throws -> RemoteStudentProfile?
    func saveProfile(_ profile: StudentProfile, isOnboarded: Bool, for authUserID: UUID) async throws
    func fetchTakenUsernames(startingWith prefix: String) async throws -> Set<String>
    func fetchSavedScenarios(for authUserID: UUID) async throws -> [SavedPathScenario]
    func fetchRecommendationRuns(for authUserID: UUID) async throws -> [RecommendationRun]
    func saveScenario(_ scenario: SavedPathScenario, for authUserID: UUID) async throws
    func saveRecommendationRun(
        profile: StudentProfile,
        scenario: PathScenario,
        source: RecommendationRunSource,
        for authUserID: UUID
    ) async throws
    /// D12: persists the OTP-verified timestamp server-side. A no-op while
    /// `SchoolEmailVerificationConfig.serverPersistenceEnabled` is false —
    /// see that type's doc comment.
    func markSchoolEmailVerified(at date: Date, for authUserID: UUID) async throws
}

@MainActor
final class SupabaseProfileService: ProfileServicing {
    private let client: SupabaseClient
    private static let recommendationEngineVersion = "pathivon-mvp-v1"

    init(client: SupabaseClient) {
        self.client = client
    }

    func fetchProfile(for authUserID: UUID) async throws -> RemoteStudentProfile? {
        let profileResponse: PostgrestResponse<[UserProfileRow]> = try await client
            .from("user_profiles")
            .select()
            .eq("auth_user_id", value: authUserID.uuidString)
            .limit(1)
            .execute()

        guard let profileRow = profileResponse.value.first else {
            return try await fetchProfileFromLatestRecommendationRun(for: authUserID)
        }

        let alternativePathsResponse: PostgrestResponse<[AlternativePathRow]> = try await client
            .from("user_alternative_paths")
            .select()
            .eq("auth_user_id", value: authUserID.uuidString)
            .order("position", ascending: true)
            .execute()

        let alternativePaths = alternativePathsResponse.value
            .filter { !$0.pathLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let preferredLocation = resolvedPreferredLocation(from: profileRow.preferredRegion)

        return RemoteStudentProfile(
            profile: StudentProfile(
                username: profileRow.username ?? "",
                preferredName: profileRow.preferredName ?? "",
                avatarImageData: decodedAvatarData(from: profileRow.avatarImageBase64),
                firstName: resolvedFirstName(from: profileRow),
                lastName: resolvedLastName(from: profileRow),
                middleInitial: resolvedMiddleInitial(from: profileRow),
                dateOfBirth: parsedDate(profileRow.dateOfBirth),
                schoolEmail: resolvedSchoolEmail(from: profileRow),
                homeCity: profileRow.homeCity ?? "",
                homeState: profileRow.homeState ?? "",
                school: profileRow.school,
                verifiedSchoolName: profileRow.verifiedSchoolName,
                isSchoolVerified: profileRow.isSchoolVerified,
                standing: profileRow.standing,
                academicStartingPoint: profileRow.academicStartingPoint,
                currentMajor: profileRow.currentMajor,
                alternateMajor: profileRow.alternateMajor,
                alternatePathType: profileRow.alternateMajorType,
                additionalPaths: alternativePaths.map(\.pathLabel),
                additionalPathTypes: alternativePaths.map(\.pathType),
                graduationYear: profileRow.graduationYear,
                primaryGoal: resolvedPrimaryGoal(from: profileRow),
                preferredLocationState: preferredLocation.state,
                preferredLocationCity: preferredLocation.city,
                willingToRelocate: profileRow.willingToRelocate,
                costSensitivity: profileRow.costSensitivity
            ),
            isOnboarded: profileRow.isOnboarded
        )
    }

    private func fetchProfileFromLatestRecommendationRun(for authUserID: UUID) async throws -> RemoteStudentProfile? {
        let response: PostgrestResponse<[RecommendationRunSnapshotRow]> = try await client
            .from("user_recommendation_runs")
            .select("profile_snapshot,created_at")
            .eq("auth_user_id", value: authUserID.uuidString)
            .order("created_at", ascending: false)
            .limit(1)
            .execute()

        guard let row = response.value.first,
              let data = row.profileSnapshot.data(using: .utf8),
              let profile = try? JSONDecoder().decode(StudentProfile.self, from: data)
        else {
            return nil
        }

        return RemoteStudentProfile(
            profile: profile,
            isOnboarded: profile.hasCompletedPathFinderProfile
        )
    }

    func saveProfile(_ profile: StudentProfile, isOnboarded: Bool, for authUserID: UUID) async throws {
        let profileRow = UserProfileRow(
            authUserID: authUserID,
            fullName: [profile.firstName, profile.middleInitial, profile.lastName]
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: " "),
            email: profile.schoolEmail,
            username: profile.username,
            preferredName: profile.preferredName,
            avatarImageBase64: encodedAvatarData(from: profile.avatarImageData),
            firstName: profile.firstName,
            lastName: profile.lastName,
            middleInitial: profile.middleInitial,
            dateOfBirth: serializedDate(profile.dateOfBirth),
            schoolEmail: profile.schoolEmail,
            homeCity: profile.homeCity,
            homeState: profile.homeState,
            school: profile.school,
            verifiedSchoolName: profile.verifiedSchoolName,
            isSchoolVerified: profile.isSchoolVerified,
            standing: profile.standing,
            academicStartingPoint: profile.academicStartingPoint,
            currentMajor: profile.currentMajor,
            alternateMajor: profile.alternateMajor,
            alternateMajorType: profile.alternatePathType,
            graduationYear: profile.graduationYear,
            careerInterests: profile.primaryGoal,
            primaryGoal: profile.primaryGoal,
            preferredRegion: profile.preferredRegion,
            willingToRelocate: profile.isOpenToAnywhereInUS ? nil : profile.willingToRelocate,
            costSensitivity: profile.costSensitivity,
            isOnboarded: isOnboarded
        )

        let _: PostgrestResponse<[UserProfileRow]> = try await client
            .from("user_profiles")
            .upsert(profileRow, onConflict: "auth_user_id")
            .select()
            .execute()

        let _: PostgrestResponse<Void> = try await client
            .from("user_alternative_paths")
            .delete()
            .eq("auth_user_id", value: authUserID.uuidString)
            .execute()

        let pathRows = allPaths(for: profile, authUserID: authUserID)
        if !pathRows.isEmpty {
            let _: PostgrestResponse<[AlternativePathRow]> = try await client
                .from("user_alternative_paths")
                .insert(pathRows)
                .select()
                .execute()
        }
    }

    func fetchTakenUsernames(startingWith prefix: String) async throws -> Set<String> {
        let normalizedPrefix = prefix.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalizedPrefix.isEmpty else {
            return []
        }

        let response: PostgrestResponse<[UsernameRow]> = try await client
            .from("user_profiles")
            .select("username")
            .ilike("username", pattern: "\(normalizedPrefix)%")
            .execute()

        return Set(
            response.value
                .compactMap(\.username)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { !$0.isEmpty }
        )
    }

    func fetchSavedScenarios(for authUserID: UUID) async throws -> [SavedPathScenario] {
        let response: PostgrestResponse<[SavedScenarioRow]> = try await client
            .from("user_saved_scenarios")
            .select()
            .eq("auth_user_id", value: authUserID.uuidString)
            .order("created_at", ascending: false)
            .execute()

        return response.value.compactMap { row in
            guard let payloadData = row.scenarioPayload.data(using: .utf8),
                  let scenario = try? JSONDecoder().decode(PathScenario.self, from: payloadData)
            else {
                return nil
            }

            return SavedPathScenario(
                id: row.id,
                title: row.title,
                primaryPathLabel: row.primaryPathLabel,
                backupPathLabel: row.backupPathLabel,
                createdAt: row.createdAt,
                scenario: scenario
            )
        }
    }

    func fetchRecommendationRuns(for authUserID: UUID) async throws -> [RecommendationRun] {
        let response: PostgrestResponse<[RecommendationRunRecordRow]> = try await client
            .from("user_recommendation_runs")
            .select()
            .eq("auth_user_id", value: authUserID.uuidString)
            .order("created_at", ascending: false)
            .limit(12)
            .execute()

        return response.value.map { row in
            let decodedScenario = row.scenarioPayload
                .flatMap { $0.data(using: .utf8) }
                .flatMap { try? JSONDecoder().decode(PathScenario.self, from: $0) }

            return RecommendationRun(
                id: row.id,
                engineVersion: row.engineVersion,
                source: row.source,
                startingPoint: row.startingPoint,
                currentMajor: row.currentMajor,
                primaryPathLabel: row.primaryPathLabel,
                backupPathLabel: row.backupPathLabel,
                confidenceLabel: row.confidenceLabel,
                confidenceValue: row.confidenceValue,
                createdAt: row.createdAt,
                scenario: decodedScenario
            )
        }
    }

    func saveScenario(_ scenario: SavedPathScenario, for authUserID: UUID) async throws {
        let payloadData = try JSONEncoder().encode(scenario.scenario)
        guard let payload = String(data: payloadData, encoding: .utf8) else {
            throw NSError(domain: "Pathivon", code: 1, userInfo: [NSLocalizedDescriptionKey: "Could not encode scenario payload."])
        }

        let row = SavedScenarioRow(
            id: scenario.id,
            authUserID: authUserID,
            title: scenario.title,
            primaryPathLabel: scenario.primaryPathLabel,
            backupPathLabel: scenario.backupPathLabel,
            scenarioPayload: payload,
            createdAt: scenario.createdAt
        )

        let _: PostgrestResponse<[SavedScenarioRow]> = try await client
            .from("user_saved_scenarios")
            .upsert(row, onConflict: "id")
            .select()
            .execute()
    }

    func saveRecommendationRun(
        profile: StudentProfile,
        scenario: PathScenario,
        source: RecommendationRunSource,
        for authUserID: UUID
    ) async throws {
        let profileData = try JSONEncoder().encode(profile)
        let scenarioData = try JSONEncoder().encode(scenario)

        guard
            let profileSnapshot = String(data: profileData, encoding: .utf8),
            let scenarioPayload = String(data: scenarioData, encoding: .utf8)
        else {
            throw NSError(
                domain: "Pathivon",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Could not encode recommendation run payload."]
            )
        }

        let row = RecommendationRunRow(
            authUserID: authUserID,
            engineVersion: Self.recommendationEngineVersion,
            source: source,
            startingPoint: profile.academicStartingPoint,
            currentMajor: profile.currentMajorValue.isEmpty ? nil : profile.currentMajorValue,
            primaryPathLabel: scenario.primaryRecommendation.label,
            backupPathLabel: scenario.backupRecommendation?.label,
            confidenceLabel: scenario.confidenceLabel,
            confidenceValue: scenario.confidenceValue,
            profileSnapshot: profileSnapshot,
            scenarioPayload: scenarioPayload
        )

        let _: PostgrestResponse<[RecommendationRunRow]> = try await client
            .from("user_recommendation_runs")
            .insert(row)
            .select()
            .execute()
    }

    func markSchoolEmailVerified(at date: Date, for authUserID: UUID) async throws {
        guard SchoolEmailVerificationConfig.serverPersistenceEnabled else { return }

        let _: PostgrestResponse<Void> = try await client
            .from("user_profiles")
            .update(["school_email_verified_at": Self.otpTimestampFormatter.string(from: date)])
            .eq("auth_user_id", value: authUserID.uuidString)
            .execute()
    }

    private static let otpTimestampFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private func allPaths(for profile: StudentProfile, authUserID: UUID) -> [AlternativePathRow] {
        let values = [profile.alternateMajor] + profile.additionalPaths
        let types = [profile.alternatePathType] + profile.additionalPathTypes

        return values.enumerated().compactMap { index, rawValue in
            let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else {
                return nil
            }
            return AlternativePathRow(
                authUserID: authUserID,
                position: index,
                pathLabel: value,
                pathType: index < types.count ? types[index] : .other
            )
        }
    }

    private func resolvedFirstName(from row: UserProfileRow) -> String {
        let trimmed = row.firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
        return nameComponents(from: row.fullName).firstName
    }

    private func resolvedLastName(from row: UserProfileRow) -> String {
        let trimmed = row.lastName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
        return nameComponents(from: row.fullName).lastName
    }

    private func resolvedMiddleInitial(from row: UserProfileRow) -> String {
        let trimmed = row.middleInitial.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return String(trimmed.prefix(1)).uppercased()
        }
        return nameComponents(from: row.fullName).middleInitial
    }

    private func resolvedSchoolEmail(from row: UserProfileRow) -> String {
        let trimmed = row.schoolEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
        return row.email
    }

    private func resolvedPrimaryGoal(from row: UserProfileRow) -> String {
        let trimmed = row.primaryGoal.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
        return row.careerInterests
    }

    private func resolvedPreferredLocation(from preferredRegion: String) -> (state: String, city: String) {
        let trimmed = preferredRegion.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ("", "")
        }

        if trimmed.caseInsensitiveCompare("Open to anywhere in the U.S.") == .orderedSame ||
            trimmed.caseInsensitiveCompare("Out of country") == .orderedSame {
            return (trimmed, "")
        }

        if let commaIndex = trimmed.firstIndex(of: ",") {
            let city = String(trimmed[..<commaIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
            let state = String(trimmed[trimmed.index(after: commaIndex)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            return (state, city)
        }

        return (trimmed, "")
    }

    private func decodedAvatarData(from value: String?) -> Data? {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        return Data(base64Encoded: value)
    }

    private func encodedAvatarData(from value: Data?) -> String? {
        guard let value else {
            return nil
        }

        return value.base64EncodedString()
    }

    private func parsedDate(_ value: String?) -> Date? {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return Self.profileDateFormatter.date(from: value)
    }

    private func serializedDate(_ value: Date?) -> String? {
        guard let value else {
            return nil
        }
        return Self.profileDateFormatter.string(from: value)
    }

    private func nameComponents(from fullName: String) -> (firstName: String, lastName: String, middleInitial: String) {
        let parts = fullName
            .split(separator: " ")
            .map(String.init)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard let firstName = parts.first else {
            return ("", "", "")
        }

        if parts.count == 1 {
            return (firstName, "", "")
        }

        let lastName = parts.last ?? ""
        let middleInitial = parts.count > 2 ? String(parts[1].prefix(1)).uppercased() : ""
        return (firstName, lastName, middleInitial)
    }

    private static let profileDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

@MainActor
final class DemoProfileService: ProfileServicing {
    func fetchProfile(for authUserID: UUID) async throws -> RemoteStudentProfile? {
        nil
    }

    func saveProfile(_ profile: StudentProfile, isOnboarded: Bool, for authUserID: UUID) async throws {}

    func fetchTakenUsernames(startingWith prefix: String) async throws -> Set<String> {
        []
    }

    func fetchSavedScenarios(for authUserID: UUID) async throws -> [SavedPathScenario] {
        []
    }

    func fetchRecommendationRuns(for authUserID: UUID) async throws -> [RecommendationRun] {
        []
    }

    func saveScenario(_ scenario: SavedPathScenario, for authUserID: UUID) async throws {}

    func saveRecommendationRun(
        profile: StudentProfile,
        scenario: PathScenario,
        source: RecommendationRunSource,
        for authUserID: UUID
    ) async throws {}

    func markSchoolEmailVerified(at date: Date, for authUserID: UUID) async throws {}
}

private struct UserProfileRow: Codable {
    let authUserID: UUID
    let fullName: String
    let email: String
    let username: String?
    let preferredName: String?
    let avatarImageBase64: String?
    let firstName: String
    let lastName: String
    let middleInitial: String
    let dateOfBirth: String?
    let schoolEmail: String
    let homeCity: String?
    let homeState: String?
    let school: String
    let verifiedSchoolName: String
    let isSchoolVerified: Bool
    let standing: String
    let academicStartingPoint: AcademicStartingPoint?
    let currentMajor: String?
    let alternateMajor: String
    let alternateMajorType: AcademicPathType
    let graduationYear: String
    let careerInterests: String
    let primaryGoal: String
    let preferredRegion: String
    let willingToRelocate: RelocationPreference?
    let costSensitivity: CostSensitivity?
    let isOnboarded: Bool

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case fullName = "full_name"
        case email
        case username
        case preferredName = "preferred_name"
        case avatarImageBase64 = "avatar_image_base64"
        case firstName = "first_name"
        case lastName = "last_name"
        case middleInitial = "middle_initial"
        case dateOfBirth = "date_of_birth"
        case schoolEmail = "school_email"
        case homeCity = "home_city"
        case homeState = "home_state"
        case school
        case verifiedSchoolName = "verified_school_name"
        case isSchoolVerified = "is_school_verified"
        case standing
        case academicStartingPoint = "academic_starting_point"
        case currentMajor = "current_major"
        case alternateMajor = "alternate_major"
        case alternateMajorType = "alternate_major_type"
        case graduationYear = "graduation_year"
        case careerInterests = "career_interests"
        case primaryGoal = "primary_goal"
        case preferredRegion = "preferred_region"
        case willingToRelocate = "willing_to_relocate"
        case costSensitivity = "cost_sensitivity"
        case isOnboarded = "is_onboarded"
    }
}

private struct UsernameRow: Decodable {
    let username: String?
}

private struct SavedScenarioRow: Codable {
    let id: UUID
    let authUserID: UUID
    let title: String
    let primaryPathLabel: String
    let backupPathLabel: String?
    let scenarioPayload: String
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case authUserID = "auth_user_id"
        case title
        case primaryPathLabel = "primary_path_label"
        case backupPathLabel = "backup_path_label"
        case scenarioPayload = "scenario_payload"
        case createdAt = "created_at"
    }
}

private struct AlternativePathRow: Codable {
    let authUserID: UUID
    let position: Int
    let pathLabel: String
    let pathType: AcademicPathType

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case position
        case pathLabel = "path_label"
        case pathType = "path_type"
    }
}

private struct RecommendationRunRow: Codable {
    let authUserID: UUID
    let engineVersion: String
    let source: RecommendationRunSource
    let startingPoint: AcademicStartingPoint?
    let currentMajor: String?
    let primaryPathLabel: String
    let backupPathLabel: String?
    let confidenceLabel: String
    let confidenceValue: Int
    let profileSnapshot: String
    let scenarioPayload: String

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case engineVersion = "engine_version"
        case source
        case startingPoint = "starting_point"
        case currentMajor = "current_major"
        case primaryPathLabel = "primary_path_label"
        case backupPathLabel = "backup_path_label"
        case confidenceLabel = "confidence_label"
        case confidenceValue = "confidence_value"
        case profileSnapshot = "profile_snapshot"
        case scenarioPayload = "scenario_payload"
    }
}

private struct RecommendationRunRecordRow: Decodable {
    let id: UUID
    let engineVersion: String
    let source: RecommendationRunSource
    let startingPoint: AcademicStartingPoint?
    let currentMajor: String?
    let primaryPathLabel: String
    let backupPathLabel: String?
    let confidenceLabel: String
    let confidenceValue: Int
    let scenarioPayload: String?
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case engineVersion = "engine_version"
        case source
        case startingPoint = "starting_point"
        case currentMajor = "current_major"
        case primaryPathLabel = "primary_path_label"
        case backupPathLabel = "backup_path_label"
        case confidenceLabel = "confidence_label"
        case confidenceValue = "confidence_value"
        case scenarioPayload = "scenario_payload"
        case createdAt = "created_at"
    }
}

private struct RecommendationRunSnapshotRow: Decodable {
    let profileSnapshot: String
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case profileSnapshot = "profile_snapshot"
        case createdAt = "created_at"
    }
}
