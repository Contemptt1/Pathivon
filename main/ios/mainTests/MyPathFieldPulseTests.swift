import XCTest
@testable import main

/// Simulator remodel S4-C — field pulse module (plan §6·2).
/// The filter must be deterministic (tag/cluster overlap, newest-first, capped
/// at 3, no engagement ranking, no randomness) and fail closed to the honest
/// empty state whenever there's no confident field signal or no matching
/// curated content — never padded with loosely-related items.
final class MyPathFieldPulseTests: XCTestCase {

    private func post(
        id: String,
        tags: [String],
        daysAgo: Double,
        kind: DashboardFeedKind = .marketUpdate
    ) -> DashboardContentPost {
        DashboardContentPost(
            id: id,
            kind: kind,
            title: "Post \(id)",
            summary: "Summary \(id)",
            sourceLabel: "Pathivon Signals",
            timestampLabel: "Updated",
            topicLabel: "Topic",
            tags: tags,
            creatorID: nil,
            publishedAt: Calendar.current.date(byAdding: .hour, value: -Int(daysAgo * 24), to: .now)
        )
    }

    // MARK: - Nil cluster fails closed

    func testNilClusterProducesEmptyResult() {
        let posts = [post(id: "a", tags: ["business", "job-market"], daysAgo: 1)]
        XCTAssertTrue(MyPathFieldPulseModule.relevantUpdates(cluster: nil, posts: posts).isEmpty)
    }

    // MARK: - Tag overlap is the match rule

    func testMatchesOnlyPostsSharingAClusterTag() {
        let matching = post(id: "match", tags: ["business", "unrelated"], daysAgo: 1)
        let nonMatching = post(id: "no-match", tags: ["healthcare"], daysAgo: 1)
        let posts = [matching, nonMatching]

        let result = MyPathFieldPulseModule.relevantUpdates(cluster: .businessFinance, posts: posts)

        XCTAssertEqual(result.map(\.id), ["match"])
    }

    func testOnlyMarketUpdateKindIsEligible() {
        // Same tags, but an educator note — the pulse is market updates only,
        // reusing the SAME curated pipeline the plan specifies (plan §6·2).
        let note = post(id: "note", tags: ["business"], daysAgo: 1, kind: .educatorNote)
        let update = post(id: "update", tags: ["business"], daysAgo: 2, kind: .marketUpdate)

        let result = MyPathFieldPulseModule.relevantUpdates(cluster: .businessFinance, posts: [note, update])

        XCTAssertEqual(result.map(\.id), ["update"])
    }

    // MARK: - Newest-first, deterministic ordering — no engagement ranking

    func testOrdersNewestFirst() {
        let older = post(id: "older", tags: ["business"], daysAgo: 5)
        let newer = post(id: "newer", tags: ["job-market"], daysAgo: 1)
        let middle = post(id: "middle", tags: ["business"], daysAgo: 3)

        let result = MyPathFieldPulseModule.relevantUpdates(
            cluster: .businessFinance,
            posts: [older, newer, middle]
        )

        XCTAssertEqual(result.map(\.id), ["newer", "middle", "older"])
    }

    func testTiesBreakDeterministicallyOnID() {
        let now = Date()
        let a = DashboardContentPost(
            id: "b-post", kind: .marketUpdate, title: "B", summary: "B",
            sourceLabel: "S", timestampLabel: "T", topicLabel: "T",
            tags: ["business"], creatorID: nil, publishedAt: now
        )
        let b = DashboardContentPost(
            id: "a-post", kind: .marketUpdate, title: "A", summary: "A",
            sourceLabel: "S", timestampLabel: "T", topicLabel: "T",
            tags: ["business"], creatorID: nil, publishedAt: now
        )

        let result1 = MyPathFieldPulseModule.relevantUpdates(cluster: .businessFinance, posts: [a, b])
        let result2 = MyPathFieldPulseModule.relevantUpdates(cluster: .businessFinance, posts: [b, a])

        XCTAssertEqual(result1.map(\.id), result2.map(\.id), "Ordering must not depend on input order")
    }

    // MARK: - Cap at 3 — a pulse, not a feed

    func testCapsAtThreeEvenWithMoreMatches() {
        let posts = (0..<6).map { post(id: "p\($0)", tags: ["business"], daysAgo: Double($0)) }
        let result = MyPathFieldPulseModule.relevantUpdates(cluster: .businessFinance, posts: posts)
        XCTAssertEqual(result.count, 3)
        // Newest three (p0, p1, p2 — smallest daysAgo).
        XCTAssertEqual(result.map(\.id), ["p0", "p1", "p2"])
    }

    // MARK: - Honest empty state — no matches, no padding

    func testNoMatchingTagsProducesEmptyResult() {
        let posts = [post(id: "a", tags: ["healthcare"], daysAgo: 1)]
        XCTAssertTrue(MyPathFieldPulseModule.relevantUpdates(cluster: .businessFinance, posts: posts).isEmpty)
    }

    func testEmptyPostsProducesEmptyResult() {
        XCTAssertTrue(MyPathFieldPulseModule.relevantUpdates(cluster: .businessFinance, posts: []).isEmpty)
    }
}
