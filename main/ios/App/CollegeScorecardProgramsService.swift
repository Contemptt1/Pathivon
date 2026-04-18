import Foundation

@MainActor
protocol OfficialProgramsServicing {
    func fetchMajors(forSchool schoolName: String) async throws -> [String]
    func fetchPaths(forSchool schoolName: String) async throws -> [AcademicPathOption]
}

@MainActor
protocol HomeLocationServicing {
    func fetchCities(forState stateName: String) async throws -> [String]
}

@MainActor
final class CollegeScorecardProgramsService: OfficialProgramsServicing {
    private enum Constants {
        static let baseURL = "https://api.data.gov/ed/collegescorecard/v1/schools"
        static let referer = "https://collegescorecard.ed.gov/data/"
        static let apiKey = "DEMO_KEY"
    }

    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func fetchMajors(forSchool schoolName: String) async throws -> [String] {
        formatPrograms(try await fetchPrograms(forSchool: schoolName))
    }

    func fetchPaths(forSchool schoolName: String) async throws -> [AcademicPathOption] {
        formatPathSuggestions(try await fetchPrograms(forSchool: schoolName))
    }

    private func fetchPrograms(forSchool schoolName: String) async throws -> [CollegeScorecardProgram] {
        let searchTarget = SchoolSearchTarget(displayName: schoolName)
        var components = URLComponents(string: Constants.baseURL)
        components?.queryItems = [
            URLQueryItem(name: "api_key", value: Constants.apiKey),
            URLQueryItem(name: "fields", value: "id,school.name,school.city,school.state,latest.programs.cip_4_digit"),
            URLQueryItem(name: "per_page", value: searchTarget.unitID == nil ? "20" : "5"),
            URLQueryItem(name: "keys_nested", value: "true"),
            URLQueryItem(name: "school.name", value: searchTarget.baseName)
        ]

        guard let url = components?.url else {
            return []
        }

        var request = URLRequest(url: url)
        request.setValue(Constants.referer, forHTTPHeaderField: "Referer")

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200..<300).contains(httpResponse.statusCode) else {
            return []
        }

        let payload = try JSONDecoder().decode(CollegeScorecardResponse.self, from: data)
        let matchedSchool = payload.results.first(where: { searchTarget.matches($0) }) ?? payload.results.first
        guard let matchedSchool else {
            return []
        }

        return matchedSchool.latest.programs.cip4Digit
    }

    private func formatPrograms(_ programs: [CollegeScorecardProgram]) -> [String] {
        let groupedCounts = Dictionary(
            grouping: programs,
            by: { normalizeProgramName($0.title) }
        )
        var seen = Set<String>()
        var ordered: [String] = []

        for program in programs.sorted(by: programSortComparator) {
            let cleanedTitle = cleanProgramTitle(program.title)
            let hasMultipleCredentials = (groupedCounts[normalizeProgramName(program.title)]?.count ?? 0) > 1
            let displayName = hasMultipleCredentials
                ? "\(cleanedTitle) (\(program.credential.title))"
                : cleanedTitle
            let normalizedDisplayName = normalizeProgramName(displayName)

            if seen.insert(normalizedDisplayName).inserted {
                ordered.append(displayName)
            }
        }

        return ordered
    }

    private func formatPathSuggestions(_ programs: [CollegeScorecardProgram]) -> [AcademicPathOption] {
        var seen = Set<String>()
        var ordered: [AcademicPathOption] = []

        for program in programs.sorted(by: programSortComparator) {
            let option = pathOption(for: program)
            let normalizedValue = normalizeProgramName("\(option.type.rawValue)::\(option.label)")

            if seen.insert(normalizedValue).inserted {
                ordered.append(option)
            }
        }

        return ordered
    }

    private func cleanProgramTitle(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\.+$", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func normalizeProgramName(_ value: String) -> String {
        cleanProgramTitle(value)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }

    private func programSortComparator(lhs: CollegeScorecardProgram, rhs: CollegeScorecardProgram) -> Bool {
        let lhsTitle = cleanProgramTitle(lhs.title)
        let rhsTitle = cleanProgramTitle(rhs.title)

        if lhsTitle.caseInsensitiveCompare(rhsTitle) == .orderedSame {
            return lhs.credential.level < rhs.credential.level
        }

        return lhsTitle.localizedCaseInsensitiveCompare(rhsTitle) == .orderedAscending
    }

    private func pathOption(for program: CollegeScorecardProgram) -> AcademicPathOption {
        let cleanedTitle = cleanProgramTitle(program.title)
        let credentialTitle = program.credential.title.lowercased()

        if credentialTitle.contains("certificate") || credentialTitle.contains("diploma") {
            return AcademicPathOption(
                label: "Certificate in \(cleanedTitle)",
                type: .certificate,
                source: "college-scorecard-live"
            )
        }

        if credentialTitle.contains("associate") || credentialTitle.contains("bachelor") {
            return AcademicPathOption(
                label: "Alternative major in \(cleanedTitle)",
                type: .major,
                source: "college-scorecard-live"
            )
        }

        if credentialTitle.contains("master") || credentialTitle.contains("doctoral") || credentialTitle.contains("professional") {
            return AcademicPathOption(
                label: "Graduate path in \(cleanedTitle)",
                type: .graduate,
                source: "college-scorecard-live"
            )
        }

        return AcademicPathOption(
            label: "\(cleanedTitle) (\(program.credential.title))",
            type: .other,
            source: "college-scorecard-live"
        )
    }
}

@MainActor
final class CollegeScorecardLocationService: HomeLocationServicing {
    private enum Constants {
        static let baseURL = "https://countriesnow.space/api/v0.1/countries/state/cities"
        static let country = "United States"
    }

    private let session: URLSession
    private var cityCache: [String: [String]] = [:]

    init(session: URLSession = .shared) {
        self.session = session
    }

    func fetchCities(forState stateName: String) async throws -> [String] {
        let trimmedState = stateName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedState.isEmpty,
              trimmedState.caseInsensitiveCompare("Out of country") != .orderedSame
        else {
            return []
        }

        if let cached = cityCache[trimmedState] {
            return cached
        }

        let ordered = try await fetchCitiesFromCountriesNow(for: trimmedState)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }

        cityCache[trimmedState] = ordered
        return ordered
    }

    private func fetchCitiesFromCountriesNow(for stateName: String) async throws -> [String] {
        guard let url = URL(string: Constants.baseURL) else {
            return []
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let payload = CountriesNowCityRequest(country: Constants.country, state: stateName)
        request.httpBody = try JSONEncoder().encode(payload)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode)
        else {
            return []
        }

        let payloadResponse = try JSONDecoder().decode(CountriesNowCityResponse.self, from: data)
        return payloadResponse.data
    }
}

private struct SchoolSearchTarget {
    let originalDisplayName: String
    let baseName: String
    let city: String?
    let state: String?
    let unitID: Int?

    init(displayName: String) {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        originalDisplayName = trimmed

        if let unitIDMatch = trimmed.firstMatch(of: #/\[UNITID (\d+)\]$/#),
           let parsedUnitID = Int(unitIDMatch.output.1) {
            unitID = parsedUnitID
            let stripped = trimmed.replacing(unitIDMatch.output.0, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            baseName = stripped
            city = nil
            state = nil
            return
        }

        if let locationMatch = trimmed.firstMatch(of: #/^(.*) \((.*), ([A-Z]{2})\)$/#) {
            baseName = String(locationMatch.output.1).trimmingCharacters(in: .whitespacesAndNewlines)
            city = String(locationMatch.output.2).trimmingCharacters(in: .whitespacesAndNewlines)
            state = String(locationMatch.output.3).trimmingCharacters(in: .whitespacesAndNewlines)
            unitID = nil
            return
        }

        baseName = trimmed
        city = nil
        state = nil
        unitID = nil
    }

    func matches(_ result: CollegeScorecardSchoolResult) -> Bool {
        if let unitID {
            return result.id == unitID
        }

        if let city, let state {
            return result.school.name.caseInsensitiveCompare(baseName) == .orderedSame &&
                result.school.city.caseInsensitiveCompare(city) == .orderedSame &&
                result.school.state.caseInsensitiveCompare(state) == .orderedSame
        }

        return result.school.name.caseInsensitiveCompare(baseName) == .orderedSame ||
            result.school.name.caseInsensitiveCompare(originalDisplayName) == .orderedSame
    }
}

private struct CollegeScorecardResponse: Decodable {
    let results: [CollegeScorecardSchoolResult]
}

private struct CollegeScorecardSchoolResult: Decodable {
    let id: Int
    let school: CollegeScorecardSchool
    let latest: CollegeScorecardLatest
}

private struct CollegeScorecardSchool: Decodable {
    let name: String
    let city: String
    let state: String
}

private struct CountriesNowCityRequest: Encodable {
    let country: String
    let state: String
}

private struct CountriesNowCityResponse: Decodable {
    let error: Bool
    let msg: String
    let data: [String]
}

private struct CollegeScorecardLatest: Decodable {
    let programs: CollegeScorecardPrograms
}

private struct CollegeScorecardPrograms: Decodable {
    let cip4Digit: [CollegeScorecardProgram]

    enum CodingKeys: String, CodingKey {
        case cip4Digit = "cip_4_digit"
    }
}

private struct CollegeScorecardProgram: Decodable {
    let code: String
    let title: String
    let credential: CollegeScorecardCredential
}

private struct CollegeScorecardCredential: Decodable {
    let level: Int
    let title: String
}

@MainActor
final class DemoOfficialProgramsService: OfficialProgramsServicing {
    func fetchMajors(forSchool schoolName: String) async throws -> [String] {
        []
    }

    func fetchPaths(forSchool schoolName: String) async throws -> [AcademicPathOption] {
        []
    }
}

@MainActor
final class DemoHomeLocationService: HomeLocationServicing {
    func fetchCities(forState stateName: String) async throws -> [String] {
        []
    }
}
