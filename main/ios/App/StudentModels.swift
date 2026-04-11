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
    let id = UUID()
    let name: String
    let domains: [String]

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

struct StudentProfile: Codable, Equatable {
    var fullName: String
    var email: String
    var school: String
    var verifiedSchoolName: String
    var isSchoolVerified: Bool
    var standing: String
    var currentMajor: String
    var alternateMajor: String
    var alternatePathType: AcademicPathType
    var additionalPaths: [String]
    var additionalPathTypes: [AcademicPathType]
    var graduationYear: String
    var careerInterests: String

    var hasCompletedOnboarding: Bool {
        !school.isEmpty &&
        !standing.isEmpty &&
        !currentMajor.isEmpty &&
        !graduationYear.isEmpty &&
        !careerInterests.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var summaryLine: String {
        "\(standing) • \(currentMajor) • Graduation \(graduationYear)"
    }

    var interestTags: [String] {
        careerInterests
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    static let sample = StudentProfile(
        fullName: "",
        email: "",
        school: "",
        verifiedSchoolName: "",
        isSchoolVerified: false,
        standing: "",
        currentMajor: "",
        alternateMajor: "",
        alternatePathType: .major,
        additionalPaths: [],
        additionalPathTypes: [],
        graduationYear: "",
        careerInterests: ""
    )

    private enum CodingKeys: String, CodingKey {
        case fullName
        case email
        case school
        case verifiedSchoolName
        case isSchoolVerified
        case standing
        case currentMajor
        case alternateMajor
        case alternatePathType
        case additionalPaths
        case additionalPathTypes
        case graduationYear
        case careerInterests
    }

    init(
        fullName: String,
        email: String,
        school: String,
        verifiedSchoolName: String,
        isSchoolVerified: Bool,
        standing: String,
        currentMajor: String,
        alternateMajor: String,
        alternatePathType: AcademicPathType = .major,
        additionalPaths: [String] = [],
        additionalPathTypes: [AcademicPathType] = [],
        graduationYear: String,
        careerInterests: String
    ) {
        self.fullName = fullName
        self.email = email
        self.school = school
        self.verifiedSchoolName = verifiedSchoolName
        self.isSchoolVerified = isSchoolVerified
        self.standing = standing
        self.currentMajor = currentMajor
        self.alternateMajor = alternateMajor
        self.additionalPaths = additionalPaths
        self.alternatePathType = alternatePathType
        self.additionalPathTypes = StudentProfile.normalizedPathTypes(
            additionalPathTypes,
            matching: additionalPaths
        )
        self.graduationYear = graduationYear
        self.careerInterests = careerInterests
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        fullName = try container.decode(String.self, forKey: .fullName)
        email = try container.decode(String.self, forKey: .email)
        school = try container.decode(String.self, forKey: .school)
        verifiedSchoolName = try container.decode(String.self, forKey: .verifiedSchoolName)
        isSchoolVerified = try container.decode(Bool.self, forKey: .isSchoolVerified)
        standing = try container.decode(String.self, forKey: .standing)
        currentMajor = try container.decode(String.self, forKey: .currentMajor)
        alternateMajor = try container.decode(String.self, forKey: .alternateMajor)
        alternatePathType = try container.decodeIfPresent(AcademicPathType.self, forKey: .alternatePathType)
            ?? AcademicPathType.inferred(from: alternateMajor)
        additionalPaths = try container.decodeIfPresent([String].self, forKey: .additionalPaths) ?? []
        additionalPathTypes = StudentProfile.normalizedPathTypes(
            try container.decodeIfPresent([AcademicPathType].self, forKey: .additionalPathTypes) ?? [],
            matching: additionalPaths
        )
        graduationYear = try container.decode(String.self, forKey: .graduationYear)
        careerInterests = try container.decode(String.self, forKey: .careerInterests)
    }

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

    static let graduationYears = (2026...2040).map(String.init)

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

    static let goalFocuses = [
        "Break into product management",
        "Build a path into software engineering",
        "Find the strongest analytics career path",
        "Keep graduation on time",
        "Maximize early-career earnings",
        "Prepare for graduate school",
        "Stay flexible across multiple career options"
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
