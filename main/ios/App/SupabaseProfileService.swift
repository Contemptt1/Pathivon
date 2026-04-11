import Foundation
import Supabase

struct RemoteStudentProfile {
    let profile: StudentProfile
    let isOnboarded: Bool
}

@MainActor
protocol ProfileServicing {
    func fetchProfile(for authUserID: UUID) async throws -> RemoteStudentProfile?
    func saveProfile(_ profile: StudentProfile, isOnboarded: Bool, for authUserID: UUID) async throws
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

        return RemoteStudentProfile(
            profile: StudentProfile(
                fullName: profileRow.fullName,
                email: profileRow.email,
                school: profileRow.school,
                verifiedSchoolName: profileRow.verifiedSchoolName,
                isSchoolVerified: profileRow.isSchoolVerified,
                standing: profileRow.standing,
                currentMajor: profileRow.currentMajor,
                alternateMajor: profileRow.alternateMajor,
                alternatePathType: profileRow.alternateMajorType,
                additionalPaths: alternativePaths.map(\.pathLabel),
                additionalPathTypes: alternativePaths.map(\.pathType),
                graduationYear: profileRow.graduationYear,
                careerInterests: profileRow.careerInterests
            ),
            isOnboarded: profileRow.isOnboarded
        )
    }

    func saveProfile(_ profile: StudentProfile, isOnboarded: Bool, for authUserID: UUID) async throws {
        let profileRow = UserProfileRow(
            authUserID: authUserID,
            fullName: profile.fullName,
            email: profile.email,
            school: profile.school,
            verifiedSchoolName: profile.verifiedSchoolName,
            isSchoolVerified: profile.isSchoolVerified,
            standing: profile.standing,
            currentMajor: profile.currentMajor,
            alternateMajor: profile.alternateMajor,
            alternateMajorType: profile.alternatePathType,
            graduationYear: profile.graduationYear,
            careerInterests: profile.careerInterests,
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
}

@MainActor
final class DemoProfileService: ProfileServicing {
    func fetchProfile(for authUserID: UUID) async throws -> RemoteStudentProfile? {
        nil
    }

    func saveProfile(_ profile: StudentProfile, isOnboarded: Bool, for authUserID: UUID) async throws {}
}

private struct UserProfileRow: Codable {
    let authUserID: UUID
    let fullName: String
    let email: String
    let school: String
    let verifiedSchoolName: String
    let isSchoolVerified: Bool
    let standing: String
    let currentMajor: String
    let alternateMajor: String
    let alternateMajorType: AcademicPathType
    let graduationYear: String
    let careerInterests: String
    let isOnboarded: Bool

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case fullName = "full_name"
        case email
        case school
        case verifiedSchoolName = "verified_school_name"
        case isSchoolVerified = "is_school_verified"
        case standing
        case currentMajor = "current_major"
        case alternateMajor = "alternate_major"
        case alternateMajorType = "alternate_major_type"
        case graduationYear = "graduation_year"
        case careerInterests = "career_interests"
        case isOnboarded = "is_onboarded"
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
