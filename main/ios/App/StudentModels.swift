import Foundation

enum AcademicPathType: String, Codable, CaseIterable, Equatable {
    case major
    case minor
    case certificate
    case concentration
    case preProfessional
    case graduate
    case other

    var title: String {
        switch self {
        case .major:
            return "Major"
        case .minor:
            return "Minor"
        case .certificate:
            return "Certificate"
        case .concentration:
            return "Concentration"
        case .preProfessional:
            return "Pre-professional"
        case .graduate:
            return "Graduate"
        case .other:
            return "Other"
        }
    }

    static func inferred(from label: String) -> AcademicPathType {
        let lowered = label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lowered.hasPrefix("minor in ") {
            return .minor
        }
        if lowered.hasPrefix("certificate in ") {
            return .certificate
        }
        if lowered.hasPrefix("concentration in ") {
            return .concentration
        }
        if lowered.hasPrefix("pre-") || lowered.contains("pre-law") || lowered.contains("pre-med") {
            return .preProfessional
        }
        if lowered.hasPrefix("graduate path in ") {
            return .graduate
        }
        if lowered.hasPrefix("alternative major in ") || lowered.hasPrefix("double major in ") {
            return .major
        }
        return .other
    }
}

struct AcademicPathOption: Codable, Equatable, Hashable {
    let label: String
    let type: AcademicPathType
    let source: String?

    init(label: String, type: AcademicPathType, source: String? = nil) {
        self.label = label
        self.type = type
        self.source = source
    }
}

struct VerifiedSchool: Codable, Equatable, Identifiable {
    let name: String
    let domains: [String]

    var id: String {
        name
    }

    init(name: String, domains: [String]) {
        self.name = name
        self.domains = domains
    }

    func matches(name query: String) -> Bool {
        name.caseInsensitiveCompare(query.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
    }

    func matches(email: String) -> Bool {
        guard let domain = email.split(separator: "@").last?.lowercased() else {
            return false
        }

        return domains.contains { domain == $0 || domain.hasSuffix(".\($0)") }
    }
}

enum RelocationPreference: String, Codable, CaseIterable, Equatable {
    case yes
    case no
    case maybe

    var title: String {
        switch self {
        case .yes:
            return "Yes"
        case .no:
            return "No"
        case .maybe:
            return "Maybe"
        }
    }
}

enum CostSensitivity: String, Codable, CaseIterable, Equatable {
    case low
    case medium
    case high

    var title: String {
        rawValue.capitalized
    }
}

enum AcademicStartingPoint: String, Codable, CaseIterable, Equatable {
    case declaredMajor = "declared_major"
    case undecided = "undecided"
    case switchingMajor = "switching_major"
    case addingSecondaryPath = "adding_secondary_path"

    var title: String {
        switch self {
        case .declaredMajor:
            return "I have a declared major"
        case .undecided:
            return "I'm undecided"
        case .switchingMajor:
            return "I'm thinking about changing majors"
        case .addingSecondaryPath:
            return "I want to add a minor, certificate, or second path"
        }
    }
}

struct StudentProfile: Codable, Equatable {
    var username: String
    var preferredName: String
    var avatarImageData: Data?
    var firstName: String
    var lastName: String
    var middleInitial: String
    var dateOfBirth: Date?
    var schoolEmail: String
    var homeCity: String
    var homeState: String
    var school: String
    var verifiedSchoolName: String
    var isSchoolVerified: Bool
    var standing: String
    var academicStartingPoint: AcademicStartingPoint?
    var currentMajor: String?
    var alternateMajor: String
    var alternatePathType: AcademicPathType
    var additionalPaths: [String]
    var additionalPathTypes: [AcademicPathType]
    var graduationYear: String
    var primaryGoal: String
    var preferredLocationState: String
    var preferredLocationCity: String
    var willingToRelocate: RelocationPreference?
    var costSensitivity: CostSensitivity?

    var isOpenToAnywhereInUS: Bool {
        preferredLocationState.caseInsensitiveCompare("Open to anywhere in the U.S.") == .orderedSame
    }

    var hasCompletedAccountSetup: Bool {
        !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !preferredName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var isPreferredLocationOutOfCountry: Bool {
        preferredLocationState.caseInsensitiveCompare("Out of country") == .orderedSame
    }

    var preferredLocationSummary: String {
        if isOpenToAnywhereInUS || isPreferredLocationOutOfCountry {
            return preferredLocationState
        }

        let location = [preferredLocationCity, preferredLocationState]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")

        return location
    }

    var preferredRegion: String {
        preferredLocationSummary
    }

    var requiresCurrentMajor: Bool {
        switch academicStartingPoint {
        case .declaredMajor, .switchingMajor, .addingSecondaryPath:
            return true
        case .undecided, .none:
            return false
        }
    }

    var currentMajorValue: String {
        currentMajor?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    var hasCompletedOnboarding: Bool {
        let hasPreferredDestination = isOpenToAnywhereInUS ||
            isPreferredLocationOutOfCountry ||
            (
                !preferredLocationState.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                !preferredLocationCity.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            )

        return !firstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !lastName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            dateOfBirth != nil &&
            !schoolEmail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !homeCity.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !homeState.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !school.isEmpty &&
            !standing.isEmpty &&
            academicStartingPoint != nil &&
            (!requiresCurrentMajor || !currentMajorValue.isEmpty) &&
            !graduationYear.isEmpty &&
            !primaryGoal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            hasPreferredDestination
    }

    var displayName: String {
        let preferred = preferredName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !preferred.isEmpty {
            return preferred
        }

        return [firstName, middleInitial, lastName]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    var summaryLine: String {
        let academicContext = currentMajorValue.isEmpty
            ? (academicStartingPoint?.title ?? "Academic path not set")
            : currentMajorValue
        return "\(standing) • \(academicContext) • Graduation \(graduationYear)"
    }

    var identityLine: String {
        let dob = formattedDateOfBirth ?? "DOB not set"
        let location = [homeCity, homeState]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")

        if location.isEmpty {
            return "\(dob) • \(schoolEmail)"
        }

        return "\(dob) • \(schoolEmail) • \(location)"
    }

    var formattedDateOfBirth: String? {
        guard let dateOfBirth else {
            return nil
        }

        return Self.dateFormatter.string(from: dateOfBirth)
    }

    var decisionSummary: [String] {
        var values = [[homeCity, homeState]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: ", "),
            academicStartingPoint?.title ?? "",
            primaryGoal,
            preferredLocationSummary]
        if !isOpenToAnywhereInUS, let willingToRelocate {
            values.append("Relocate: \(willingToRelocate.title)")
        }
        if let costSensitivity {
            values.append("Cost: \(costSensitivity.title)")
        }
        return values.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    static let sample = StudentProfile(
        username: "",
        preferredName: "",
        avatarImageData: nil,
        firstName: "",
        lastName: "",
        middleInitial: "",
        dateOfBirth: nil,
        schoolEmail: "",
        homeCity: "",
        homeState: "",
        school: "",
        verifiedSchoolName: "",
        isSchoolVerified: false,
        standing: "",
        academicStartingPoint: nil,
        currentMajor: nil,
        alternateMajor: "",
        alternatePathType: .major,
        additionalPaths: [],
        additionalPathTypes: [],
        graduationYear: "",
        primaryGoal: "",
        preferredLocationState: "",
        preferredLocationCity: "",
        willingToRelocate: nil,
        costSensitivity: nil
    )

    private enum CodingKeys: String, CodingKey {
        case username
        case preferredName
        case avatarImageData
        case firstName
        case lastName
        case middleInitial
        case dateOfBirth
        case schoolEmail
        case homeCity
        case homeState
        case school
        case verifiedSchoolName
        case isSchoolVerified
        case standing
        case academicStartingPoint
        case currentMajor
        case alternateMajor
        case alternatePathType
        case additionalPaths
        case additionalPathTypes
        case graduationYear
        case primaryGoal
        case preferredLocationState
        case preferredLocationCity
        case preferredRegion
        case willingToRelocate
        case costSensitivity
        case fullName
        case email
        case careerInterests
    }

    init(
        username: String,
        preferredName: String,
        avatarImageData: Data?,
        firstName: String,
        lastName: String,
        middleInitial: String,
        dateOfBirth: Date?,
        schoolEmail: String,
        homeCity: String,
        homeState: String,
        school: String,
        verifiedSchoolName: String,
        isSchoolVerified: Bool,
        standing: String,
        academicStartingPoint: AcademicStartingPoint? = nil,
        currentMajor: String?,
        alternateMajor: String,
        alternatePathType: AcademicPathType = .major,
        additionalPaths: [String] = [],
        additionalPathTypes: [AcademicPathType] = [],
        graduationYear: String,
        primaryGoal: String,
        preferredLocationState: String,
        preferredLocationCity: String,
        willingToRelocate: RelocationPreference? = nil,
        costSensitivity: CostSensitivity? = nil
    ) {
        self.username = username
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        self.preferredName = preferredName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.avatarImageData = avatarImageData
        self.firstName = firstName
        self.lastName = lastName
        self.middleInitial = middleInitial
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
            .prefix(1)
            .description
        self.dateOfBirth = dateOfBirth
        self.schoolEmail = schoolEmail
        self.homeCity = homeCity
        self.homeState = homeState
        self.school = school
        self.verifiedSchoolName = verifiedSchoolName
        self.isSchoolVerified = isSchoolVerified
        self.standing = standing
        self.academicStartingPoint = academicStartingPoint
        self.currentMajor = currentMajor?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.alternateMajor = alternateMajor
        self.additionalPaths = additionalPaths
        self.alternatePathType = alternatePathType
        self.additionalPathTypes = StudentProfile.normalizedPathTypes(
            additionalPathTypes,
            matching: additionalPaths
        )
        self.graduationYear = graduationYear
        self.primaryGoal = primaryGoal
        self.preferredLocationState = preferredLocationState
        self.preferredLocationCity = preferredLocationCity
        self.willingToRelocate = preferredLocationState.caseInsensitiveCompare("Open to anywhere in the U.S.") == .orderedSame
            ? nil
            : willingToRelocate
        self.costSensitivity = costSensitivity
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let fallbackFullName = try container.decodeIfPresent(String.self, forKey: .fullName) ?? ""
        let fallbackName = Self.nameComponents(from: fallbackFullName)
        username = try container.decodeIfPresent(String.self, forKey: .username) ?? ""
        preferredName = try container.decodeIfPresent(String.self, forKey: .preferredName) ?? ""
        avatarImageData = try container.decodeIfPresent(Data.self, forKey: .avatarImageData)
        firstName = try container.decodeIfPresent(String.self, forKey: .firstName) ?? fallbackName.firstName
        lastName = try container.decodeIfPresent(String.self, forKey: .lastName) ?? fallbackName.lastName
        middleInitial = (
            try container.decodeIfPresent(String.self, forKey: .middleInitial) ?? fallbackName.middleInitial
        )
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
            .prefix(1)
            .description
        dateOfBirth = try container.decodeIfPresent(Date.self, forKey: .dateOfBirth)
        schoolEmail = try container.decodeIfPresent(String.self, forKey: .schoolEmail)
            ?? (try container.decodeIfPresent(String.self, forKey: .email) ?? "")
        homeCity = try container.decodeIfPresent(String.self, forKey: .homeCity) ?? ""
        homeState = try container.decodeIfPresent(String.self, forKey: .homeState) ?? ""
        school = try container.decode(String.self, forKey: .school)
        verifiedSchoolName = try container.decode(String.self, forKey: .verifiedSchoolName)
        isSchoolVerified = try container.decode(Bool.self, forKey: .isSchoolVerified)
        standing = try container.decode(String.self, forKey: .standing)
        academicStartingPoint = try container.decodeIfPresent(AcademicStartingPoint.self, forKey: .academicStartingPoint)
        let decodedCurrentMajor = try container.decodeIfPresent(String.self, forKey: .currentMajor)
        let normalizedCurrentMajor = decodedCurrentMajor?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        currentMajor = normalizedCurrentMajor.isEmpty ? nil : decodedCurrentMajor
        alternateMajor = try container.decode(String.self, forKey: .alternateMajor)
        alternatePathType = try container.decodeIfPresent(AcademicPathType.self, forKey: .alternatePathType)
            ?? AcademicPathType.inferred(from: alternateMajor)
        additionalPaths = try container.decodeIfPresent([String].self, forKey: .additionalPaths) ?? []
        additionalPathTypes = StudentProfile.normalizedPathTypes(
            try container.decodeIfPresent([AcademicPathType].self, forKey: .additionalPathTypes) ?? [],
            matching: additionalPaths
        )
        graduationYear = try container.decode(String.self, forKey: .graduationYear)
        primaryGoal = try container.decodeIfPresent(String.self, forKey: .primaryGoal)
            ?? (try container.decodeIfPresent(String.self, forKey: .careerInterests) ?? "")
        let storedPreferredRegion = try container.decodeIfPresent(String.self, forKey: .preferredRegion) ?? ""
        let storedPreferredLocationState = try container.decodeIfPresent(String.self, forKey: .preferredLocationState) ?? ""
        let storedPreferredLocationCity = try container.decodeIfPresent(String.self, forKey: .preferredLocationCity) ?? ""
        let preferredLocation = Self.parsePreferredLocation(
            state: storedPreferredLocationState,
            city: storedPreferredLocationCity,
            legacyRegion: storedPreferredRegion
        )
        preferredLocationState = preferredLocation.state
        preferredLocationCity = preferredLocation.city
        willingToRelocate = try container.decodeIfPresent(RelocationPreference.self, forKey: .willingToRelocate)
        if preferredLocationState.caseInsensitiveCompare("Open to anywhere in the U.S.") == .orderedSame {
            willingToRelocate = nil
        }
        costSensitivity = try container.decodeIfPresent(CostSensitivity.self, forKey: .costSensitivity)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(username, forKey: .username)
        try container.encode(preferredName, forKey: .preferredName)
        try container.encodeIfPresent(avatarImageData, forKey: .avatarImageData)
        try container.encode(firstName, forKey: .firstName)
        try container.encode(lastName, forKey: .lastName)
        try container.encode(middleInitial, forKey: .middleInitial)
        try container.encodeIfPresent(dateOfBirth, forKey: .dateOfBirth)
        try container.encode(schoolEmail, forKey: .schoolEmail)
        try container.encode(homeCity, forKey: .homeCity)
        try container.encode(homeState, forKey: .homeState)
        try container.encode(school, forKey: .school)
        try container.encode(verifiedSchoolName, forKey: .verifiedSchoolName)
        try container.encode(isSchoolVerified, forKey: .isSchoolVerified)
        try container.encode(standing, forKey: .standing)
        try container.encodeIfPresent(academicStartingPoint, forKey: .academicStartingPoint)
        try container.encodeIfPresent(currentMajor, forKey: .currentMajor)
        try container.encode(alternateMajor, forKey: .alternateMajor)
        try container.encode(alternatePathType, forKey: .alternatePathType)
        try container.encode(additionalPaths, forKey: .additionalPaths)
        try container.encode(additionalPathTypes, forKey: .additionalPathTypes)
        try container.encode(graduationYear, forKey: .graduationYear)
        try container.encode(primaryGoal, forKey: .primaryGoal)
        try container.encode(preferredLocationState, forKey: .preferredLocationState)
        try container.encode(preferredLocationCity, forKey: .preferredLocationCity)
        try container.encode(preferredRegion, forKey: .preferredRegion)
        if isOpenToAnywhereInUS {
            try container.encodeNil(forKey: .willingToRelocate)
        } else {
            try container.encodeIfPresent(willingToRelocate, forKey: .willingToRelocate)
        }
        try container.encodeIfPresent(costSensitivity, forKey: .costSensitivity)
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()

    private static func normalizedPathTypes(
        _ pathTypes: [AcademicPathType],
        matching paths: [String]
    ) -> [AcademicPathType] {
        paths.enumerated().map { index, path in
            if index < pathTypes.count {
                return pathTypes[index]
            }

            return AcademicPathType.inferred(from: path)
        }
    }

    private static func nameComponents(from fullName: String) -> (firstName: String, lastName: String, middleInitial: String) {
        let parts = fullName
            .split(separator: " ")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard let first = parts.first else {
            return ("", "", "")
        }

        if parts.count == 1 {
            return (first, "", "")
        }

        let last = parts.last ?? ""
        let middle = parts.count > 2 ? String(parts[1].prefix(1)).uppercased() : ""
        return (first, last, middle)
    }

    private static func parsePreferredLocation(
        state: String,
        city: String,
        legacyRegion: String
    ) -> (state: String, city: String) {
        let trimmedState = state.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedCity = city.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedState.isEmpty || !trimmedCity.isEmpty {
            return (trimmedState, trimmedCity)
        }

        let trimmedLegacy = legacyRegion.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedLegacy.isEmpty {
            return ("", "")
        }

        if trimmedLegacy.caseInsensitiveCompare("Open to anywhere in the U.S.") == .orderedSame ||
            trimmedLegacy.caseInsensitiveCompare("Out of country") == .orderedSame {
            return (trimmedLegacy, "")
        }

        if let commaIndex = trimmedLegacy.firstIndex(of: ",") {
            let cityPart = String(trimmedLegacy[..<commaIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
            let statePart = String(trimmedLegacy[trimmedLegacy.index(after: commaIndex)...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return (statePart, cityPart)
        }

        return (trimmedLegacy, "")
    }
}

struct SessionSnapshot: Codable {
    var isAuthenticated: Bool
    var isOnboarded: Bool
    var profile: StudentProfile
}

enum SchoolDirectory {
    private static let consumerEmailDomains: Set<String> = [
        "gmail.com",
        "googlemail.com",
        "icloud.com",
        "me.com",
        "mac.com",
        "yahoo.com",
        "hotmail.com",
        "outlook.com",
        "live.com",
        "msn.com",
        "aol.com",
        "proton.me",
        "protonmail.com"
    ]

    static func normalizedSchoolName(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func isOutOfCountrySelection(_ schoolName: String) -> Bool {
        normalizedSchoolName(schoolName).caseInsensitiveCompare("Out of country") == .orderedSame
    }

    static func emailDomain(for email: String) -> String? {
        guard let domain = email.split(separator: "@").last else {
            return nil
        }

        return domain.lowercased()
    }

    static func isAcademicEmail(_ email: String) -> Bool {
        guard let domain = emailDomain(for: email) else {
            return false
        }

        return domain.hasSuffix(".edu")
    }

    static func isInstitutionalEmail(_ email: String) -> Bool {
        guard let domain = emailDomain(for: email) else {
            return false
        }

        if isAcademicEmail(email) {
            return true
        }

        return domain.contains(".") && !consumerEmailDomains.contains(domain)
    }

    static func isVerifiedSchoolEmail(email: String, schoolName: String) -> Bool {
        if isOutOfCountrySelection(schoolName) {
            return isInstitutionalEmail(email)
        }

        return isAcademicEmail(email)
    }
}

enum OnboardingOptions {
    static let schools = ["Out of country"] + InstitutionDirectory.schools

    static let schoolYears = [
        "Dual-enrollment student",
        "First year",
        "Sophomore",
        "Junior",
        "Senior",
        "Fifth-year / extended-degree student",
        "Certificate student",
        "Associate degree student",
        "Post-baccalaureate student",
        "Graduate student",
        "Professional student",
        "Transfer student"
    ]

    static let graduationYears: [String] = {
        let currentYear = Calendar.current.component(.year, from: .now)
        return Array(currentYear...(currentYear + 12)).map(String.init)
    }()

    static let majors = Array(Set([
        "Accounting",
        "Acting",
        "Advertising",
        "Aerospace Engineering",
        "Agribusiness",
        "Agricultural Engineering",
        "Agricultural Science",
        "Animal Science",
        "Animation",
        "Anthropology",
        "Applied Mathematics",
        "Architecture",
        "Art Education",
        "Art History",
        "Artificial Intelligence",
        "Athletic Training",
        "Aviation Management",
        "Biochemistry",
        "Biology",
        "Biomedical Engineering",
        "Biomedical Sciences",
        "Biophysics",
        "Biostatistics",
        "Broadcast Journalism",
        "Business Analytics",
        "Business Administration",
        "Chemical Engineering",
        "Chemistry",
        "Civil Engineering",
        "Classics",
        "Clinical Psychology",
        "Cognitive Science",
        "Communication",
        "Communication Design",
        "Community Health",
        "Comparative Literature",
        "Computational Biology",
        "Computer Engineering",
        "Computer Science",
        "Construction Management",
        "Criminal Justice",
        "Cybersecurity",
        "Dance",
        "Data Science",
        "Dentistry",
        "Digital Media",
        "Early Childhood Education",
        "Economics",
        "Education",
        "Electrical Engineering",
        "Elementary Education",
        "Emergency Management",
        "Engineering Physics",
        "English",
        "Entrepreneurship",
        "Environmental Engineering",
        "Environmental Science",
        "Fashion Design",
        "Film and Media Studies",
        "Finance",
        "Food Science",
        "Forensic Science",
        "Game Design",
        "Genetics",
        "Geography",
        "Geology",
        "Graphic Design",
        "Health Administration",
        "Health Sciences",
        "History",
        "Hospitality Management",
        "Human Biology",
        "Human Development",
        "Human Resources",
        "Industrial Design",
        "Industrial Engineering",
        "Informatics",
        "Information Systems",
        "Information Technology",
        "Interior Design",
        "International Business",
        "International Relations",
        "Journalism",
        "Kinesiology",
        "Law",
        "Linguistics",
        "Management",
        "Marine Biology",
        "Marketing",
        "Mathematics",
        "Mechanical Engineering",
        "Media Production",
        "Medical Laboratory Science",
        "Medicine",
        "Microbiology",
        "Music",
        "Music Business",
        "Music Education",
        "Neuroscience",
        "Nursing",
        "Nutrition",
        "Occupational Therapy",
        "Operations Management",
        "Performing Arts",
        "Pharmacy",
        "Philosophy",
        "Physics",
        "Political Science",
        "Pre-Dental Studies",
        "Pre-Law Studies",
        "Pre-Medical Studies",
        "Product Design",
        "Public Administration",
        "Public Policy",
        "Psychology",
        "Public Health",
        "Public Relations",
        "Real Estate",
        "Religious Studies",
        "Sociology",
        "Software Engineering",
        "Speech-Language Pathology",
        "Sport Management",
        "Statistics",
        "Supply Chain Management",
        "Systems Engineering",
        "Teacher Education",
        "Theater",
        "Urban Planning",
        "User Experience Design",
        "Veterinary Medicine"
    ])).sorted()

    static let pathOptions = [
        AcademicPathOption(label: "Alternative major in Computer Science", type: .major),
        AcademicPathOption(label: "Alternative major in Economics", type: .major),
        AcademicPathOption(label: "Alternative major in Finance", type: .major),
        AcademicPathOption(label: "Alternative major in Information Systems", type: .major),
        AcademicPathOption(label: "Alternative major in Marketing", type: .major),
        AcademicPathOption(label: "Alternative major in Public Health", type: .major),
        AcademicPathOption(label: "Alternative major in Psychology", type: .major),
        AcademicPathOption(label: "Double major in Data Science", type: .major),
        AcademicPathOption(label: "Double major in Mathematics", type: .major),
        AcademicPathOption(label: "Minor in Business", type: .minor),
        AcademicPathOption(label: "Minor in Data Science", type: .minor),
        AcademicPathOption(label: "Minor in Entrepreneurship", type: .minor),
        AcademicPathOption(label: "Minor in Political Science", type: .minor),
        AcademicPathOption(label: "Minor in Public Policy", type: .minor),
        AcademicPathOption(label: "Certificate in Applied Analytics", type: .certificate),
        AcademicPathOption(label: "Certificate in Entrepreneurship", type: .certificate),
        AcademicPathOption(label: "Certificate in Product Management", type: .certificate),
        AcademicPathOption(label: "Certificate in UX Design", type: .certificate),
        AcademicPathOption(label: "Interdisciplinary path in Human-Centered Design", type: .other),
        AcademicPathOption(label: "Interdisciplinary path in Technology and Policy", type: .other),
        AcademicPathOption(label: "Pre-law track", type: .preProfessional),
        AcademicPathOption(label: "Pre-med track", type: .preProfessional)
    ]

    static let primaryGoals = [
        "Maximize salary",
        "Improve job stability",
        "Graduate on time",
        "Reduce debt",
        "Find the best-fit path",
        "Prepare for graduate school",
        "Keep options flexible",
        "Enter the workforce quickly"
    ]

    static let states = [
        "Alabama",
        "Alaska",
        "Arizona",
        "Arkansas",
        "California",
        "Colorado",
        "Connecticut",
        "Delaware",
        "District of Columbia",
        "Florida",
        "Georgia",
        "Hawaii",
        "Idaho",
        "Illinois",
        "Indiana",
        "Iowa",
        "Kansas",
        "Kentucky",
        "Louisiana",
        "Maine",
        "Maryland",
        "Massachusetts",
        "Michigan",
        "Minnesota",
        "Mississippi",
        "Missouri",
        "Montana",
        "Nebraska",
        "Nevada",
        "New Hampshire",
        "New Jersey",
        "New Mexico",
        "New York",
        "North Carolina",
        "North Dakota",
        "Ohio",
        "Oklahoma",
        "Oregon",
        "Pennsylvania",
        "Rhode Island",
        "South Carolina",
        "South Dakota",
        "Tennessee",
        "Texas",
        "Utah",
        "Vermont",
        "Virginia",
        "Washington",
        "West Virginia",
        "Wisconsin",
        "Wyoming",
        "Puerto Rico",
        "U.S. Virgin Islands",
        "Guam",
        "Northern Mariana Islands",
        "American Samoa",
        "Federated States of Micronesia",
        "Marshall Islands",
        "Palau",
        "Out of country"
    ]

    static let destinationStates = states.filter { $0.caseInsensitiveCompare("Out of country") != .orderedSame } + [
        "Open to anywhere in the U.S.",
        "Out of country"
    ]

    static let stateCodes: [String: String] = [
        "Alabama": "AL",
        "Alaska": "AK",
        "Arizona": "AZ",
        "Arkansas": "AR",
        "California": "CA",
        "Colorado": "CO",
        "Connecticut": "CT",
        "Delaware": "DE",
        "District of Columbia": "DC",
        "Florida": "FL",
        "Georgia": "GA",
        "Hawaii": "HI",
        "Idaho": "ID",
        "Illinois": "IL",
        "Indiana": "IN",
        "Iowa": "IA",
        "Kansas": "KS",
        "Kentucky": "KY",
        "Louisiana": "LA",
        "Maine": "ME",
        "Maryland": "MD",
        "Massachusetts": "MA",
        "Michigan": "MI",
        "Minnesota": "MN",
        "Mississippi": "MS",
        "Missouri": "MO",
        "Montana": "MT",
        "Nebraska": "NE",
        "Nevada": "NV",
        "New Hampshire": "NH",
        "New Jersey": "NJ",
        "New Mexico": "NM",
        "New York": "NY",
        "North Carolina": "NC",
        "North Dakota": "ND",
        "Ohio": "OH",
        "Oklahoma": "OK",
        "Oregon": "OR",
        "Pennsylvania": "PA",
        "Rhode Island": "RI",
        "South Carolina": "SC",
        "South Dakota": "SD",
        "Tennessee": "TN",
        "Texas": "TX",
        "Utah": "UT",
        "Vermont": "VT",
        "Virginia": "VA",
        "Washington": "WA",
        "West Virginia": "WV",
        "Wisconsin": "WI",
        "Wyoming": "WY",
        "Puerto Rico": "PR",
        "U.S. Virgin Islands": "VI",
        "Guam": "GU",
        "Northern Mariana Islands": "MP",
        "American Samoa": "AS",
        "Federated States of Micronesia": "FM",
        "Marshall Islands": "MH",
        "Palau": "PW",
    ]

    static func stateCode(for stateName: String) -> String? {
        stateCodes[stateName]
    }

    static let preferredRegions = [
        "Stay near my current school",
        "Stay in my current state",
        "Southeast",
        "Northeast",
        "Midwest",
        "Southwest",
        "West",
        "Open to anywhere in the U.S.",
        "Out of country"
    ]
}

struct InsightSnapshot {
    let headline: String
    let detail: String
    let tradeoff: String
    let upside: String
    let confidence: String

    static let sample = InsightSnapshot(
        headline: "Switching now still looks manageable with one contained delay.",
        detail: "Take one technical prerequisite next term while keeping the analytics internship track active.",
        tradeoff: "+0 to +1 semester if registration stays on track",
        upside: "+$12k median early-career earnings delta",
        confidence: "Directional estimate from profile and public outcomes"
    )
}

struct SnapshotMetric: Identifiable {
    let id = UUID()
    let label: String
    let value: String
    let note: String

    static let sample: [SnapshotMetric] = [
        SnapshotMetric(
            label: "Time-to-degree risk",
            value: "Low now",
            note: "The switch stays in range if the prerequisite chain begins next term."
        ),
        SnapshotMetric(
            label: "Career optionality",
            value: "Upward",
            note: "Both strategy and technical roles remain reachable under the alternate path."
        ),
        SnapshotMetric(
            label: "Readiness gap",
            value: "2 moves",
            note: "A portfolio project and one technical proof point would close the main gap."
        )
    ]
}

struct ComparisonMetric: Identifiable {
    let id = UUID()
    let title: String
    let currentValue: String
    let alternateValue: String
    let note: String

    static let sample: [ComparisonMetric] = [
        ComparisonMetric(
            title: "Median early-career pay",
            currentValue: "$61k",
            alternateValue: "$73k",
            note: "The alternate path raises ceiling, but only if the switch happens early enough."
        ),
        ComparisonMetric(
            title: "Time to graduation",
            currentValue: "On track",
            alternateValue: "+0 to +1 semester",
            note: "Delay remains controlled while core credits still transfer cleanly."
        ),
        ComparisonMetric(
            title: "Internship fit",
            currentValue: "Business analytics",
            alternateValue: "Product + data",
            note: "Either path is viable, but the alternate path widens technical role access."
        ),
        ComparisonMetric(
            title: "Workload intensity",
            currentValue: "Moderate",
            alternateValue: "Higher",
            note: "Math and prerequisite density rise, so term pacing matters more."
        )
    ]
}

struct SemesterMilestone: Identifiable {
    let id = UUID()
    let phase: String
    let title: String
    let detail: String

    static let sample: [SemesterMilestone] = [
        SemesterMilestone(
            phase: "This week",
            title: "Lock the baseline",
            detail: "Confirm completed credits, transferability, and the first prerequisite gate."
        ),
        SemesterMilestone(
            phase: "Registration window",
            title: "Build a controlled term",
            detail: "Pair one harder technical course with one proven-strength course to reduce burnout risk."
        ),
        SemesterMilestone(
            phase: "Before recruiting",
            title: "Create one proof asset",
            detail: "Turn a class project or side project into a portfolio story that supports internship applications."
        )
    ]
}

enum PreviewLibrary {
    static let nextMoves = [
        "Meet with advising before course registration closes.",
        "Reserve one technical prerequisite and one resume-advancing elective.",
        "Ship one analytics or product project before recruiting peaks."
    ]

    static let savedScenarios = [
        "Stay in Economics and optimize for analytics recruiting",
        "Switch to Computer Science with product-focused electives",
        "Keep Economics major and add technical minor options later"
    ]

    static let dataSources = [
        "College Scorecard for outcome ranges",
        "BLS for wage and outlook context",
        "O*NET for skill mapping",
        "Student-entered profile and goal data"
    ]
}
