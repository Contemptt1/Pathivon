import Foundation

struct FeedPersonalizationSnapshot {
    let onboardingTags: Set<String>
    let followedCreatorIDs: Set<String>
    let savedContentIDs: Set<String>
    let likedPostIDs: Set<String>
    let dislikedPostIDs: Set<String>
    let blockedCreatorIDs: Set<String>
    let blockedPostIDs: Set<String>
    let interactions: [UserContentInteraction]
}

enum FeedPersonalizationService {
    private enum Ranking {
        static let followCreatorBoost = 16.0
        static let savedContentBoost = 18.0
        static let likedContentBoost = 14.0
        static let dislikedContentPenalty = -20.0
        static let blockedPenalty = -10_000.0
        static let onboardingTagBoost = 1.8
        static let tagAffinityMultiplier = 1.9
        static let creatorAffinityMultiplier = 2.4
        static let kindAffinityMultiplier = 1.4
        static let recencyHalfLifeDays = 9.0
        static let interactionDecayHalfLifeDays = 21.0
    }

    private static let interactionContributionCaps: [ContentInteractionType: ClosedRange<Double>] = [
        .open: 0...3.2,
        .like: 0...7.0,
        .save: 0...8.5,
        .dislike: -8.5...0,
        .block: -10.0...0
    ]

    static func personalize(
        matches: [DashboardContentMatch],
        snapshot: FeedPersonalizationSnapshot
    ) -> [DashboardContentMatch] {
        let affinity = buildAffinity(snapshot: snapshot)

        return matches
            .filter { shouldInclude($0, snapshot: snapshot) }
            .enumerated()
            .sorted { lhs, rhs in
                let leftScore = personalizedScore(
                    for: lhs.element,
                    snapshot: snapshot,
                    affinity: affinity
                )
                let rightScore = personalizedScore(
                    for: rhs.element,
                    snapshot: snapshot,
                    affinity: affinity
                )

                if leftScore == rightScore {
                    return lhs.offset < rhs.offset
                }

                return leftScore > rightScore
            }
            .map(\.element)
    }

    static func personalizeCreators(
        creators: [DashboardCreatorProfile],
        snapshot: FeedPersonalizationSnapshot
    ) -> [DashboardCreatorProfile] {
        let affinity = buildAffinity(snapshot: snapshot)

        return creators
            .filter { !snapshot.blockedCreatorIDs.contains($0.id) }
            .enumerated()
            .sorted { lhs, rhs in
                let leftScore = creatorScore(lhs.element, snapshot: snapshot, affinity: affinity)
                let rightScore = creatorScore(rhs.element, snapshot: snapshot, affinity: affinity)
                if leftScore == rightScore {
                    return lhs.offset < rhs.offset
                }
                return leftScore > rightScore
            }
            .map(\.element)
    }

    static func personalizedTopicLabels(
        fallbackLabels: [String],
        snapshot: FeedPersonalizationSnapshot
    ) -> [String] {
        let affinity = buildAffinity(snapshot: snapshot)
        let topTopics = affinity.tagScores
            .filter { $0.value > 0.75 }
            .sorted { lhs, rhs in
                if lhs.value == rhs.value {
                    return lhs.key < rhs.key
                }
                return lhs.value > rhs.value
            }
            .map { DashboardContentStudio.topicDisplayLabel(for: $0.key) }

        var labels = ["For You"]
        for label in topTopics where !labels.contains(label) {
            labels.append(label)
        }
        for label in fallbackLabels where !labels.contains(label) {
            labels.append(label)
        }
        return Array(labels.prefix(7))
    }

    private static func shouldInclude(
        _ match: DashboardContentMatch,
        snapshot: FeedPersonalizationSnapshot
    ) -> Bool {
        if snapshot.blockedPostIDs.contains(match.post.id) {
            return false
        }

        if let creatorID = match.post.creatorID, snapshot.blockedCreatorIDs.contains(creatorID) {
            return false
        }

        return true
    }

    private static func personalizedScore(
        for match: DashboardContentMatch,
        snapshot: FeedPersonalizationSnapshot,
        affinity: FeedAffinityProfile
    ) -> Double {
        if snapshot.blockedPostIDs.contains(match.post.id) {
            return Ranking.blockedPenalty
        }

        if let creatorID = match.post.creatorID, snapshot.blockedCreatorIDs.contains(creatorID) {
            return Ranking.blockedPenalty
        }

        var score = Double(match.relevanceScore) * 10

        let matchingOnboardingTags = Set(match.post.tags).intersection(snapshot.onboardingTags)
        score += Double(matchingOnboardingTags.count) * Ranking.onboardingTagBoost

        if let creatorID = match.post.creatorID {
            score += affinity.creatorScores[creatorID, default: 0] * Ranking.creatorAffinityMultiplier

            if snapshot.followedCreatorIDs.contains(creatorID) {
                score += Ranking.followCreatorBoost
            }
        }

        for tag in Set(match.post.tags) {
            score += affinity.tagScores[tag, default: 0] * Ranking.tagAffinityMultiplier
        }

        score += affinity.kindScores[match.post.contentType.rawValue, default: 0] * Ranking.kindAffinityMultiplier

        if snapshot.savedContentIDs.contains(match.post.id) {
            score += Ranking.savedContentBoost
        }

        if snapshot.likedPostIDs.contains(match.post.id) {
            score += Ranking.likedContentBoost
        }

        if snapshot.dislikedPostIDs.contains(match.post.id) {
            score += Ranking.dislikedContentPenalty
        }

        score += recencyScore(for: match.post.publishedAt)
        return score
    }

    private static func creatorScore(
        _ creator: DashboardCreatorProfile,
        snapshot: FeedPersonalizationSnapshot,
        affinity: FeedAffinityProfile
    ) -> Double {
        var score = affinity.creatorScores[creator.id, default: 0] * Ranking.creatorAffinityMultiplier

        if snapshot.followedCreatorIDs.contains(creator.id) {
            score += Ranking.followCreatorBoost
        }

        for tag in Set(creator.topicTags) {
            score += affinity.tagScores[tag, default: 0] * Ranking.tagAffinityMultiplier
            if snapshot.onboardingTags.contains(tag) {
                score += Ranking.onboardingTagBoost
            }
        }

        if creator.isVerified {
            score += 2
        }

        return score
    }

    private static func recencyScore(for date: Date?) -> Double {
        guard let date else {
            return 0
        }

        let ageDays = max(0, Date().timeIntervalSince(date) / 86_400)
        let decay = pow(0.5, ageDays / Ranking.recencyHalfLifeDays)
        return decay * 8
    }

    private static func buildAffinity(snapshot: FeedPersonalizationSnapshot) -> FeedAffinityProfile {
        var tagScores: [String: Double] = [:]
        var creatorScores: [String: Double] = [:]
        var kindScores: [String: Double] = [:]
        var perInteractionContribution: [String: Double] = [:]

        for tag in snapshot.onboardingTags {
            tagScores[tag, default: 0] += 1
        }

        for interaction in snapshot.interactions {
            let decayedWeight = interaction.interactionType.weight * decayMultiplier(for: interaction.recordedAt)
            let interactionKey = "\(interaction.contentID)::\(interaction.interactionType.rawValue)"
            let cappedWeight = cappedContribution(
                current: perInteractionContribution[interactionKey, default: 0],
                delta: decayedWeight,
                type: interaction.interactionType
            )
            let appliedDelta = cappedWeight - perInteractionContribution[interactionKey, default: 0]
            perInteractionContribution[interactionKey] = cappedWeight

            guard abs(appliedDelta) > 0.001 else { continue }

            if let creatorID = interaction.creatorID {
                creatorScores[creatorID, default: 0] += appliedDelta
            }

            kindScores[interaction.contentType.rawValue, default: 0] += appliedDelta * 0.45

            for tag in Set(interaction.tags) {
                tagScores[tag, default: 0] += appliedDelta * 0.65
            }
        }

        return FeedAffinityProfile(
            tagScores: tagScores,
            creatorScores: creatorScores,
            kindScores: kindScores
        )
    }

    private static func decayMultiplier(for date: Date?) -> Double {
        guard let date else {
            return 1
        }

        let ageDays = max(0, Date().timeIntervalSince(date) / 86_400)
        return pow(0.5, ageDays / Ranking.interactionDecayHalfLifeDays)
    }

    private static func cappedContribution(current: Double, delta: Double, type: ContentInteractionType) -> Double {
        let next = current + delta
        let limits = interactionContributionCaps[type, default: -18...18]
        return min(max(next, limits.lowerBound), limits.upperBound)
    }
}

private struct FeedAffinityProfile {
    let tagScores: [String: Double]
    let creatorScores: [String: Double]
    let kindScores: [String: Double]
}
