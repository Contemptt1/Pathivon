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

enum RecommendationRunSource: String, Codable, Equatable {
    case onboarding = "onboarding"
    case profileUpdate = "profile_update"
    case accountSetup = "account_setup"
    case resync = "resync"
}

enum AccountModeration {
    private static let blockedTerms: [String] = [
        "asshole", "bastard", "bitch", "bullshit", "cock", "cunt", "damn",
        "dick", "fag", "faggot", "fuck", "fucked", "fucker", "fucking",
        "motherfucker", "nigger", "nigga", "penis", "porn", "pussy",
        "shit", "slut", "whore"
    ]

    static func firstBlockedField(
        username: String,
        preferredName: String,
        firstName: String,
        lastName: String,
        middleInitial: String
    ) -> String? {
        let checks: [(label: String, value: String)] = [
            ("username", username),
            ("preferred name", preferredName),
            ("first name", firstName),
            ("last name", lastName),
            ("middle initial", middleInitial)
        ]

        for check in checks {
            if containsBlockedLanguage(check.value) {
                return check.label
            }
        }

        return nil
    }

    static func containsBlockedLanguage(_ value: String) -> Bool {
        let normalized = normalizedValue(value)
        guard !normalized.isEmpty else {
            return false
        }

        return blockedTerms.contains { normalized.contains($0) }
    }

    private static func normalizedValue(_ value: String) -> String {
        value
            .lowercased()
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .replacingOccurrences(of: "[^a-z0-9]", with: "", options: .regularExpression)
    }
}

/// Onboarding remodel (P1) — the birthday age gate. Birthday is collected at
/// signup for **compliance only** (age-gating / COPPA / App Store age rating),
/// not profiling. Founder decision D1 (ratified 2026-07-11): the floor is 13+.
/// Under-13 gets a neutral, non-shaming ineligibility screen. Age math is
/// calendar-correct (a user is 13 on their 13th birthday, not the day after).
enum AgeGate {
    static let minimumAge = 13

    /// Calendar-correct completed years between `birthDate` and `referenceDate`.
    static func age(birthDate: Date, asOf referenceDate: Date = .now) -> Int {
        let calendar = Calendar(identifier: .gregorian)
        let components = calendar.dateComponents([.year], from: birthDate, to: referenceDate)
        return max(0, components.year ?? 0)
    }

    /// True when the person is at least `minimumAge` on `referenceDate`. The
    /// 13th-birthday boundary counts as eligible.
    static func meetsMinimum(birthDate: Date, asOf referenceDate: Date = .now) -> Bool {
        age(birthDate: birthDate, asOf: referenceDate) >= minimumAge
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
    /// D12: set locally the moment a 6-digit email OTP is confirmed. Distinct
    /// from `isSchoolVerified` (the domain check) — this proves inbox
    /// ownership, not domain eligibility. Server persistence is gated behind
    /// `SchoolEmailVerificationConfig.serverPersistenceEnabled` until the
    /// `school_email_verified_at` column exists in Supabase.
    var schoolEmailVerifiedAt: Date?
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

    /// Onboarding remodel (P1) — the *base account* gate. A base account needs
    /// only a username and a birthday (email is implied by auth). This replaces
    /// the heavy `hasCompletedPathFinderProfile` predicate for routing: the
    /// academic/decision/identity fields now belong to the simulator seam, not
    /// to having an account. See onboarding-remodel-plan §3.
    var hasCompletedBaseAccount: Bool {
        !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        dateOfBirth != nil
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

    /// Onboarding remodel (P1) — renamed from `hasCompletedOnboarding`. This is
    /// the *heavy* Path Finder profile predicate (real name, academic, decision,
    /// location). It no longer gates app routing — it is consumed by
    /// `PathScenarioEngine` to decide whether a deterministic scenario can be
    /// generated, and by the profile/simulator surfaces. See plan §3.
    var hasCompletedPathFinderProfile: Bool {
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

    /// Simulator remodel (S1) — the trimmed My Path intake predicate (plan §2).
    /// The interview collects only what the engine scores on, so this is far
    /// lighter than `hasCompletedPathFinderProfile`: no real name, no
    /// schoolEmail (that stays in the D12 verification flow), no home city/state,
    /// no graduation year, and preferred location is optional (absent ⇒ neutral).
    ///
    /// Required: school · standing · academicStartingPoint · currentMajor (where
    /// the starting point implies one) · primaryGoal · costSensitivity ·
    /// willingToRelocate (unless open-to-anywhere, where it is nil by design) ·
    /// the comparison set (alternate/additional path) where the starting point
    /// makes it relevant. Both the old predicate and this one live side by side —
    /// `hasCompletedPathFinderProfile` and its consumers are retired in S2, not S1.
    var hasCompletedMyPathIntake: Bool {
        guard !school.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        guard !standing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        guard academicStartingPoint != nil else { return false }
        guard !requiresCurrentMajor || !currentMajorValue.isEmpty else { return false }
        guard !primaryGoal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        guard costSensitivity != nil else { return false }

        // Relocation is required unless the student is open to anywhere in the
        // U.S. (in which case `willingToRelocate` is nil by construction and
        // location is treated as neutral).
        if !isOpenToAnywhereInUS && willingToRelocate == nil { return false }

        // The comparison set earns its place only where the starting point
        // implies one: a switch needs an alternate; an added path needs a
        // secondary path. A declared/undecided anchor does not require one.
        switch academicStartingPoint {
        case .switchingMajor:
            if alternateMajor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return false }
        case .addingSecondaryPath:
            let hasAlternate = !alternateMajor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let hasAdditional = !additionalPaths.isEmpty
            if !hasAlternate && !hasAdditional { return false }
        case .declaredMajor, .undecided, .none:
            break
        }

        return true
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

    #if DEBUG
    // Fully onboarded profile used only by the -PathivonDebugAutoLogin simulator path.
    static let debugAutoLoginStudent = StudentProfile(
        username: "averydebug",
        preferredName: "Avery",
        avatarImageData: nil,
        firstName: "Avery",
        lastName: "Lindqvist-Marchetti",
        middleInitial: "K",
        dateOfBirth: Calendar.current.date(from: DateComponents(year: 2005, month: 3, day: 14)),
        schoolEmail: "avery-debug@uiowa.edu",
        homeCity: "Cedar Rapids",
        homeState: "Iowa",
        school: "University of Iowa",
        verifiedSchoolName: "University of Iowa",
        isSchoolVerified: true,
        standing: "Sophomore",
        academicStartingPoint: .switchingMajor,
        currentMajor: "Finance",
        alternateMajor: "Computer Science",
        alternatePathType: .major,
        additionalPaths: [],
        additionalPathTypes: [],
        graduationYear: "2028",
        primaryGoal: "Find the best-fit path",
        preferredLocationState: "Illinois",
        preferredLocationCity: "Chicago",
        willingToRelocate: .maybe,
        costSensitivity: .medium
    )
    #endif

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
        case schoolEmailVerifiedAt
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
        schoolEmailVerifiedAt: Date? = nil,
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
        self.schoolEmailVerifiedAt = schoolEmailVerifiedAt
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
        schoolEmailVerifiedAt = try container.decodeIfPresent(Date.self, forKey: .schoolEmailVerifiedAt)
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
        try container.encodeIfPresent(schoolEmailVerifiedAt, forKey: .schoolEmailVerifiedAt)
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

enum DashboardFeedKind: String, Hashable {
    case marketUpdate
    case educatorNote
    case pathivonBrief

    var title: String {
        switch self {
        case .marketUpdate:
            return "Market update"
        case .educatorNote:
            return "Educator note"
        case .pathivonBrief:
            return "Pathivon brief"
        }
    }
}

enum ContentInteractionType: String, Codable, CaseIterable {
    case like
    case dislike
    case save
    case block
    case open

    var weight: Double {
        switch self {
        case .like:
            return 7
        case .dislike:
            return -8
        case .save:
            return 8
        case .block:
            return -100
        case .open:
            return 2.5
        }
    }
}

enum FeedContentType: String, Codable {
    case marketUpdate = "market_update"
    case creatorPost = "creator_post"
}

enum FeedContentFormat: String, Codable, CaseIterable {
    case post
    case article

    var title: String {
        switch self {
        case .post:
            return "Post"
        case .article:
            return "Article"
        }
    }
}

enum FeedMediaType: String, Codable, CaseIterable {
    case image
    case gif
    case video

    var title: String {
        rawValue.uppercased()
    }
}

struct FeedMediaAttachment: Identifiable, Hashable, Codable {
    let id: String
    let mediaType: FeedMediaType
    let url: String
    let thumbnailURL: String?
    let width: Int?
    let height: Int?
    let durationSeconds: Double?

    init(
        id: String = UUID().uuidString,
        mediaType: FeedMediaType,
        url: String,
        thumbnailURL: String? = nil,
        width: Int? = nil,
        height: Int? = nil,
        durationSeconds: Double? = nil
    ) {
        self.id = id
        self.mediaType = mediaType
        self.url = url
        self.thumbnailURL = thumbnailURL
        self.width = width
        self.height = height
        self.durationSeconds = durationSeconds
    }
}

struct FeedPageResult {
    let creators: [DashboardCreatorProfile]
    let posts: [DashboardContentPost]
    let hasMore: Bool
}

struct UserContentInteraction: Identifiable, Hashable {
    let id: UUID
    let authUserID: String?
    let contentID: String
    let contentType: FeedContentType
    let creatorID: String?
    let interactionType: ContentInteractionType
    let tags: [String]
    let recordedAt: Date?
}

struct DashboardCreatorProfile: Identifiable, Hashable {
    let id: String
    let authUserID: String?
    let handle: String
    let displayName: String
    let roleTitle: String
    let organization: String
    let summary: String
    let topicTags: [String]
    let isVerified: Bool
}

struct DashboardContentPost: Identifiable, Hashable {
    let id: String
    let kind: DashboardFeedKind
    let title: String
    let summary: String
    let body: String
    let sourceLabel: String
    let timestampLabel: String
    let topicLabel: String
    let tags: [String]
    let hashtags: [String]
    let creatorID: String?
    let publishedAt: Date?
    let contentFormat: FeedContentFormat
    let mediaAttachments: [FeedMediaAttachment]
    let sourceURL: String?
    let creatorPostType: CreatorPostType?

    var contentType: FeedContentType {
        switch kind {
        case .marketUpdate:
            return .marketUpdate
        case .educatorNote, .pathivonBrief:
            return .creatorPost
        }
    }

    var headline: String {
        title
    }

    var hasMedia: Bool {
        !mediaAttachments.isEmpty
    }

    var isArticle: Bool {
        contentFormat == .article
    }

    init(
        id: String,
        kind: DashboardFeedKind,
        title: String,
        summary: String,
        body: String? = nil,
        sourceLabel: String,
        timestampLabel: String,
        topicLabel: String,
        tags: [String],
        hashtags: [String]? = nil,
        creatorID: String?,
        publishedAt: Date?,
        contentFormat: FeedContentFormat = .post,
        mediaAttachments: [FeedMediaAttachment] = [],
        sourceURL: String? = nil,
        creatorPostType: CreatorPostType? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.summary = summary
        self.body = body ?? summary
        self.sourceLabel = sourceLabel
        self.timestampLabel = timestampLabel
        self.topicLabel = topicLabel
        self.tags = tags
        self.hashtags = hashtags ?? tags
        self.creatorID = creatorID
        self.publishedAt = publishedAt
        self.contentFormat = contentFormat
        self.mediaAttachments = mediaAttachments
        self.sourceURL = sourceURL
        self.creatorPostType = creatorPostType
    }
}

struct DashboardContentMatch: Identifiable, Hashable {
    let post: DashboardContentPost
    let creator: DashboardCreatorProfile?
    let relevanceReason: String
    let relevanceScore: Int

    var id: String {
        post.id
    }
}

enum DashboardContentStudio {
    private struct InterestContext {
        let tags: Set<String>
        let anchorLabel: String
        let goal: String
        let graduationYear: String
    }

    static let seededCreators: [DashboardCreatorProfile] = [
        DashboardCreatorProfile(
            id: "maya-chen",
            authUserID: nil,
            handle: "maya-chen",
            displayName: "Maya Chen",
            roleTitle: "Engineering pathways educator",
            organization: "Pathivon Educator Network",
            summary: "Translates technical-path decisions into clearer course, portfolio, and internship moves.",
            topicTags: ["engineering", "technology", "internships", "secondary-path"],
            isVerified: true
        ),
        DashboardCreatorProfile(
            id: "jordan-brooks",
            authUserID: nil,
            handle: "jordan-brooks",
            displayName: "Jordan Brooks",
            roleTitle: "Career strategy educator",
            organization: "Pathivon Educator Network",
            summary: "Focuses on switching-friction, recruiting timing, and how students compare upside versus risk.",
            topicTags: ["business", "job-market", "switching", "planning"],
            isVerified: true
        ),
        DashboardCreatorProfile(
            id: "lena-patel",
            authUserID: nil,
            handle: "lena-patel",
            displayName: "Lena Patel",
            roleTitle: "Health and graduate pathways advisor",
            organization: "Pathivon Educator Network",
            summary: "Covers graduate-school readiness, stackable credentials, and healthcare path planning.",
            topicTags: ["healthcare", "graduate-school", "secondary-path", "planning"],
            isVerified: true
        ),
        DashboardCreatorProfile(
            id: "carmen-ruiz",
            authUserID: nil,
            handle: "carmen-ruiz",
            displayName: "Carmen Ruiz",
            roleTitle: "Mobility and outcomes advisor",
            organization: "Pathivon Educator Network",
            summary: "Writes about relocation, regional opportunity tradeoffs, and how students time transitions well.",
            topicTags: ["location", "planning", "job-market", "exploration"],
            isVerified: true
        ),
        DashboardCreatorProfile(
            id: "pathivon-desk",
            authUserID: nil,
            handle: "pathivon-desk",
            displayName: "Pathivon Desk",
            roleTitle: "Editorial and outcomes brief",
            organization: "Pathivon",
            summary: "Curates short briefs that connect public-outcomes data, recruiting windows, and student decision context.",
            topicTags: ["job-market", "planning", "exploration", "technology", "business"],
            isVerified: true
        )
    ]

    static let seededPosts: [DashboardContentPost] = [
        DashboardContentPost(
            id: "market-analytics-recruiting",
            kind: .marketUpdate,
            title: "Data-heavy roles are rewarding proof-of-work earlier in the recruiting cycle",
            summary: "Students leaning toward analytics, information systems, or product-adjacent paths are seeing stronger traction when they can show one applied project before internship recruiting peaks.",
            body: "Students leaning toward analytics, information systems, or product-adjacent paths are seeing stronger traction when they can show one applied project before internship recruiting peaks. Employers are filtering earlier for visible execution, not just coursework.",
            sourceLabel: "Pathivon Signals",
            timestampLabel: "Updated this week",
            topicLabel: "Job Market",
            tags: ["job-market", "internships", "technology", "business"],
            creatorID: "pathivon-desk",
            publishedAt: Calendar.current.date(byAdding: .day, value: -2, to: .now),
            contentFormat: .article,
            mediaAttachments: [
                FeedMediaAttachment(
                    mediaType: .image,
                    url: "https://picsum.photos/seed/pathivon-market-analytics/900/640"
                )
            ],
            sourceURL: "https://pathivon.example/market-analytics-recruiting"
        ),
        DashboardContentPost(
            id: "market-engineering-projects",
            kind: .marketUpdate,
            title: "Employers are still using technical projects as a screen for engineering-adjacent applicants",
            summary: "For students comparing engineering, computer science, or technical secondary paths, one visible project still matters more than adding another vague bullet to a resume.",
            sourceLabel: "Pathivon Signals",
            timestampLabel: "Updated 2 days ago",
            topicLabel: "Engineering",
            tags: ["engineering", "technology", "internships", "job-market"],
            creatorID: "pathivon-desk",
            publishedAt: Calendar.current.date(byAdding: .day, value: -2, to: .now)
        ),
        DashboardContentPost(
            id: "market-health-credentials",
            kind: .marketUpdate,
            title: "Healthcare employers keep favoring students who can pair a major with a narrower credential",
            summary: "Students in health-adjacent programs are seeing better signal when their path includes a clear secondary credential, certification, or specialized track instead of a generic broad plan.",
            sourceLabel: "Pathivon Signals",
            timestampLabel: "Updated this week",
            topicLabel: "Healthcare",
            tags: ["healthcare", "secondary-path", "job-market", "planning"],
            creatorID: "pathivon-desk",
            publishedAt: Calendar.current.date(byAdding: .day, value: -3, to: .now)
        ),
        DashboardContentPost(
            id: "market-grad-story",
            kind: .marketUpdate,
            title: "Graduate applications are getting easier to differentiate when students can tell a coherent path story",
            summary: "Students planning for graduate or professional school are standing out when their coursework, projects, and secondary paths all point toward one clear narrative rather than scattered ambition.",
            sourceLabel: "Pathivon Signals",
            timestampLabel: "Updated 3 days ago",
            topicLabel: "Graduate School",
            tags: ["graduate-school", "planning", "exploration"],
            creatorID: "pathivon-desk",
            publishedAt: Calendar.current.date(byAdding: .day, value: -4, to: .now)
        ),
        DashboardContentPost(
            id: "market-time-to-degree",
            kind: .marketUpdate,
            title: "Time-to-degree pressure is making controlled switches more valuable than broad resets",
            summary: "When students switch, the strongest moves usually preserve momentum: one prerequisite term, one proof asset, and one recruiting lane that still stays open.",
            sourceLabel: "Pathivon Signals",
            timestampLabel: "Updated yesterday",
            topicLabel: "Planning",
            tags: ["planning", "switching", "time-to-degree", "job-market"],
            creatorID: "pathivon-desk",
            publishedAt: Calendar.current.date(byAdding: .day, value: -1, to: .now)
        ),
        DashboardContentPost(
            id: "voice-switch-proof-plan",
            kind: .educatorNote,
            title: "Build a proof plan before you switch, not after",
            summary: "Jordan Brooks breaks down how students can compare a current path against an alternate without overcommitting: validate prerequisite drag, protect one recruiting lane, and create one tangible proof point early.",
            body: "Jordan Brooks breaks down how students can compare a current path against an alternate without overcommitting: validate prerequisite drag, protect one recruiting lane, and create one tangible proof point early. A switch without evidence usually creates more uncertainty, not less.",
            sourceLabel: "Jordan Brooks",
            timestampLabel: "New note",
            topicLabel: "Planning",
            tags: ["switching", "planning", "job-market"],
            creatorID: "jordan-brooks",
            publishedAt: Calendar.current.date(byAdding: .hour, value: -18, to: .now),
            contentFormat: .post,
            mediaAttachments: [
                FeedMediaAttachment(
                    mediaType: .image,
                    url: "https://picsum.photos/seed/pathivon-switch-plan/900/640"
                )
            ],
            creatorPostType: .insight
        ),
        DashboardContentPost(
            id: "voice-secondary-paths",
            kind: .educatorNote,
            title: "A second path only works when it actually changes your option set",
            summary: "Maya Chen outlines when a minor, certificate, or second major meaningfully changes outcomes versus when it only adds workload without adding leverage.",
            sourceLabel: "Maya Chen",
            timestampLabel: "New note",
            topicLabel: "Secondary Paths",
            tags: ["secondary-path", "engineering", "business", "planning"],
            creatorID: "maya-chen",
            publishedAt: Calendar.current.date(byAdding: .hour, value: -15, to: .now)
        ),
        DashboardContentPost(
            id: "voice-relocation-filter",
            kind: .educatorNote,
            title: "Use location as a filter, not a guess",
            summary: "Carmen Ruiz explains why students should separate home location, preferred location, and willingness to relocate before reading too much into opportunity headlines.",
            sourceLabel: "Carmen Ruiz",
            timestampLabel: "Shared today",
            topicLabel: "Location",
            tags: ["location", "planning", "exploration"],
            creatorID: "carmen-ruiz",
            publishedAt: Calendar.current.date(byAdding: .hour, value: -6, to: .now)
        ),
        DashboardContentPost(
            id: "voice-grad-readiness",
            kind: .educatorNote,
            title: "Graduate-school readiness is usually a sequencing problem",
            summary: "Lena Patel maps out how students can use coursework, research, and smaller secondary credentials to create a more coherent graduate-school profile without losing momentum.",
            sourceLabel: "Lena Patel",
            timestampLabel: "Shared this week",
            topicLabel: "Graduate School",
            tags: ["graduate-school", "healthcare", "planning", "secondary-path"],
            creatorID: "lena-patel",
            publishedAt: Calendar.current.date(byAdding: .hour, value: -30, to: .now)
        ),
        DashboardContentPost(
            id: "brief-undecided-strength",
            kind: .pathivonBrief,
            title: "Uncertainty is still useful signal when it narrows what you should test next",
            summary: "If you are undecided, the move is not to wait for certainty. It is to compare a small number of plausible paths, test one quickly, and remove weak options with evidence.",
            sourceLabel: "Pathivon Desk",
            timestampLabel: "Brief",
            topicLabel: "Exploration",
            tags: ["exploration", "planning"],
            creatorID: "pathivon-desk",
            publishedAt: Calendar.current.date(byAdding: .hour, value: -10, to: .now)
        ),
        DashboardContentPost(
            id: "brief-cost-efficiency",
            kind: .pathivonBrief,
            title: "Cost pressure changes which academic experiments are worth taking",
            summary: "Students trying to reduce debt benefit more from controlled experiments, stackable progress, and lower-friction comparisons than from sweeping direction changes without a timing plan.",
            sourceLabel: "Pathivon Desk",
            timestampLabel: "Brief",
            topicLabel: "Planning",
            tags: ["cost", "planning", "time-to-degree"],
            creatorID: "pathivon-desk",
            publishedAt: Calendar.current.date(byAdding: .hour, value: -22, to: .now)
        ),
        DashboardContentPost(
            id: "brief-internship-window",
            kind: .pathivonBrief,
            title: "Internship timing matters more when your path is still moving",
            summary: "If you are comparing multiple routes, protect the recruiting cycle by making one path legible to employers now, even if the broader long-term direction is still evolving.",
            body: "If you are comparing multiple routes, protect the recruiting cycle by making one path legible to employers now, even if the broader long-term direction is still evolving. Students lose optionality when they wait too long to make one version of the story visible.",
            sourceLabel: "Pathivon Desk",
            timestampLabel: "Brief",
            topicLabel: "Internships",
            tags: ["internships", "planning", "job-market", "exploration"],
            creatorID: "pathivon-desk",
            publishedAt: Calendar.current.date(byAdding: .hour, value: -3, to: .now),
            contentFormat: .article,
            mediaAttachments: [
                FeedMediaAttachment(
                    mediaType: .video,
                    url: "https://pathivon.example/demo/internship-window.mp4",
                    thumbnailURL: "https://picsum.photos/seed/pathivon-internship-window/900/640"
                )
            ],
            creatorPostType: .guide
        )
    ]

    static func inferredInterestTags(
        for profile: StudentProfile,
        scenario: PathScenario?
    ) -> Set<String> {
        buildContext(profile: profile, scenario: scenario).tags
    }

    static func topicDisplayLabel(for topicKey: String) -> String {
        displayLabelLookup[topicKey] ?? topicKey.capitalized
    }

    static func marketUpdates(
        for profile: StudentProfile,
        scenario: PathScenario?,
        posts: [DashboardContentPost]? = nil,
        creators: [DashboardCreatorProfile]? = nil
    ) -> [DashboardContentMatch] {
        rankedMatches(
            kind: .marketUpdate,
            profile: profile,
            scenario: scenario,
            posts: posts,
            creators: creators,
            selectedTopic: nil,
            searchText: "",
            limit: 4
        )
    }

    static func trustedVoices(
        for profile: StudentProfile,
        scenario: PathScenario?,
        posts: [DashboardContentPost]? = nil,
        creators: [DashboardCreatorProfile]? = nil
    ) -> [DashboardContentMatch] {
        rankedMatches(
            kinds: [.educatorNote, .pathivonBrief],
            profile: profile,
            scenario: scenario,
            posts: posts,
            creators: creators,
            selectedTopic: nil,
            searchText: "",
            limit: 4
        )
    }

    static func featuredCreators(
        for profile: StudentProfile,
        scenario: PathScenario?,
        creators: [DashboardCreatorProfile]? = nil
    ) -> [DashboardCreatorProfile] {
        let context = buildContext(profile: profile, scenario: scenario)
        let creatorPool = creators ?? seededCreators

        return creatorPool
            .enumerated()
            .sorted { lhs, rhs in
                let leftScore = creatorScore(lhs.element, context: context)
                let rightScore = creatorScore(rhs.element, context: context)
                if leftScore == rightScore {
                    return lhs.offset < rhs.offset
                }
                return leftScore > rightScore
            }
            .map(\.element)
            .prefix(4)
            .map { $0 }
    }

    static func topicLabels(for profile: StudentProfile, scenario: PathScenario?) -> [String] {
        let context = buildContext(profile: profile, scenario: scenario)
        var labels = ["For You"]

        let orderedKeys = [
            "job-market",
            "planning",
            "engineering",
            "business",
            "technology",
            "healthcare",
            "graduate-school",
            "internships",
            "secondary-path",
            "exploration",
            "location"
        ]

        for key in orderedKeys where context.tags.contains(key) {
            let label = displayLabel(for: key)
            if !labels.contains(label) {
                labels.append(label)
            }
        }

        for fallback in ["Job Market", "Engineering", "Business", "Graduate School", "Internships"] where !labels.contains(fallback) {
            labels.append(fallback)
        }

        return Array(labels.prefix(7))
    }

    static func exploreFeed(
        for profile: StudentProfile,
        scenario: PathScenario?,
        posts: [DashboardContentPost]? = nil,
        creators: [DashboardCreatorProfile]? = nil,
        selectedTopic: String?,
        searchText: String,
        limit: Int? = 12
    ) -> [DashboardContentMatch] {
        rankedMatches(
            kinds: [.marketUpdate, .educatorNote, .pathivonBrief],
            profile: profile,
            scenario: scenario,
            posts: posts,
            creators: creators,
            selectedTopic: selectedTopic,
            searchText: searchText,
            limit: limit ?? Int.max
        )
    }

    private static func rankedMatches(
        kind: DashboardFeedKind,
        profile: StudentProfile,
        scenario: PathScenario?,
        posts: [DashboardContentPost]? = nil,
        creators: [DashboardCreatorProfile]? = nil,
        selectedTopic: String?,
        searchText: String,
        limit: Int
    ) -> [DashboardContentMatch] {
        rankedMatches(
            kinds: [kind],
            profile: profile,
            scenario: scenario,
            posts: posts,
            creators: creators,
            selectedTopic: selectedTopic,
            searchText: searchText,
            limit: limit
        )
    }

    private static func rankedMatches(
        kinds: [DashboardFeedKind],
        profile: StudentProfile,
        scenario: PathScenario?,
        posts: [DashboardContentPost]? = nil,
        creators: [DashboardCreatorProfile]? = nil,
        selectedTopic: String?,
        searchText: String,
        limit: Int
    ) -> [DashboardContentMatch] {
        let context = buildContext(profile: profile, scenario: scenario)
        let normalizedSearch = normalized(searchText)
        let selectedTopicKey = topicKey(for: selectedTopic)
        let postPool = posts ?? seededPosts
        let creatorPool = creators ?? seededCreators
        var ranked: [(index: Int, match: DashboardContentMatch)] = []

        for (index, post) in postPool.enumerated() {
            guard kinds.contains(post.kind) else {
                continue
            }

            if let selectedTopicKey, !postMatchesSelectedTopic(post, selectedTopicKey: selectedTopicKey) {
                continue
            }

            if !normalizedSearch.isEmpty && !postMatchesSearch(post, normalizedSearch: normalizedSearch, creators: creatorPool) {
                continue
            }

            ranked.append((index: index, match: match(for: post, context: context, creators: creatorPool)))
        }

        let ordered = ranked
            .sorted { lhs, rhs in
                if lhs.match.relevanceScore == rhs.match.relevanceScore {
                    return lhs.index < rhs.index
                }
                return lhs.match.relevanceScore > rhs.match.relevanceScore
            }
            .map { $0.match }

        return Array(ordered.prefix(limit))
    }

    private static func match(
        for post: DashboardContentPost,
        context: InterestContext,
        creators: [DashboardCreatorProfile]
    ) -> DashboardContentMatch {
        let creator = post.creatorID != nil ? creator(for: post.creatorID ?? "", creators: creators) : nil
        let matchingTags = Set(post.tags).intersection(context.tags)
        var score = max(1, matchingTags.count * 10)

        if post.kind == .marketUpdate && context.tags.contains("job-market") {
            score += 6
        }

        if post.tags.contains("planning") {
            score += 3
        }

        if let creator {
            score += Set(creator.topicTags).intersection(context.tags).count * 3
            if creator.isVerified {
                score += 1
            }
        }

        return DashboardContentMatch(
            post: post,
            creator: creator,
            relevanceReason: reason(
                for: post,
                creator: creator,
                matchingTags: matchingTags,
                context: context
            ),
            relevanceScore: score
        )
    }

    private static func buildContext(
        profile: StudentProfile,
        scenario: PathScenario?
    ) -> InterestContext {
        var tags: Set<String> = ["job-market", "planning"]

        if let scenario {
            tags.formUnion(inferredTags(from: scenario.primaryRecommendation.label))
            if let backup = scenario.backupRecommendation {
                tags.formUnion(inferredTags(from: backup.label))
            }
        }

        tags.formUnion(inferredTags(from: profile.currentMajorValue))
        tags.formUnion(inferredTags(from: profile.alternateMajor))
        tags.formUnion(profile.additionalPaths.flatMap { inferredTags(from: $0) })
        tags.formUnion(inferredTags(from: profile.primaryGoal))
        tags.formUnion(inferredTags(from: profile.standing))

        if let academicStartingPoint = profile.academicStartingPoint {
            tags.formUnion(inferredTags(from: academicStartingPoint.rawValue))
        }

        if profile.isOpenToAnywhereInUS || !profile.preferredLocationState.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            tags.insert("location")
        }

        if let graduationYear = Int(profile.graduationYear) {
            let currentYear = Calendar.current.component(.year, from: .now)
            if graduationYear <= currentYear + 1 {
                tags.formUnion(["internships", "job-market", "time-to-degree"])
            } else if graduationYear <= currentYear + 3 {
                tags.insert("internships")
            }
        }

        let anchorLabel: String
        if let scenario {
            anchorLabel = scenario.primaryRecommendation.label
        } else if !profile.currentMajorValue.isEmpty {
            anchorLabel = profile.currentMajorValue
        } else if !profile.alternateMajor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            anchorLabel = profile.alternateMajor
        } else if !profile.primaryGoal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            anchorLabel = profile.primaryGoal
        } else {
            anchorLabel = "your path"
        }

        return InterestContext(
            tags: tags,
            anchorLabel: anchorLabel,
            goal: profile.primaryGoal,
            graduationYear: profile.graduationYear
        )
    }

    private static func creatorScore(_ creator: DashboardCreatorProfile, context: InterestContext) -> Int {
        var score = Set(creator.topicTags).intersection(context.tags).count * 8
        if creator.isVerified {
            score += 2
        }
        return score
    }

    private static func reason(
        for post: DashboardContentPost,
        creator: DashboardCreatorProfile?,
        matchingTags: Set<String>,
        context: InterestContext
    ) -> String {
        if matchingTags.contains("secondary-path") {
            return "Relevant because you are weighing secondary-path options around \(context.anchorLabel)."
        }

        if matchingTags.contains("graduate-school") {
            return "Relevant because graduate-school preparation is still part of your decision context."
        }

        if matchingTags.contains("switching") {
            return "Relevant because your dashboard is still comparing path-switch tradeoffs."
        }

        if matchingTags.contains("internships") {
            return "Relevant because internship timing can change how strong \(context.anchorLabel) looks right now."
        }

        if matchingTags.contains("job-market") {
            return "Relevant because Pathivon is weighting market timing around \(context.anchorLabel)."
        }

        if matchingTags.contains("location") {
            return "Relevant because location preferences can change what the strongest next move looks like."
        }

        if let creator {
            return "Relevant because \(creator.displayName) covers areas close to your current path context."
        }

        return "Relevant because it overlaps with your current path and planning priorities."
    }

    private static func inferredTags(from text: String) -> Set<String> {
        let lowered = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lowered.isEmpty else {
            return []
        }

        var tags: Set<String> = []

        if lowered.contains("engineer") ||
            lowered.contains("computer") ||
            lowered.contains("data") ||
            lowered.contains("technology") ||
            lowered.contains("informatics") ||
            lowered.contains("cyber") {
            tags.formUnion(["engineering", "technology"])
        }

        if lowered.contains("business") ||
            lowered.contains("economics") ||
            lowered.contains("finance") ||
            lowered.contains("marketing") ||
            lowered.contains("accounting") ||
            lowered.contains("management") ||
            lowered.contains("analytics") {
            tags.insert("business")
        }

        if lowered.contains("health") ||
            lowered.contains("nursing") ||
            lowered.contains("medicine") ||
            lowered.contains("biology") ||
            lowered.contains("biomedical") ||
            lowered.contains("pharmacy") {
            tags.insert("healthcare")
        }

        if lowered.contains("graduate") ||
            lowered.contains("professional school") ||
            lowered.contains("prepare for graduate school") {
            tags.insert("graduate-school")
        }

        if lowered.contains("certificate") ||
            lowered.contains("minor") ||
            lowered.contains("second path") ||
            lowered.contains("secondary path") ||
            lowered.contains("concentration") {
            tags.insert("secondary-path")
        }

        if lowered.contains("switch") || lowered.contains("changing majors") {
            tags.insert("switching")
        }

        if lowered.contains("undecided") {
            tags.insert("exploration")
        }

        if lowered.contains("salary") ||
            lowered.contains("earnings") ||
            lowered.contains("workforce quickly") ||
            lowered.contains("job stability") {
            tags.insert("job-market")
        }

        if lowered.contains("intern") ||
            lowered.contains("recruit") ||
            lowered.contains("workforce quickly") {
            tags.insert("internships")
        }

        if lowered.contains("graduate on time") ||
            lowered.contains("extended-degree") ||
            lowered.contains("transfer") {
            tags.formUnion(["planning", "time-to-degree"])
        }

        if lowered.contains("debt") || lowered.contains("cost") {
            tags.formUnion(["cost", "planning"])
        }

        if lowered.contains("flexible") || lowered.contains("best-fit path") {
            tags.formUnion(["exploration", "planning"])
        }

        if lowered.contains("relocate") || lowered.contains("state") || lowered.contains("city") {
            tags.insert("location")
        }

        return tags
    }

    private static func topicKey(for selectedTopic: String?) -> String? {
        guard let selectedTopic else {
            return nil
        }

        let trimmed = selectedTopic.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.caseInsensitiveCompare("For You") != .orderedSame else {
            return nil
        }

        let normalizedTopic = normalized(trimmed)
        return displayLabelLookup.first(where: { normalized($0.value) == normalizedTopic })?.key
    }

    private static func postMatchesSelectedTopic(
        _ post: DashboardContentPost,
        selectedTopicKey: String
    ) -> Bool {
        post.tags.contains(selectedTopicKey) || normalized(post.topicLabel) == normalized(displayLabel(for: selectedTopicKey))
    }

    private static func postMatchesSearch(
        _ post: DashboardContentPost,
        normalizedSearch: String,
        creators: [DashboardCreatorProfile]
    ) -> Bool {
        let fields = [
            post.title,
            post.summary,
            post.sourceLabel,
            post.topicLabel,
            creator(for: post.creatorID ?? "", creators: creators)?.displayName ?? "",
            creator(for: post.creatorID ?? "", creators: creators)?.organization ?? ""
        ]

        return fields.contains { normalized($0).contains(normalizedSearch) }
    }

    private static func creator(for id: String, creators: [DashboardCreatorProfile]) -> DashboardCreatorProfile? {
        creators.first(where: { $0.id == id })
    }

    private static func displayLabel(for topicKey: String) -> String {
        displayLabelLookup[topicKey] ?? topicKey.capitalized
    }

    private static func normalized(_ value: String) -> String {
        value
            .lowercased()
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .replacingOccurrences(of: "[^a-z0-9]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let displayLabelLookup: [String: String] = [
        "job-market": "Job Market",
        "planning": "Planning",
        "engineering": "Engineering",
        "business": "Business",
        "technology": "Tech",
        "healthcare": "Healthcare",
        "graduate-school": "Graduate School",
        "internships": "Internships",
        "secondary-path": "Secondary Paths",
        "exploration": "Exploration",
        "location": "Location",
        "time-to-degree": "Timing",
        "cost": "Cost"
    ]
}
