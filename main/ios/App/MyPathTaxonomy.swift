import Foundation

// MARK: - Cluster taxonomy (simulator remodel S1, plan §5·i)
//
// The deterministic layers that make "major-aware" scoring scale without
// per-major authoring:
//   Layer 3a — CIP 2-digit family → interest cluster (the ~40-row table).
//   Layer 3b — major name → CIP family (crosswalk when insights present;
//              keyword resolution otherwise) → cluster.
// Everything fails closed: an unresolved major → nil (general fallback, the
// "13th set"), never a crash and never an invented cluster.

/// Layer 3a — the authoritative CIP 2-digit family → cluster table. Covers the
/// full standard CIP-2020 family series (01–61) plus 99. Every family present
/// in the bundled insights export resolves; unknown/undefined families (99) map
/// to nil so the caller uses the general fallback.
enum CIPFamilyCluster {
    static let table: [String: FeedInterestCluster] = [
        "01": .agricultureEnvironment,          // Agriculture
        "03": .agricultureEnvironment,          // Natural Resources & Conservation
        "04": .engineeringManufacturing,        // Architecture (built environment)
        "05": .educationHumanServices,          // Area/Ethnic/Cultural/Gender Studies
        "09": .artsDesignMedia,                 // Communication & Journalism
        "10": .artsDesignMedia,                 // Communications Technologies
        "11": .technologyComputing,             // Computer & Information Sciences
        "12": .hospitalityCulinary,             // Culinary/Personal/Cosmetology Services
        "13": .educationHumanServices,          // Education
        "14": .engineeringManufacturing,        // Engineering
        "15": .engineeringManufacturing,        // Engineering Technologies
        "16": .educationHumanServices,          // Foreign Languages & Linguistics
        "19": .educationHumanServices,          // Family & Consumer / Human Sciences
        "22": .lawGovernmentPublicService,      // Legal Professions
        "23": .educationHumanServices,          // English Language & Literature
        "24": .educationHumanServices,          // Liberal Arts / General / Humanities
        "25": .educationHumanServices,          // Library Science
        "26": .scienceResearch,                 // Biological & Biomedical Sciences
        "27": .scienceResearch,                 // Mathematics & Statistics
        "29": .engineeringManufacturing,        // Military Technologies
        "30": .scienceResearch,                 // Multi/Interdisciplinary Studies
        "31": .sportsFitnessRecreation,         // Parks, Recreation, Fitness, Kinesiology
        "38": .educationHumanServices,          // Philosophy & Religious Studies
        "39": .educationHumanServices,          // Theology & Religious Vocations
        "40": .scienceResearch,                 // Physical Sciences
        "41": .scienceResearch,                 // Science Technologies
        "42": .educationHumanServices,          // Psychology (behavioral/human services)
        "43": .lawGovernmentPublicService,      // Homeland Security / Law Enforcement
        "44": .lawGovernmentPublicService,      // Public Administration & Social Service
        "45": .lawGovernmentPublicService,      // Social Sciences
        "46": .tradesSkilledLabor,              // Construction Trades
        "47": .tradesSkilledLabor,              // Mechanic & Repair Technologies
        "48": .tradesSkilledLabor,              // Precision Production
        "49": .tradesSkilledLabor,              // Transportation & Materials Moving
        "50": .artsDesignMedia,                 // Visual & Performing Arts
        "51": .healthMedicine,                  // Health Professions
        "52": .businessFinance,                 // Business / Management / Marketing
        "54": .educationHumanServices,          // History
        "60": .healthMedicine,                  // Health residency programs
        "61": .healthMedicine                   // Medical residency / fellowship
        // "99" (undefined) intentionally absent → general fallback.
    ]

    /// Cluster for a CIP code (any length; the 2-digit family prefix is used).
    static func cluster(forCIPCode cip: String) -> FeedInterestCluster? {
        let family = String(cip.prefix(2))
        return table[family]
    }
}

/// Layer 3b — resolve a major name to a cluster. Ordered keyword rules give the
/// app's own majors precise homes; the CIP crosswalk (when insights are loaded)
/// is the mechanical fallback; anything unresolved returns nil (general set).
enum MajorTaxonomy {

    /// Ordered (substring, cluster) rules, most-specific first. First hit wins.
    /// Specificity ordering matters: e.g. "software engineering" before
    /// "engineering", "music business" / "music education" before "music",
    /// "management" families before the generic "management" rule.
    private static let keywordRules: [(String, FeedInterestCluster)] = [
        // Specific compound majors that would otherwise mis-route on a generic token.
        ("software engineering", .technologyComputing),
        ("computer engineering", .engineeringManufacturing),
        ("engineering physics", .engineeringManufacturing),
        ("agricultural engineering", .engineeringManufacturing),
        ("biomedical engineering", .engineeringManufacturing),
        ("environmental engineering", .engineeringManufacturing),
        ("industrial engineering", .engineeringManufacturing),
        ("music business", .businessFinance),
        ("music education", .educationHumanServices),
        ("art education", .educationHumanServices),
        ("art history", .artsDesignMedia),
        ("business analytics", .businessFinance),
        ("computational biology", .scienceResearch),
        ("marine biology", .scienceResearch),
        ("human biology", .scienceResearch),
        ("construction management", .tradesSkilledLabor),
        ("hospitality management", .hospitalityCulinary),
        ("sport management", .sportsFitnessRecreation),
        ("aviation management", .businessFinance),
        ("health administration", .healthMedicine),
        ("public administration", .lawGovernmentPublicService),
        ("public policy", .lawGovernmentPublicService),
        ("public relations", .artsDesignMedia),
        ("public health", .healthMedicine),
        ("community health", .healthMedicine),
        ("emergency management", .lawGovernmentPublicService),
        ("urban planning", .lawGovernmentPublicService),
        ("athletic training", .sportsFitnessRecreation),
        ("forensic", .scienceResearch),
        ("cognitive science", .scienceResearch),
        ("food science", .agricultureEnvironment),
        ("animal science", .agricultureEnvironment),
        ("environmental", .agricultureEnvironment),
        ("agribusiness", .agricultureEnvironment),
        ("agricultur", .agricultureEnvironment),

        // Technology & computing.
        ("computer science", .technologyComputing),
        ("cybersecurity", .technologyComputing),
        ("information systems", .technologyComputing),
        ("information technology", .technologyComputing),
        ("informatics", .technologyComputing),
        ("data science", .technologyComputing),
        ("artificial intelligence", .technologyComputing),
        ("game design", .artsDesignMedia),

        // Engineering & architecture.
        ("engineering", .engineeringManufacturing),
        ("architecture", .engineeringManufacturing),

        // Health & medicine.
        ("nursing", .healthMedicine),
        ("medicine", .healthMedicine),
        ("medical", .healthMedicine),
        ("pharmacy", .healthMedicine),
        ("dental", .healthMedicine),
        ("dentistry", .healthMedicine),
        ("veterinary", .healthMedicine),
        ("nutrition", .healthMedicine),
        ("occupational therapy", .healthMedicine),
        ("speech language", .healthMedicine),   // "Speech-Language Pathology" normalizes hyphens to spaces
        ("health", .healthMedicine),

        // Sports & fitness.
        ("kinesiology", .sportsFitnessRecreation),

        // Science & research.
        ("biochemistry", .scienceResearch),
        ("biophysics", .scienceResearch),
        ("biostatistics", .scienceResearch),
        ("biology", .scienceResearch),
        ("biomedical", .scienceResearch),
        ("chemistry", .scienceResearch),
        ("physics", .scienceResearch),
        ("neuroscience", .scienceResearch),
        ("genetics", .scienceResearch),
        ("microbiology", .scienceResearch),
        ("geology", .scienceResearch),
        ("geography", .scienceResearch),
        ("mathematics", .scienceResearch),
        ("applied mathematics", .scienceResearch),
        ("statistics", .scienceResearch),

        // Business & finance.
        ("accounting", .businessFinance),
        ("finance", .businessFinance),
        ("economics", .businessFinance),
        ("marketing", .businessFinance),
        ("advertising", .businessFinance),
        ("entrepreneurship", .businessFinance),
        ("human resources", .businessFinance),
        ("real estate", .businessFinance),
        ("supply chain", .businessFinance),
        ("operations management", .businessFinance),
        ("international business", .businessFinance),
        ("business", .businessFinance),
        ("management", .businessFinance),

        // Law, government & public service.
        ("criminal justice", .lawGovernmentPublicService),
        ("political science", .lawGovernmentPublicService),
        ("international relations", .lawGovernmentPublicService),
        ("pre law", .lawGovernmentPublicService),
        ("law", .lawGovernmentPublicService),

        // Education & human services (humanities + social/helping fields).
        ("education", .educationHumanServices),
        ("psychology", .educationHumanServices),
        ("sociology", .educationHumanServices),
        ("anthropology", .educationHumanServices),
        ("human development", .educationHumanServices),
        ("philosophy", .educationHumanServices),
        ("religious studies", .educationHumanServices),
        ("classics", .educationHumanServices),
        ("linguistics", .educationHumanServices),
        ("comparative literature", .educationHumanServices),
        ("english", .educationHumanServices),
        ("history", .educationHumanServices),

        // Arts, design & media.
        ("graphic design", .artsDesignMedia),
        ("industrial design", .artsDesignMedia),
        ("interior design", .artsDesignMedia),
        ("product design", .artsDesignMedia),
        ("fashion design", .artsDesignMedia),
        ("communication design", .artsDesignMedia),
        ("user experience", .artsDesignMedia),
        ("ux", .artsDesignMedia),
        ("human centered design", .artsDesignMedia),
        ("design", .artsDesignMedia),
        ("animation", .artsDesignMedia),
        ("journalism", .artsDesignMedia),
        ("communication", .artsDesignMedia),
        ("media", .artsDesignMedia),
        ("film", .artsDesignMedia),
        ("music", .artsDesignMedia),
        ("theater", .artsDesignMedia),
        ("dance", .artsDesignMedia),
        ("acting", .artsDesignMedia),
        ("performing arts", .artsDesignMedia),
        ("art", .artsDesignMedia)
    ]

    /// Cluster for a major name. Keyword rules first (precise for the app's own
    /// majors + offline-complete), then the CIP crosswalk from loaded insights,
    /// then nil (general fallback). `insights` optional so the resolver works
    /// with no data loaded — determinism does not depend on the export.
    static func cluster(for major: String, insights: [OccupationInsight] = []) -> FeedInterestCluster? {
        let needle = OccupationInsightService.normalize(major)
        guard !needle.isEmpty else { return nil }

        for (keyword, cluster) in keywordRules where needle.contains(keyword) {
            return cluster
        }

        // Mechanical fallback: match the major to an insight and read its CIP
        // family (plan §5·i layer 3 — "resolve to CIP families via crosswalk").
        if let insight = OccupationInsightService.match(subject: major, in: insights),
           let cluster = CIPFamilyCluster.cluster(forCIPCode: insight.cipCode) {
            return cluster
        }

        return nil
    }
}

// MARK: - Cluster scoring profiles (plan §4·1, §4·2)

/// Which transferable strengths signal fit for a cluster. Listed traits carry
/// the cluster's weight (higher = more core); any unlisted trait scores at
/// `offProfileWeight` (small transferable value, never zero). Strengths-fit is
/// the mean weight of the user's selected traits against a candidate cluster.
enum ClusterStrengthProfile {
    static let offProfileWeight = 25

    static let table: [FeedInterestCluster: [StrengthTrait: Int]] = [
        .businessFinance: [
            .quantitativeReasoning: 100, .analyticalProblemSolving: 80,
            .communication: 70, .leadershipInfluence: 70, .organizationExecution: 60
        ],
        .technologyComputing: [
            .digitalTechnical: 100, .analyticalProblemSolving: 90,
            .quantitativeReasoning: 70, .attentionToDetail: 60, .technicalBuilding: 50
        ],
        .engineeringManufacturing: [
            .technicalBuilding: 100, .quantitativeReasoning: 90,
            .analyticalProblemSolving: 80, .attentionToDetail: 70, .digitalTechnical: 50
        ],
        .healthMedicine: [
            .interpersonalEmpathy: 100, .scientificInquiry: 80,
            .attentionToDetail: 80, .communication: 60, .analyticalProblemSolving: 50
        ],
        .scienceResearch: [
            .scientificInquiry: 100, .analyticalProblemSolving: 90,
            .quantitativeReasoning: 80, .attentionToDetail: 70, .communication: 40
        ],
        .artsDesignMedia: [
            .creativeExpression: 100, .communication: 80,
            .digitalTechnical: 50, .attentionToDetail: 50, .interpersonalEmpathy: 40
        ],
        .tradesSkilledLabor: [
            .technicalBuilding: 100, .physicalPractical: 90,
            .attentionToDetail: 70, .organizationExecution: 50
        ],
        .educationHumanServices: [
            .interpersonalEmpathy: 100, .communication: 90,
            .leadershipInfluence: 60, .organizationExecution: 50, .creativeExpression: 40
        ],
        .lawGovernmentPublicService: [
            .communication: 100, .analyticalProblemSolving: 80,
            .leadershipInfluence: 70, .organizationExecution: 60, .attentionToDetail: 50
        ],
        .agricultureEnvironment: [
            .scientificInquiry: 80, .technicalBuilding: 70,
            .physicalPractical: 70, .organizationExecution: 60, .analyticalProblemSolving: 50
        ],
        .hospitalityCulinary: [
            .interpersonalEmpathy: 90, .organizationExecution: 80,
            .creativeExpression: 70, .communication: 70, .physicalPractical: 50
        ],
        .sportsFitnessRecreation: [
            .physicalPractical: 100, .interpersonalEmpathy: 70,
            .communication: 60, .leadershipInfluence: 60, .organizationExecution: 50
        ]
    ]

    static func weight(_ trait: StrengthTrait, in cluster: FeedInterestCluster) -> Int {
        table[cluster]?[trait] ?? offProfileWeight
    }
}

/// How much a field leans on each resilience trait (higher = more protective in
/// that field). Framed as resilience leverage, never as doom. Same mean-overlap
/// mechanic as strengths.
enum ClusterResilienceProfile {
    static let offProfileWeight = 30

    static let table: [FeedInterestCluster: [ResilienceTrait: Int]] = [
        .businessFinance: [
            .adaptability: 80, .soundJudgment: 90, .clearCommunication: 80,
            .initiativeOwnership: 70, .continuousLearning: 70
        ],
        .technologyComputing: [
            .continuousLearning: 100, .adaptability: 90, .soundJudgment: 70,
            .collaboration: 60, .clearCommunication: 60
        ],
        .engineeringManufacturing: [
            .soundJudgment: 90, .continuousLearning: 80, .collaboration: 70,
            .composureUnderPressure: 70, .adaptability: 70
        ],
        .healthMedicine: [
            .composureUnderPressure: 100, .soundJudgment: 90, .clearCommunication: 80,
            .adaptability: 70, .collaboration: 70
        ],
        .scienceResearch: [
            .soundJudgment: 90, .continuousLearning: 90, .adaptability: 70,
            .initiativeOwnership: 70, .clearCommunication: 60
        ],
        .artsDesignMedia: [
            .adaptability: 90, .initiativeOwnership: 90, .continuousLearning: 80,
            .clearCommunication: 70, .collaboration: 60
        ],
        .tradesSkilledLabor: [
            .soundJudgment: 80, .composureUnderPressure: 70, .adaptability: 60,
            .initiativeOwnership: 60, .collaboration: 50
        ],
        .educationHumanServices: [
            .clearCommunication: 90, .adaptability: 80, .composureUnderPressure: 80,
            .collaboration: 70, .soundJudgment: 70
        ],
        .lawGovernmentPublicService: [
            .clearCommunication: 90, .soundJudgment: 90, .composureUnderPressure: 70,
            .adaptability: 60, .initiativeOwnership: 60
        ],
        .agricultureEnvironment: [
            .adaptability: 80, .soundJudgment: 70, .initiativeOwnership: 70,
            .continuousLearning: 60, .composureUnderPressure: 60
        ],
        .hospitalityCulinary: [
            .composureUnderPressure: 90, .adaptability: 90, .clearCommunication: 80,
            .collaboration: 70, .initiativeOwnership: 60
        ],
        .sportsFitnessRecreation: [
            .composureUnderPressure: 80, .adaptability: 70, .clearCommunication: 70,
            .collaboration: 70, .initiativeOwnership: 60
        ]
    ]

    static func weight(_ trait: ResilienceTrait, in cluster: FeedInterestCluster) -> Int {
        table[cluster]?[trait] ?? offProfileWeight
    }
}

// MARK: - Adjacency neighbourhoods (plan §3, §4 — widen-then-honest)

/// Taxonomy-adjacent cluster neighbours + representative majors used when the
/// anchor can't clear Strong and the engine widens the path space hunting for a
/// genuine strong match. Representatives are drawn from the app's own major set.
enum ClusterAdjacency {
    static let neighbours: [FeedInterestCluster: [FeedInterestCluster]] = [
        .businessFinance: [.technologyComputing, .lawGovernmentPublicService, .educationHumanServices],
        .technologyComputing: [.engineeringManufacturing, .businessFinance, .scienceResearch],
        .engineeringManufacturing: [.technologyComputing, .scienceResearch, .tradesSkilledLabor],
        .healthMedicine: [.scienceResearch, .educationHumanServices, .sportsFitnessRecreation],
        .scienceResearch: [.healthMedicine, .engineeringManufacturing, .technologyComputing, .agricultureEnvironment],
        .artsDesignMedia: [.technologyComputing, .educationHumanServices, .businessFinance],
        .tradesSkilledLabor: [.engineeringManufacturing, .agricultureEnvironment, .hospitalityCulinary],
        .educationHumanServices: [.healthMedicine, .lawGovernmentPublicService, .artsDesignMedia],
        .lawGovernmentPublicService: [.businessFinance, .educationHumanServices, .artsDesignMedia],
        .agricultureEnvironment: [.scienceResearch, .tradesSkilledLabor, .engineeringManufacturing],
        .hospitalityCulinary: [.businessFinance, .artsDesignMedia, .tradesSkilledLabor],
        .sportsFitnessRecreation: [.healthMedicine, .educationHumanServices, .hospitalityCulinary]
    ]

    /// One representative major per cluster for widening. Real majors from
    /// `OnboardingOptions.majors` so downstream scoring behaves identically to a
    /// user-entered path.
    static let representativeMajor: [FeedInterestCluster: String] = [
        .businessFinance: "Finance",
        .technologyComputing: "Computer Science",
        .engineeringManufacturing: "Mechanical Engineering",
        .healthMedicine: "Nursing",
        .scienceResearch: "Biology",
        .artsDesignMedia: "Graphic Design",
        .tradesSkilledLabor: "Construction Management",
        .educationHumanServices: "Psychology",
        .lawGovernmentPublicService: "Political Science",
        .agricultureEnvironment: "Environmental Science",
        .hospitalityCulinary: "Hospitality Management",
        .sportsFitnessRecreation: "Kinesiology"
    ]

    /// Representative adjacent candidate paths for an anchor cluster.
    static func adjacentCandidates(for cluster: FeedInterestCluster) -> [MyPathCandidate] {
        (neighbours[cluster] ?? []).compactMap { neighbour in
            representativeMajor[neighbour].map {
                MyPathCandidate(label: $0, type: .major, source: "adjacent")
            }
        }
    }
}

// MARK: - Weight vector mapping (plan §4)

/// Deterministic goal → dimension-weight mapping. The user's goal selections
/// (with one marked primary) become the weight vector over the eight
/// dimensions. Documented as a table; identical selections always yield
/// identical weights. Every dimension gets a base share so none is ever zero,
/// keeping the vector stable and normalizable.
enum MyPathWeighting {

    /// Dimension index within a contribution row.
    /// [fit, efficiency, outcome, flexibility, switchingEase,
    ///  strengthsFit, riskResilience, constraintFit]
    private static let base: [Double] = [1, 1, 1, 1, 1, 1, 1, 1]

    private static func contribution(for goal: PathGoal) -> [Double] {
        switch goal {
        //                fit  eff  out  flex ease str  risk con
        case .maximizeSalary:        return [1, 0, 4, 0, 0, 1, 0, 0]
        case .improveJobStability:   return [1, 0, 2, 0, 0, 0, 3, 1]
        case .graduateOnTime:        return [0, 4, 0, 0, 2, 0, 0, 1]
        case .reduceDebt:            return [0, 2, 0, 0, 1, 0, 0, 4]
        case .findBestFit:           return [3, 0, 0, 0, 0, 3, 1, 0]
        case .prepareGradSchool:     return [2, 0, 2, 0, 0, 1, 1, 0]
        case .keepOptionsFlexible:   return [0, 0, 0, 4, 0, 1, 1, 0]
        case .enterWorkforceQuickly: return [0, 3, 2, 0, 0, 0, 0, 1]
        }
    }

    /// Build the normalized weight vector from goal selections + primary goal.
    /// The primary goal's contribution is counted twice (its extra emphasis).
    static func weightVector(goals: [PathGoal], primary: PathGoal?) -> MyPathWeightVector {
        var acc = base

        var applied = goals
        // A primary that wasn't explicitly in the multi-select still counts.
        if let primary, !applied.contains(primary) {
            applied.append(primary)
        }

        for goal in applied {
            let row = contribution(for: goal)
            for i in 0..<acc.count {
                acc[i] += row[i]
            }
        }
        if let primary {
            let row = contribution(for: primary)
            for i in 0..<acc.count {
                acc[i] += row[i]   // primary counted a second time
            }
        }

        let sum = acc.reduce(0, +)
        let w = sum > 0 ? acc.map { $0 / sum } : base.map { $0 / Double(base.count) }

        return MyPathWeightVector(
            fit: w[0],
            efficiency: w[1],
            outcome: w[2],
            flexibility: w[3],
            switchingEase: w[4],
            strengthsFit: w[5],
            riskResilience: w[6],
            constraintFit: w[7]
        )
    }
}
