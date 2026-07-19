import XCTest
@testable import main

/// Ops-granted Path Finder access (`user_profiles.sim_access`, simulator-remodel
/// plan §7·c). The iOS client only ever READS this flag — it's granted/revoked
/// by the founder via the PathivonOps console using an admin Supabase client.
/// These tests cover the two guarantees that matter for a fail-closed read:
/// an absent/stale-format local snapshot decodes to `false`, and a `true`
/// value round-trips once present. They also pin down that the S5 entry gate
/// itself stays open today regardless of what the flag says — flipping the
/// gate is a separate, not-yet-taken step.
final class StudentProfileSimAccessCodableTests: XCTestCase {

    func testNewProfilesStartWithoutAccess() {
        XCTAssertFalse(StudentProfile.sample.simAccess)
    }

    #if DEBUG
    func testDebugAutoLoginStudentStartsWithoutAccess() {
        XCTAssertFalse(
            StudentProfile.debugAutoLoginStudent.simAccess,
            "DEBUG auto-login should not silently grant sim_access — the gate is open pre-S5 anyway, so this flag isn't needed to unblock DEBUG flows"
        )
    }
    #endif

    func testCodableRoundTripPreservesGrantedAccess() throws {
        var profile = StudentProfile.sample
        profile.simAccess = true

        let data = try JSONEncoder().encode(profile)
        let decoded = try JSONDecoder().decode(StudentProfile.self, from: data)

        XCTAssertTrue(decoded.simAccess)
    }

    func testDecodingToleratesSnapshotsWithoutTheField() throws {
        // Mirrors both a pre-this-change local UserDefaults snapshot and a live
        // Supabase select(*) response from an environment where the
        // `sim_access` column doesn't exist yet: the key is simply absent.
        let data = try JSONEncoder().encode(StudentProfile.sample)
        var json = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        json.removeValue(forKey: "simAccess")
        let strippedData = try JSONSerialization.data(withJSONObject: json)

        let decoded = try JSONDecoder().decode(StudentProfile.self, from: strippedData)
        XCTAssertFalse(decoded.simAccess, "Absent sim_access must fail closed to false, never true")
    }

    func testDecodingToleratesNullValueForTheField() throws {
        let data = try JSONEncoder().encode(StudentProfile.sample)
        var json = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        json["simAccess"] = NSNull()
        let nulledData = try JSONSerialization.data(withJSONObject: json)

        let decoded = try JSONDecoder().decode(StudentProfile.self, from: nulledData)
        XCTAssertFalse(decoded.simAccess, "A null sim_access must fail closed to false")
    }
}

/// The S5 entry-gating seam (`App/MyPathStore.swift`). This task only plumbs
/// the `sim_access` flag end-to-end — it does not flip the gate. Until S5,
/// `MyPathAccess.isInterviewEntryEnabled` must keep returning `true`
/// unconditionally, including for a user with neither Plus nor `sim_access`.
final class MyPathAccessSeamTests: XCTestCase {

    func testEntryStaysOpenWithNeitherPlusNorSimAccess() {
        XCTAssertTrue(
            MyPathAccess.isInterviewEntryEnabled(plusEntitlement: false, simAccessFlag: false),
            "Pre-S5, interview entry must remain open regardless of entitlement/grant state"
        )
    }

    func testEntryStaysOpenEvenWithBothGrantsPresent() {
        XCTAssertTrue(
            MyPathAccess.isInterviewEntryEnabled(plusEntitlement: true, simAccessFlag: true),
            "The seam ignores its inputs until S5 flips the body — this documents that today's `true` isn't accidentally caused by the arguments"
        )
    }
}
