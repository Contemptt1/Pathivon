import Foundation

// MARK: - Free-tier sample personas (simulator remodel S5-B, plan §7·a)
//
// The teaser shows a FULLY-WORKED example dashboard for a clearly labeled
// fictional student in the free user's own interest area. Two hard rules shape
// this file:
//
//   1. NOTHING HERE IS FABRICATED DATA. A persona supplies only *inputs* — the
//      same answers the guided interview captures (anchor, confidence, goals,
//      strengths, resilience, constraints). Every number the teaser shows is
//      then computed by the real `PathScenarioEngine` over those inputs, with
//      the real cited field data, exactly as it would be for a paying user. If
//      the engine's data or weights change, the sample's numbers change with
//      them. There are no hardcoded match percentages anywhere in the teaser.
//   2. THE SAMPLE IS NEVER THE VIEWER'S RESULT. The persona is fictional and
//      labelled as such, persistently, in `MyPathTeaserView`. The match % shown
//      is the fictional student's fit score, not the viewer's.
//
// Cluster coverage: one persona per `FeedInterestCluster`, picked to match the
// viewer's own onboarding interest capture (plan §7·a: "in the free user's own
// interest area ... default sample if skipped").
//
// FOUNDER: casting review — persona names, schools, standings and the specific
// answer sets below are PLACEHOLDERS pending founder casting (open plan item
// §13.1, "Sample student casting"). They are deliberately ordinary and
// unremarkable rather than aspirational: a sample student should read as a
// plausible peer, not a success story. Nothing downstream depends on the exact
// strings — swap them freely. What must NOT change without re-review: the
// personas stay fictional, stay labelled, and keep supplying *inputs only*.

/// One fictional sample student. Inputs only — see the file header.
struct MyPathSamplePersona: Equatable {
    let cluster: FeedInterestCluster
    /// First name only — the teaser banner shows "Sample · {name} · {field} · {standing}".
    let name: String
    let standing: String
    let school: String
    let gradYear: String
    /// The anchor path the sample read is built around (also the banner's "field").
    let anchorMajor: String
    /// The alternate the sample student is weighing, scored as a real alternative.
    let alternateMajor: String

    // Interview inputs (the engine's actual scoring surface).
    let confidence: Int
    let reasons: [String]
    let goals: [PathGoal]
    let primaryGoal: PathGoal
    let strengths: [StrengthTrait]
    let resilience: [ResilienceTrait]
    let costSensitivity: CostSensitivity
    let relocation: RelocationPreference
    let timeConstrained: Bool
    let worksWhileStudying: Bool

    /// The field label used in the sample framing (banner + ledger copy).
    var fieldLabel: String { anchorMajor }

    /// The persona's profile — a real `StudentProfile`, so the engine scores it
    /// through exactly the same path a live account takes.
    var profile: StudentProfile {
        var profile = StudentProfile.sample
        profile.firstName = name
        profile.preferredName = name
        profile.school = school
        profile.standing = standing
        profile.academicStartingPoint = .switchingMajor
        profile.currentMajor = anchorMajor
        profile.alternateMajor = alternateMajor
        profile.alternatePathType = .major
        profile.graduationYear = gradYear
        profile.primaryGoal = primaryGoal.rawValue
        profile.costSensitivity = costSensitivity
        profile.willingToRelocate = relocation
        return profile
    }

    /// The persona's interview answers, in the engine's own input shape.
    var interview: MyPathInterviewData {
        MyPathInterviewData(
            confidence: confidence,
            reasonSelections: reasons,
            customReason: nil,
            goalSelections: goals,
            primaryGoal: primaryGoal,
            strengthSelections: strengths,
            resilienceSelections: resilience,
            constraints: MyPathConstraints(
                costSensitivity: costSensitivity,
                willingToRelocate: relocation,
                timeConstrained: timeConstrained,
                worksWhileStudying: worksWhileStudying
            )
        )
    }

    /// Runs the REAL engine over the persona's inputs. No cached, no seeded, no
    /// hand-tuned numbers — the sample read is computed on every render, from
    /// the same code path and the same cited data a paying user's read uses.
    func read(engine: PathScenarioEngine, insights: [OccupationInsight] = []) -> MyPathRead {
        engine.resolveMyPathRead(
            profile: profile,
            interview: interview,
            anchor: MyPathCandidate(label: anchorMajor, type: .major, source: "anchor"),
            providedAlternatives: [
                MyPathCandidate(label: alternateMajor, type: .major, source: "alternate")
            ],
            insights: insights
        )
    }
}

/// The sample cast + the rule for picking which one a given viewer sees.
enum MyPathSampleCast {
    /// The persona shown when the viewer's interest area is unknown (skipped the
    /// onboarding capture, or their major maps to no cluster). Business &
    /// Finance is the plan's own worked example (§7·a, "Sample: Maya · Finance
    /// · junior") and the widest-overlap cluster in the taxonomy.
    static let defaultCluster: FeedInterestCluster = .businessFinance

    /// The persona for `cluster`, falling back to the default persona when the
    /// cluster has no cast entry. Total by construction — `all` covers every
    /// `FeedInterestCluster` case, and `MyPathSampleCastTests` proves it.
    static func persona(for cluster: FeedInterestCluster?) -> MyPathSamplePersona {
        guard let cluster, let persona = all[cluster] else {
            // `all` always contains the default cluster (test-enforced); the
            // final fallback exists only to keep this non-optional.
            return all[defaultCluster] ?? maya
        }
        return persona
    }

    /// Resolves the viewer's interest area, in priority order:
    ///   1. their onboarding interest capture (plan §7·a — the explicit signal),
    ///   2. the cluster their declared major maps to (still their own area),
    ///   3. nil → default persona.
    /// Read-only: resolving never writes anything to the viewer's account.
    static func cluster(
        forSeed seed: FeedInterestSeed?,
        profile: StudentProfile,
        insights: [OccupationInsight] = []
    ) -> FeedInterestCluster? {
        if let seeded = seed?.clusters.first { return seeded }
        let major = profile.currentMajorValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !major.isEmpty else { return nil }
        return MajorTaxonomy.cluster(for: major, insights: insights)
    }

    // MARK: The cast
    //
    // FOUNDER: casting review — see the file header. Names/schools/standings are
    // placeholders (plan §13.1). Strength and resilience picks are drawn from
    // `ClusterStrengthProfile` / `ClusterResilienceProfile` so each sample reads
    // as a plausible fit for its own field; confidence values are deliberately
    // mixed (not everyone is a 90) so the cast doesn't imply every read comes
    // back glowing.

    static let maya = MyPathSamplePersona(
        cluster: .businessFinance,
        name: "Maya",
        standing: "Junior",
        school: "State university",
        gradYear: "2028",
        anchorMajor: "Finance",
        alternateMajor: "Economics",
        confidence: 70,
        reasons: ["The pay and long-term earnings", "It feels stable and in demand"],
        goals: [.findBestFit, .maximizeSalary],
        primaryGoal: .findBestFit,
        strengths: [.quantitativeReasoning, .analyticalProblemSolving, .communication, .organizationExecution],
        resilience: [.soundJudgment, .clearCommunication, .adaptability],
        costSensitivity: .medium,
        relocation: .yes,
        timeConstrained: false,
        worksWhileStudying: true
    )

    static let all: [FeedInterestCluster: MyPathSamplePersona] = [
        .businessFinance: maya,

        .technologyComputing: MyPathSamplePersona(
            cluster: .technologyComputing,
            name: "Devin",
            standing: "Sophomore",
            school: "State university",
            gradYear: "2029",
            anchorMajor: "Computer Science",
            alternateMajor: "Information Systems",
            confidence: 65,
            reasons: ["I'm good at it / it comes naturally", "It keeps a lot of doors open"],
            goals: [.findBestFit, .keepOptionsFlexible],
            primaryGoal: .findBestFit,
            strengths: [.digitalTechnical, .analyticalProblemSolving, .quantitativeReasoning, .attentionToDetail],
            resilience: [.continuousLearning, .adaptability, .collaboration],
            costSensitivity: .high,
            relocation: .maybe,
            timeConstrained: false,
            worksWhileStudying: true
        ),

        .engineeringManufacturing: MyPathSamplePersona(
            cluster: .engineeringManufacturing,
            name: "Rosa",
            standing: "Junior",
            school: "State university",
            gradYear: "2028",
            anchorMajor: "Mechanical Engineering",
            alternateMajor: "Industrial Engineering",
            confidence: 75,
            reasons: ["I'm good at it / it comes naturally", "It feels stable and in demand"],
            goals: [.findBestFit, .improveJobStability],
            primaryGoal: .findBestFit,
            strengths: [.technicalBuilding, .quantitativeReasoning, .analyticalProblemSolving, .attentionToDetail],
            resilience: [.soundJudgment, .continuousLearning, .collaboration],
            costSensitivity: .medium,
            relocation: .yes,
            timeConstrained: false,
            worksWhileStudying: false
        ),

        .healthMedicine: MyPathSamplePersona(
            cluster: .healthMedicine,
            name: "Priya",
            standing: "Sophomore",
            school: "State university",
            gradYear: "2029",
            anchorMajor: "Nursing",
            alternateMajor: "Public Health",
            confidence: 68,
            reasons: ["I want to help people or make an impact", "It feels stable and in demand"],
            goals: [.findBestFit, .improveJobStability],
            primaryGoal: .findBestFit,
            strengths: [.interpersonalEmpathy, .attentionToDetail, .scientificInquiry, .communication],
            resilience: [.composureUnderPressure, .soundJudgment, .clearCommunication],
            costSensitivity: .high,
            relocation: .no,
            timeConstrained: true,
            worksWhileStudying: true
        ),

        .scienceResearch: MyPathSamplePersona(
            cluster: .scienceResearch,
            name: "Theo",
            standing: "Junior",
            school: "State university",
            gradYear: "2028",
            anchorMajor: "Biology",
            alternateMajor: "Biochemistry",
            confidence: 55,
            reasons: ["I genuinely find the subject interesting"],
            goals: [.findBestFit, .prepareGradSchool],
            primaryGoal: .prepareGradSchool,
            strengths: [.scientificInquiry, .analyticalProblemSolving, .attentionToDetail],
            resilience: [.continuousLearning, .soundJudgment, .initiativeOwnership],
            costSensitivity: .medium,
            relocation: .maybe,
            timeConstrained: false,
            worksWhileStudying: false
        ),

        .artsDesignMedia: MyPathSamplePersona(
            cluster: .artsDesignMedia,
            name: "Jonah",
            standing: "Sophomore",
            school: "State university",
            gradYear: "2029",
            anchorMajor: "Graphic Design",
            alternateMajor: "Marketing",
            confidence: 50,
            reasons: ["I genuinely find the subject interesting", "I'm good at it / it comes naturally"],
            goals: [.findBestFit, .keepOptionsFlexible],
            primaryGoal: .findBestFit,
            strengths: [.creativeExpression, .communication, .digitalTechnical],
            resilience: [.adaptability, .initiativeOwnership, .continuousLearning],
            costSensitivity: .high,
            relocation: .maybe,
            timeConstrained: false,
            worksWhileStudying: true
        ),

        .tradesSkilledLabor: MyPathSamplePersona(
            cluster: .tradesSkilledLabor,
            name: "Marcus",
            standing: "Second year",
            school: "Community college",
            gradYear: "2027",
            anchorMajor: "Construction Management",
            alternateMajor: "Electrical Technology",
            confidence: 72,
            reasons: ["It's a fast route into working", "I'm good at it / it comes naturally"],
            goals: [.enterWorkforceQuickly, .reduceDebt],
            primaryGoal: .enterWorkforceQuickly,
            strengths: [.technicalBuilding, .physicalPractical, .attentionToDetail, .organizationExecution],
            resilience: [.soundJudgment, .composureUnderPressure, .initiativeOwnership],
            costSensitivity: .high,
            relocation: .no,
            timeConstrained: true,
            worksWhileStudying: true
        ),

        .educationHumanServices: MyPathSamplePersona(
            cluster: .educationHumanServices,
            name: "Alina",
            standing: "Junior",
            school: "State university",
            gradYear: "2028",
            anchorMajor: "Psychology",
            alternateMajor: "Social Work",
            confidence: 58,
            reasons: ["I want to help people or make an impact", "I genuinely find the subject interesting"],
            goals: [.findBestFit, .keepOptionsFlexible],
            primaryGoal: .findBestFit,
            strengths: [.interpersonalEmpathy, .communication, .organizationExecution],
            resilience: [.clearCommunication, .adaptability, .composureUnderPressure],
            costSensitivity: .high,
            relocation: .no,
            timeConstrained: false,
            worksWhileStudying: true
        ),

        .lawGovernmentPublicService: MyPathSamplePersona(
            cluster: .lawGovernmentPublicService,
            name: "Nathan",
            standing: "Junior",
            school: "State university",
            gradYear: "2028",
            anchorMajor: "Political Science",
            alternateMajor: "Criminal Justice",
            confidence: 62,
            reasons: ["I want to help people or make an impact", "It keeps a lot of doors open"],
            goals: [.findBestFit, .prepareGradSchool],
            primaryGoal: .findBestFit,
            strengths: [.communication, .analyticalProblemSolving, .leadershipInfluence, .attentionToDetail],
            resilience: [.clearCommunication, .soundJudgment, .composureUnderPressure],
            costSensitivity: .medium,
            relocation: .yes,
            timeConstrained: false,
            worksWhileStudying: false
        ),

        .agricultureEnvironment: MyPathSamplePersona(
            cluster: .agricultureEnvironment,
            name: "Cole",
            standing: "Sophomore",
            school: "State university",
            gradYear: "2029",
            anchorMajor: "Environmental Science",
            alternateMajor: "Agricultural Business",
            confidence: 60,
            reasons: ["I genuinely find the subject interesting", "I want to help people or make an impact"],
            goals: [.findBestFit, .improveJobStability],
            primaryGoal: .findBestFit,
            strengths: [.scientificInquiry, .physicalPractical, .organizationExecution, .analyticalProblemSolving],
            resilience: [.adaptability, .soundJudgment, .initiativeOwnership],
            costSensitivity: .medium,
            relocation: .yes,
            timeConstrained: false,
            worksWhileStudying: true
        ),

        .hospitalityCulinary: MyPathSamplePersona(
            cluster: .hospitalityCulinary,
            name: "Sofia",
            standing: "Second year",
            school: "State university",
            gradYear: "2028",
            anchorMajor: "Hospitality Management",
            alternateMajor: "Business Administration",
            confidence: 66,
            reasons: ["The lifestyle or work-life balance fits me", "I'm good at it / it comes naturally"],
            goals: [.findBestFit, .enterWorkforceQuickly],
            primaryGoal: .findBestFit,
            strengths: [.interpersonalEmpathy, .organizationExecution, .communication, .creativeExpression],
            resilience: [.composureUnderPressure, .adaptability, .clearCommunication],
            costSensitivity: .high,
            relocation: .maybe,
            timeConstrained: true,
            worksWhileStudying: true
        ),

        .sportsFitnessRecreation: MyPathSamplePersona(
            cluster: .sportsFitnessRecreation,
            name: "Bree",
            standing: "Junior",
            school: "State university",
            gradYear: "2028",
            anchorMajor: "Kinesiology",
            alternateMajor: "Athletic Training",
            confidence: 64,
            reasons: ["I genuinely find the subject interesting", "I want to help people or make an impact"],
            goals: [.findBestFit, .prepareGradSchool],
            primaryGoal: .findBestFit,
            strengths: [.physicalPractical, .interpersonalEmpathy, .communication, .leadershipInfluence],
            resilience: [.composureUnderPressure, .clearCommunication, .collaboration],
            costSensitivity: .medium,
            relocation: .maybe,
            timeConstrained: false,
            worksWhileStudying: true
        )
    ]
}
