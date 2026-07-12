import XCTest
@testable import main

/// Simulator remodel S1 — the trimmed My Path intake predicate (plan §2).
/// It must be lighter than `hasCompletedPathFinderProfile` (no name, no
/// schoolEmail, no home location, no grad year) while still requiring every
/// field the engine actually scores on.
final class MyPathIntakeTests: XCTestCase {

    /// A minimal profile that satisfies My Path intake for a declared major.
    private func declaredIntakeProfile() -> StudentProfile {
        StudentProfile(
            username: "casey",
            preferredName: "Casey",
            avatarImageData: nil,
            firstName: "",            // NOT required by My Path intake
            lastName: "",             // NOT required
            middleInitial: "",
            dateOfBirth: nil,         // NOT required
            schoolEmail: "",          // NOT required (stays in D12 flow)
            homeCity: "",             // NOT required
            homeState: "",            // NOT required
            school: "University of Iowa",
            verifiedSchoolName: "University of Iowa",
            isSchoolVerified: false,
            standing: "Junior",
            academicStartingPoint: .declaredMajor,
            currentMajor: "Finance",
            alternateMajor: "",
            alternatePathType: .major,
            additionalPaths: [],
            additionalPathTypes: [],
            graduationYear: "",       // NOT required (optional milestone hint)
            primaryGoal: "Maximize salary",
            preferredLocationState: "",   // NOT required (optional)
            preferredLocationCity: "",
            willingToRelocate: .yes,
            costSensitivity: .medium
        )
    }

    func testEmptyProfileFailsIntake() {
        XCTAssertFalse(StudentProfile.sample.hasCompletedMyPathIntake)
    }

    func testDeclaredMajorMinimalProfilePassesIntake() {
        XCTAssertTrue(declaredIntakeProfile().hasCompletedMyPathIntake)
    }

    func testIntakeDoesNotRequireNameEmailOrHomeLocation() {
        var profile = declaredIntakeProfile()
        // Already has empty name/email/home/grad/preferred and still passes.
        XCTAssertTrue(profile.hasCompletedMyPathIntake)
        // The old heavy predicate should NOT pass on the same minimal profile.
        XCTAssertFalse(
            profile.hasCompletedPathFinderProfile,
            "The trimmed intake must be genuinely lighter than the Path Finder predicate"
        )
        // Sanity: still passes after clearing preferred location explicitly.
        profile.preferredLocationCity = ""
        profile.preferredLocationState = ""
        XCTAssertTrue(profile.hasCompletedMyPathIntake)
    }

    func testMissingRequiredFieldsFailIntake() {
        var profile = declaredIntakeProfile()

        profile.school = ""
        XCTAssertFalse(profile.hasCompletedMyPathIntake, "school is required")

        profile = declaredIntakeProfile()
        profile.standing = ""
        XCTAssertFalse(profile.hasCompletedMyPathIntake, "standing is required")

        profile = declaredIntakeProfile()
        profile.primaryGoal = ""
        XCTAssertFalse(profile.hasCompletedMyPathIntake, "primary goal is required")

        profile = declaredIntakeProfile()
        profile.costSensitivity = nil
        XCTAssertFalse(profile.hasCompletedMyPathIntake, "cost sensitivity is required")

        profile = declaredIntakeProfile()
        profile.academicStartingPoint = nil
        XCTAssertFalse(profile.hasCompletedMyPathIntake, "starting point is required")
    }

    func testCurrentMajorRequiredOnlyWhereApplicable() {
        var profile = declaredIntakeProfile()
        profile.currentMajor = nil
        XCTAssertFalse(
            profile.hasCompletedMyPathIntake,
            "a declared major must supply a current major"
        )

        // Undecided does not require a current major.
        profile = declaredIntakeProfile()
        profile.academicStartingPoint = .undecided
        profile.currentMajor = nil
        XCTAssertTrue(profile.hasCompletedMyPathIntake)
    }

    func testComparisonSetRequiredWhereStartingPointImpliesIt() {
        // Switching requires an alternate.
        var profile = declaredIntakeProfile()
        profile.academicStartingPoint = .switchingMajor
        profile.alternateMajor = ""
        XCTAssertFalse(profile.hasCompletedMyPathIntake, "a switch needs a comparison alternate")

        profile.alternateMajor = "Computer Science"
        XCTAssertTrue(profile.hasCompletedMyPathIntake)

        // Adding a secondary path requires an alternate OR an additional path.
        profile = declaredIntakeProfile()
        profile.academicStartingPoint = .addingSecondaryPath
        profile.alternateMajor = ""
        profile.additionalPaths = []
        XCTAssertFalse(profile.hasCompletedMyPathIntake)

        profile.additionalPaths = ["Minor in Data Science"]
        XCTAssertTrue(profile.hasCompletedMyPathIntake)
    }

    func testRelocationRequiredUnlessOpenToAnywhere() {
        var profile = declaredIntakeProfile()
        profile.willingToRelocate = nil
        XCTAssertFalse(
            profile.hasCompletedMyPathIntake,
            "relocation willingness is required when not open-to-anywhere"
        )

        // Open-to-anywhere is treated as neutral-complete: intake passes even
        // with no explicit relocation answer.
        profile = declaredIntakeProfile()
        profile.preferredLocationState = "Open to anywhere in the U.S."
        profile.willingToRelocate = nil
        XCTAssertTrue(profile.isOpenToAnywhereInUS)
        XCTAssertTrue(profile.hasCompletedMyPathIntake)
    }

    #if DEBUG
    func testDebugAutoLoginStudentPassesIntake() {
        XCTAssertTrue(StudentProfile.debugAutoLoginStudent.hasCompletedMyPathIntake)
    }
    #endif
}
