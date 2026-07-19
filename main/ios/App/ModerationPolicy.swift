import Foundation

/// Client-side interpretation of the founder-managed moderation columns.
/// The database remains authoritative; these types only decide what the app renders.
enum AccountAccessState: String, Codable, Hashable, Sendable {
    case active
    case suspended
    case pendingDeletion = "pending_deletion"
}

enum ContentDistributionLevel: String, Codable, Hashable, Sendable {
    case normal
    case mild
    case moderate
    case severe

    var recommendationPercent: UInt64 {
        switch self {
        case .normal: 100
        case .mild: 50
        case .moderate: 20
        case .severe: 0
        }
    }
}

enum ContentAudienceLevel: String, Codable, Hashable, Sendable {
    case general
    case adultsOnly = "18-plus"
}

enum PostModerationState: String, Codable, Hashable, Sendable {
    case visible
    case quarantined
    case removed
}

struct AccountModerationPolicy: Hashable, Sendable {
    static let unrestricted = AccountModerationPolicy()

    let accessState: AccountAccessState
    let restrictionExpiresAt: Date?
    let postingRestrictedUntil: Date?
    let distributionLevel: ContentDistributionLevel
    let audienceLevel: ContentAudienceLevel

    init(
        accessState: AccountAccessState = .active,
        restrictionExpiresAt: Date? = nil,
        postingRestrictedUntil: Date? = nil,
        distributionLevel: ContentDistributionLevel = .normal,
        audienceLevel: ContentAudienceLevel = .general
    ) {
        self.accessState = accessState
        self.restrictionExpiresAt = restrictionExpiresAt
        self.postingRestrictedUntil = postingRestrictedUntil
        self.distributionLevel = distributionLevel
        self.audienceLevel = audienceLevel
    }

    func isAccountRestricted(at date: Date = .now) -> Bool {
        guard accessState != .active else { return false }
        guard let restrictionExpiresAt else { return true }
        return restrictionExpiresAt > date
    }

    func isPostingRestricted(at date: Date = .now) -> Bool {
        guard let postingRestrictedUntil else { return false }
        return postingRestrictedUntil > date
    }
}

struct PostModerationPolicy: Hashable, Sendable {
    static let unrestricted = PostModerationPolicy()

    let state: PostModerationState
    let distributionLevel: ContentDistributionLevel
    let audienceLevel: ContentAudienceLevel

    init(
        state: PostModerationState = .visible,
        distributionLevel: ContentDistributionLevel = .normal,
        audienceLevel: ContentAudienceLevel = .general
    ) {
        self.state = state
        self.distributionLevel = distributionLevel
        self.audienceLevel = audienceLevel
    }

    func isVisible(viewerIsAdult: Bool) -> Bool {
        guard state == .visible else { return false }
        return audienceLevel == .general || viewerIsAdult
    }

    /// Stable bucketing makes reduced distribution testable and prevents a post
    /// from flickering in and out of one viewer's recommendation feed.
    func isRecommendationEligible(viewerKey: String, postID: String) -> Bool {
        let percent = distributionLevel.recommendationPercent
        guard percent > 0 else { return false }
        guard percent < 100 else { return true }

        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in "\(viewerKey):\(postID)".utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return hash % 100 < percent
    }
}
