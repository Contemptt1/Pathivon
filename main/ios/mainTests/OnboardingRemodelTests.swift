import XCTest
@testable import main

/// Onboarding remodel P1 — the base-account routing seam, the birthday age
/// gate, and the heavy-predicate rename fallout. See onboarding-remodel-plan §3.
@MainActor
final class OnboardingRemodelBaseAccountTests: XCTestCase {

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    // MARK: Base-account gate (username + birthday)

    func testSampleProfileHasNoBaseAccount() {
        XCTAssertFalse(StudentProfile.sample.hasCompletedBaseAccount)
    }

    func testUsernameAndBirthdaySatisfyBaseAccount() {
        var profile = StudentProfile.sample
        profile.username = "avery"
        profile.dateOfBirth = date(2005, 3, 14)
        XCTAssertTrue(profile.hasCompletedBaseAccount)
    }

    func testUsernameWithoutBirthdayIsNotBaseAccount() {
        var profile = StudentProfile.sample
        profile.username = "avery"
        profile.dateOfBirth = nil
        XCTAssertFalse(profile.hasCompletedBaseAccount)
    }

    func testBirthdayWithoutUsernameIsNotBaseAccount() {
        var profile = StudentProfile.sample
        profile.username = "   "
        profile.dateOfBirth = date(2005, 3, 14)
        XCTAssertFalse(profile.hasCompletedBaseAccount)
    }

    // MARK: Seam separation — base account is NOT the heavy Path Finder profile

    func testBaseAccountAloneDoesNotSatisfyPathFinderProfile() {
        var profile = StudentProfile.sample
        profile.username = "avery"
        profile.dateOfBirth = date(2005, 3, 14)
        XCTAssertTrue(profile.hasCompletedBaseAccount)
        XCTAssertFalse(
            profile.hasCompletedPathFinderProfile,
            "A base account must not unlock the deterministic scenario engine — the heavy fields still gate it."
        )
    }

    // MARK: Auto display name

    func testAutoDisplayNameSplitsOnSeparators() {
        XCTAssertEqual(AppSession.autoDisplayName(fromUsername: "avery.lee"), "Avery Lee")
        XCTAssertEqual(AppSession.autoDisplayName(fromUsername: "jordan_brooks"), "Jordan Brooks")
    }

    func testAutoDisplayNameSingleToken() {
        XCTAssertEqual(AppSession.autoDisplayName(fromUsername: "averydebug"), "Averydebug")
    }
}

/// Onboarding remodel P1 — calendar-correct age gate (founder decision D1: 13+).
final class OnboardingRemodelAgeGateTests: XCTestCase {

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    /// Fixed reference so boundary math is deterministic.
    private var referenceDate: Date { date(2026, 7, 11) }

    func testMinimumAgeIsThirteen() {
        XCTAssertEqual(AgeGate.minimumAge, 13)
    }

    func testExactlyThirteenOnBirthdayIsEligible() {
        // Born 2013-07-11 → turns 13 on the reference date itself.
        XCTAssertTrue(AgeGate.meetsMinimum(birthDate: date(2013, 7, 11), asOf: referenceDate))
        XCTAssertEqual(AgeGate.age(birthDate: date(2013, 7, 11), asOf: referenceDate), 13)
    }

    func testDayBeforeThirteenthBirthdayIsNotEligible() {
        // Born 2013-07-12 → still 12 on 2026-07-11.
        XCTAssertFalse(AgeGate.meetsMinimum(birthDate: date(2013, 7, 12), asOf: referenceDate))
        XCTAssertEqual(AgeGate.age(birthDate: date(2013, 7, 12), asOf: referenceDate), 12)
    }

    func testTwelveIsNotEligible() {
        XCTAssertFalse(AgeGate.meetsMinimum(birthDate: date(2014, 7, 11), asOf: referenceDate))
    }

    func testSeventeenIsEligible() {
        XCTAssertTrue(AgeGate.meetsMinimum(birthDate: date(2009, 1, 1), asOf: referenceDate))
    }

    func testEighteenIsEligible() {
        XCTAssertTrue(AgeGate.meetsMinimum(birthDate: date(2008, 7, 11), asOf: referenceDate))
    }
}
