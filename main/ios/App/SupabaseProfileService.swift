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
    let moderationPolicy: AccountModerationPolicy
}

@MainActor
protocol ProfileServicing {
    func fetchProfile(for authUserID: UUID) async throws -> RemoteStudentProfile?
    func saveProfile(_ profile: StudentProfile, isOnboarded: Bool, for authUserID: UUID) async throws
    func fetchTakenUsernames(startingWith prefix: String) async throws -> Set<String>
    /// D12: persists the OTP-verified timestamp server-side. A no-op while
    /// `SchoolEmailVerificationConfig.serverPersistenceEnabled` is false —
    /// see that type's doc comment.
    func markSchoolEmailVerified(at date: Date, for authUserID: UUID) async throws
}

@MainActor
final class SupabaseProfileService: ProfileServicing {
    private let client: SupabaseClient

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
            // Simulator remodel (S2): the run-based fallback that reconstructed a
            // profile from `user_recommendation_runs` retired with the scenario
            // model. No profile row ⇒ no cloud profile (fail-closed, honest).
            return nil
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
        let moderationPolicy = await fetchModerationPolicy(for: authUserID)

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
                costSensitivity: profileRow.costSensitivity,
                simAccess: profileRow.simAccess
            ),
            isOnboarded: profileRow.isOnboarded,
            moderationPolicy: moderationPolicy
        )
    }

    /// The moderation migration is review-only today. Until it exists, this
    /// narrow read fails independently and preserves current app behavior.
    /// Once the migration is applied, the same build begins enforcing it.
    private func fetchModerationPolicy(for authUserID: UUID) async -> AccountModerationPolicy {
        do {
            let response: PostgrestResponse<[UserModerationRow]> = try await client
                .from("user_profiles")
                .select("account_access_state,account_restriction_expires_at,posting_restricted_until,distribution_level,audience_level")
                .eq("auth_user_id", value: authUserID.uuidString)
                .limit(1)
                .execute()

            guard let row = response.value.first else { return .unrestricted }
            return AccountModerationPolicy(
                accessState: row.accountAccessState,
                restrictionExpiresAt: row.accountRestrictionExpiresAt,
                postingRestrictedUntil: row.postingRestrictedUntil,
                distributionLevel: row.distributionLevel,
                audienceLevel: row.audienceLevel
            )
        } catch {
            return .unrestricted
        }
    }

    func saveProfile(_ profile: StudentProfile, isOnboarded: Bool, for authUserID: UUID) async throws {
        // `sim_access` is intentionally absent from `UserProfileWriteRow` (see
        // its doc comment) — this upsert can never clobber an Ops-console grant.
        let profileRow = UserProfileWriteRow(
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

    func markSchoolEmailVerified(at date: Date, for authUserID: UUID) async throws {}
}

/// Read-only view of a `user_profiles` row. **Decodable only, by design** —
/// this type must never be used to encode a write. It carries `simAccess`,
/// the Ops-console-granted Path Finder flag (`sim_access`); the flag is
/// founder-managed via an admin client (PathivonOps), so the client only
/// ever reads it here. See `UserProfileWriteRow` below for the type actually
/// used on writes, which physically cannot carry this field.
private struct UserProfileRow: Decodable {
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
    /// Ops-granted Path Finder access (simulator-remodel plan §7·c, S5 seam).
    /// Fail-closed: absent, null, or unreadable (e.g. the column doesn't
    /// exist yet in a given environment) all decode to `false`.
    let simAccess: Bool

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
        case simAccess = "sim_access"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        authUserID = try container.decode(UUID.self, forKey: .authUserID)
        fullName = try container.decode(String.self, forKey: .fullName)
        email = try container.decode(String.self, forKey: .email)
        username = try container.decodeIfPresent(String.self, forKey: .username)
        preferredName = try container.decodeIfPresent(String.self, forKey: .preferredName)
        avatarImageBase64 = try container.decodeIfPresent(String.self, forKey: .avatarImageBase64)
        firstName = try container.decode(String.self, forKey: .firstName)
        lastName = try container.decode(String.self, forKey: .lastName)
        middleInitial = try container.decode(String.self, forKey: .middleInitial)
        dateOfBirth = try container.decodeIfPresent(String.self, forKey: .dateOfBirth)
        schoolEmail = try container.decode(String.self, forKey: .schoolEmail)
        homeCity = try container.decodeIfPresent(String.self, forKey: .homeCity)
        homeState = try container.decodeIfPresent(String.self, forKey: .homeState)
        school = try container.decode(String.self, forKey: .school)
        verifiedSchoolName = try container.decode(String.self, forKey: .verifiedSchoolName)
        isSchoolVerified = try container.decode(Bool.self, forKey: .isSchoolVerified)
        standing = try container.decode(String.self, forKey: .standing)
        academicStartingPoint = try container.decodeIfPresent(AcademicStartingPoint.self, forKey: .academicStartingPoint)
        currentMajor = try container.decodeIfPresent(String.self, forKey: .currentMajor)
        alternateMajor = try container.decode(String.self, forKey: .alternateMajor)
        alternateMajorType = try container.decode(AcademicPathType.self, forKey: .alternateMajorType)
        graduationYear = try container.decode(String.self, forKey: .graduationYear)
        careerInterests = try container.decode(String.self, forKey: .careerInterests)
        primaryGoal = try container.decode(String.self, forKey: .primaryGoal)
        preferredRegion = try container.decode(String.self, forKey: .preferredRegion)
        willingToRelocate = try container.decodeIfPresent(RelocationPreference.self, forKey: .willingToRelocate)
        costSensitivity = try container.decodeIfPresent(CostSensitivity.self, forKey: .costSensitivity)
        isOnboarded = try container.decode(Bool.self, forKey: .isOnboarded)
        simAccess = (try? container.decodeIfPresent(Bool.self, forKey: .simAccess)) ?? false
    }
}

/// Write payload for a `user_profiles` upsert. Deliberately a **separate type**
/// from `UserProfileRow`, with no `simAccess` property at all — `sim_access`
/// is granted/revoked only by the founder via the PathivonOps console (an
/// admin Supabase client), so it must be structurally impossible for a client
/// upsert to carry any value for it, stale or otherwise.
private struct UserProfileWriteRow: Encodable {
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

private struct UserModerationRow: Decodable {
    let accountAccessState: AccountAccessState
    let accountRestrictionExpiresAt: Date?
    let postingRestrictedUntil: Date?
    let distributionLevel: ContentDistributionLevel
    let audienceLevel: ContentAudienceLevel

    enum CodingKeys: String, CodingKey {
        case accountAccessState = "account_access_state"
        case accountRestrictionExpiresAt = "account_restriction_expires_at"
        case postingRestrictedUntil = "posting_restricted_until"
        case distributionLevel = "distribution_level"
        case audienceLevel = "audience_level"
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
