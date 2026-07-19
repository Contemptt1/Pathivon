import XCTest
@testable import main

final class ModerationPolicyTests: XCTestCase {
    func testTimedSuspensionExpires() {
        let now = Date(timeIntervalSince1970: 1_000)
        let policy = AccountModerationPolicy(
            accessState: .suspended,
            restrictionExpiresAt: now.addingTimeInterval(60)
        )

        XCTAssertTrue(policy.isAccountRestricted(at: now))
        XCTAssertFalse(policy.isAccountRestricted(at: now.addingTimeInterval(61)))
    }

    func testPermanentSuspensionRemainsRestricted() {
        let policy = AccountModerationPolicy(accessState: .suspended)
        XCTAssertTrue(policy.isAccountRestricted(at: .distantFuture))
    }

    func testPostingRestrictionExpires() {
        let now = Date(timeIntervalSince1970: 1_000)
        let policy = AccountModerationPolicy(postingRestrictedUntil: now.addingTimeInterval(60))

        XCTAssertTrue(policy.isPostingRestricted(at: now))
        XCTAssertFalse(policy.isPostingRestricted(at: now.addingTimeInterval(61)))
    }

    func testQuarantinedAndRemovedPostsAreHidden() {
        XCTAssertFalse(PostModerationPolicy(state: .quarantined).isVisible(viewerIsAdult: true))
        XCTAssertFalse(PostModerationPolicy(state: .removed).isVisible(viewerIsAdult: true))
    }

    func testAdultAudienceRequiresAdultViewer() {
        let policy = PostModerationPolicy(audienceLevel: .adultsOnly)
        XCTAssertFalse(policy.isVisible(viewerIsAdult: false))
        XCTAssertTrue(policy.isVisible(viewerIsAdult: true))
    }

    func testRecommendationBucketIsStable() {
        let policy = PostModerationPolicy(distributionLevel: .mild)
        let first = policy.isRecommendationEligible(viewerKey: "viewer", postID: "post")
        for _ in 0..<20 {
            XCTAssertEqual(first, policy.isRecommendationEligible(viewerKey: "viewer", postID: "post"))
        }
    }

    func testSevereDistributionNeverEntersRecommendations() {
        let policy = PostModerationPolicy(distributionLevel: .severe)
        XCTAssertFalse(policy.isRecommendationEligible(viewerKey: "viewer", postID: "post"))
    }
}
