import Foundation
import Supabase

enum SchoolMajorSource {
    case officialOverride
    case schoolSpecificPrograms
    case nationalFallback
    case generalFallback
}

struct SchoolMajorLookupResult {
    let majors: [String]
    let source: SchoolMajorSource
}

struct LookupCatalog {
    let schools: [String]
    let defaultMajors: [String]
}

@MainActor
protocol LookupServicing {
    func fetchCatalog() async throws -> LookupCatalog
    func fetchSchoolMajorCatalog(forSchool schoolName: String) async throws -> SchoolMajorLookupResult
    func fetchMajors(forSchool schoolName: String) async throws -> [String]
    func fetchPaths(forSchool schoolName: String) async throws -> [AcademicPathOption]
}

@MainActor
final class SupabaseLookupService: LookupServicing {
    private let client: SupabaseClient

    init(client: SupabaseClient) {
        self.client = client
    }

    func fetchCatalog() async throws -> LookupCatalog {
        let schoolResponse: PostgrestResponse<[InstitutionRow]> = try await client
            .from("institutions")
            .select("name")
            .order("name", ascending: true)
            .execute()

        let majorResponse: PostgrestResponse<[ProgramRow]> = try await client
            .from("program_taxonomy")
            .select("name")
            .order("name", ascending: true)
            .execute()

        let schools = schoolResponse.value.map(\.name)
        let majors = majorResponse.value.map(\.name)

        return LookupCatalog(
            schools: schools.isEmpty ? OnboardingOptions.schools : schools,
            defaultMajors: majors.isEmpty ? OnboardingOptions.majors : majors
        )
    }

    func fetchMajors(forSchool schoolName: String) async throws -> [String] {
        try await fetchSchoolMajorCatalog(forSchool: schoolName).majors
    }

    func fetchSchoolMajorCatalog(forSchool schoolName: String) async throws -> SchoolMajorLookupResult {
        let officialMajors = try await fetchOfficialMajors(forSchool: schoolName)
        if !officialMajors.isEmpty {
            return SchoolMajorLookupResult(
                majors: officialMajors,
                source: .officialOverride
            )
        }

        return SchoolMajorLookupResult(
            majors: formattedProgramNames(from: try await fetchInstitutionPrograms(forSchool: schoolName)),
            source: .schoolSpecificPrograms
        )
    }

    func fetchPaths(forSchool schoolName: String) async throws -> [AcademicPathOption] {
        let normalizedSchoolName = schoolName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedSchoolName.isEmpty else {
            return []
        }

        let secondaryPathResponse: PostgrestResponse<[InstitutionSecondaryPathRow]> = try await client
            .from("institution_secondary_paths")
            .select("path_label,path_type,source")
            .eq("institution_name", value: normalizedSchoolName)
            .order("path_type", ascending: true)
            .order("path_label", ascending: true)
            .execute()

        if !secondaryPathResponse.value.isEmpty {
            return secondaryPathResponse.value.map {
                AcademicPathOption(
                    label: $0.pathLabel,
                    type: AcademicPathType(rawValue: $0.pathType) ?? .other,
                    source: $0.source
                )
            }
        }

        return formattedPathSuggestions(from: try await fetchInstitutionPrograms(forSchool: schoolName))
    }

    private func fetchInstitutionPrograms(forSchool schoolName: String) async throws -> [InstitutionProgramRow] {
        let normalizedSchoolName = schoolName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedSchoolName.isEmpty else {
            return []
        }

        let response: PostgrestResponse<[InstitutionProgramRow]> = try await client
            .from("institution_programs")
            .select("program_name,credential_level,credential_title")
            .eq("institution_name", value: normalizedSchoolName)
            .order("program_name", ascending: true)
            .order("credential_level", ascending: true)
            .execute()

        return response.value
    }

    private func fetchOfficialMajors(forSchool schoolName: String) async throws -> [String] {
        let normalizedSchoolName = schoolName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedSchoolName.isEmpty else {
            return []
        }

        let response: PostgrestResponse<[OfficialMajorRow]> = try await client
            .from("official_institution_majors")
            .select("major_name")
            .eq("institution_name", value: normalizedSchoolName)
            .order("major_name", ascending: true)
            .execute()

        return response.value.map(\.majorName)
    }

    private func formattedProgramNames(from rows: [InstitutionProgramRow]) -> [String] {
        let groupedCounts = Dictionary(
            grouping: rows,
            by: { $0.programName.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current) }
        )
        var seen = Set<String>()
        var ordered: [String] = []

        for row in rows {
            let normalizedProgramName = row.programName.folding(
                options: [.caseInsensitive, .diacriticInsensitive],
                locale: .current
            )
            let hasMultipleCredentials = (groupedCounts[normalizedProgramName]?.count ?? 0) > 1
            let value = hasMultipleCredentials
                ? "\(row.programName) (\(row.credentialTitle))"
                : row.programName
            let normalizedValue = value.folding(
                options: [.caseInsensitive, .diacriticInsensitive],
                locale: .current
            )

            if seen.insert(normalizedValue).inserted {
                ordered.append(value)
            }
        }

        return ordered
    }

    private func formattedPathSuggestions(from rows: [InstitutionProgramRow]) -> [AcademicPathOption] {
        var seen = Set<String>()
        var ordered: [AcademicPathOption] = []

        for row in rows {
            let option = pathOption(for: row)
            let normalizedValue = "\(option.type.rawValue)::\(option.label)".folding(
                options: [.caseInsensitive, .diacriticInsensitive],
                locale: .current
            )

            if seen.insert(normalizedValue).inserted {
                ordered.append(option)
            }
        }

        return ordered
    }

    private func pathOption(for row: InstitutionProgramRow) -> AcademicPathOption {
        let credentialTitle = row.credentialTitle.lowercased()

        if credentialTitle.contains("certificate") || credentialTitle.contains("diploma") {
            return AcademicPathOption(
                label: "Certificate in \(row.programName)",
                type: .certificate,
                source: "derived-from-institution-programs"
            )
        }

        if credentialTitle.contains("associate") || credentialTitle.contains("bachelor") {
            return AcademicPathOption(
                label: "Alternative major in \(row.programName)",
                type: .major,
                source: "derived-from-institution-programs"
            )
        }

        if credentialTitle.contains("master") || credentialTitle.contains("doctoral") || credentialTitle.contains("professional") {
            return AcademicPathOption(
                label: "Graduate path in \(row.programName)",
                type: .graduate,
                source: "derived-from-institution-programs"
            )
        }

        return AcademicPathOption(
            label: "\(row.programName) (\(row.credentialTitle))",
            type: .other,
            source: "derived-from-institution-programs"
        )
    }
}

@MainActor
final class DemoLookupService: LookupServicing {
    func fetchCatalog() async throws -> LookupCatalog {
        LookupCatalog(
            schools: OnboardingOptions.schools,
            defaultMajors: OnboardingOptions.majors
        )
    }

    func fetchSchoolMajorCatalog(forSchool schoolName: String) async throws -> SchoolMajorLookupResult {
        SchoolMajorLookupResult(
            majors: OnboardingOptions.majors,
            source: .generalFallback
        )
    }

    func fetchMajors(forSchool schoolName: String) async throws -> [String] {
        OnboardingOptions.majors
    }

    func fetchPaths(forSchool schoolName: String) async throws -> [AcademicPathOption] {
        OnboardingOptions.pathOptions
    }
}

private struct InstitutionRow: Decodable {
    let name: String
}

private struct ProgramRow: Decodable {
    let name: String
}

private struct InstitutionProgramRow: Decodable {
    let programName: String
    let credentialLevel: Int
    let credentialTitle: String

    enum CodingKeys: String, CodingKey {
        case programName = "program_name"
        case credentialLevel = "credential_level"
        case credentialTitle = "credential_title"
    }
}

private struct InstitutionSecondaryPathRow: Decodable {
    let pathLabel: String
    let pathType: String
    let source: String

    enum CodingKeys: String, CodingKey {
        case pathLabel = "path_label"
        case pathType = "path_type"
        case source
    }
}

private struct OfficialMajorRow: Decodable {
    let majorName: String

    enum CodingKeys: String, CodingKey {
        case majorName = "major_name"
    }
}
