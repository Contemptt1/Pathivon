import Foundation
import Supabase

enum SchoolMajorSource {
    case officialOverride
    case schoolSpecificPrograms
    case nationalFallback
    case generalFallback
}

struct SchoolMajorLookupResult {
    let majors: [String]
    let source: SchoolMajorSource
}

struct LookupCatalog {
    let schools: [String]
    let defaultMajors: [String]
}

struct DashboardContentPayload {
    let creators: [DashboardCreatorProfile]
    let posts: [DashboardContentPost]
}

struct ContentInteractionState {
    let followedCreatorIDs: Set<String>
    let followedStudentIDs: Set<String>
    let savedMarketUpdateIDs: Set<String>
    let savedCreatorPostIDs: Set<String>
    let blockedCreatorIDs: Set<String>
    let blockedPostIDs: Set<String>
    let followerCountsByCreatorID: [String: Int]
    let followerCountsByStudentID: [String: Int]
    let followingCountsByUserID: [String: Int]
    let commentCountsByPostID: [String: Int]
    let likeCountsByPostID: [String: Int]
    let dislikeCountsByPostID: [String: Int]
    let currentUserReactionsByPostID: [String: PostReactionType]
    let repostCountsByPostID: [String: Int]
    let currentUserRepostedPostIDs: Set<String>
    let interactions: [UserContentInteraction]
}

struct PublicStudentProfile: Identifiable, Equatable {
    let id: UUID
    let displayName: String
    let handle: String?
    let school: String
    let standing: String
    let currentMajor: String
    let primaryGoal: String
    let followerCount: Int
    let followingCount: Int
    let commentCount: Int
    let repostCount: Int
}

enum FollowListEntryKind: String {
    case student
    case creator
}

struct FollowListEntry: Identifiable, Equatable {
    let id: String
    let kind: FollowListEntryKind
    let authUserID: String?
    let creatorProfileID: String?
    let displayName: String
    let handle: String?
    let subtitle: String
    let isVerified: Bool
}

struct StudentCommentActivity: Identifiable, Equatable {
    let id: UUID
    let postTitle: String
    let commentBody: String
    let createdAt: Date?
}

struct StudentRepostActivity: Identifiable, Equatable {
    let id: UUID
    let creatorPostID: String
    let postTitle: String
    let postSummary: String
    let creatorName: String
    let creatorHandle: String?
    let createdAt: Date?
}

private extension FollowListEntry {
    init(row: FollowListEntryRow) {
        self.init(
            id: row.creatorProfileID?.uuidString ?? row.authUserID?.uuidString ?? UUID().uuidString,
            kind: row.entryKind == "creator" ? .creator : .student,
            authUserID: row.authUserID?.uuidString,
            creatorProfileID: row.creatorProfileID?.uuidString,
            displayName: row.displayName,
            handle: row.handle,
            subtitle: row.subtitle,
            isVerified: row.isVerified
        )
    }
}

struct PostComment: Identifiable, Hashable {
    let id: UUID
    let creatorPostID: String
    let authorUserID: String
    let authorDisplayName: String
    let authorHandle: String?
    let authorIsCreator: Bool
    let body: String
    let createdAt: Date?
}

struct AdminStatus: Equatable {
    let adminRole: String
    let canModerateReports: Bool
    let canReviewCreators: Bool
    let canPublishPosts: Bool

    var title: String {
        switch adminRole {
        case "super_admin":
            return "Super Admin"
        case "content_admin":
            return "Content Admin"
        default:
            return "Moderator"
        }
    }
}

struct AdminPendingCreatorPost: Identifiable, Equatable {
    let id: UUID
    let creatorProfileID: UUID
    let creatorName: String
    let creatorHandle: String
    let postType: String
    let title: String
    let excerpt: String
    let body: String
    let sourceURL: String?
    let linkedStudyTitle: String?
    let linkedStudyURL: String?
    let moderationNotes: String
    let createdAt: Date?
}

struct AdminContentReport: Identifiable, Equatable {
    let id: UUID
    let creatorPostID: UUID?
    let postCommentID: UUID?
    let reason: String
    let notes: String
    let status: String
    let creatorPostTitle: String?
    let creatorPostBody: String?
    let commentBody: String?
    let reportedAt: Date?
}

struct AdminCreatorAccessRequest: Identifiable, Equatable {
    let id: UUID
    let contactEmail: String
    let requestedHandle: String
    let displayName: String
    let roleTitle: String
    let organization: String
    let applicantType: String
    let applicationBio: String
    let websiteURL: String?
    let credentialSummary: String
    let evidenceLinks: [String]
    let reviewerNotes: String
    let status: String
    let createdAt: Date?
}

enum PostReactionType: String, Codable {
    case like
    case dislike
}

enum ContentReportReason: String, CaseIterable, Codable {
    case spam
    case harassment
    case misinformation
    case inappropriate
    case impersonation
    case other

    var title: String {
        switch self {
        case .spam: return "Spam"
        case .harassment: return "Harassment"
        case .misinformation: return "Misinformation"
        case .inappropriate: return "Inappropriate"
        case .impersonation: return "Impersonation"
        case .other: return "Other"
        }
    }
}

enum CreatorApplicationStatus: String, Codable {
    case submitted
    case inReview = "in_review"
    case approved
    case rejected
    case withdrawn

    var title: String {
        switch self {
        case .submitted:
            return "Submitted"
        case .inReview:
            return "In review"
        case .approved:
            return "Approved"
        case .rejected:
            return "Needs revision"
        case .withdrawn:
            return "Withdrawn"
        }
    }
}

struct CreatorApplicationDraft: Equatable {
    var requestedHandle: String = ""
    var displayName: String = ""
    var roleTitle: String = ""
    var organization: String = ""
    var applicationBio: String = ""
    var websiteURL: String = ""
    var credentialSummary: String = ""
    var evidenceLinksText: String = ""

    var evidenceLinks: [String] {
        evidenceLinksText
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

enum CreatorApplicantType: String, Codable, CaseIterable {
    case publisher
    case educator
    case advisor
    case institution
    case researcher
    case other

    var title: String {
        switch self {
        case .publisher: return "Publisher"
        case .educator: return "Educator"
        case .advisor: return "Advisor"
        case .institution: return "Institution"
        case .researcher: return "Researcher"
        case .other: return "Other"
        }
    }
}

struct CreatorAccessRequestDraft: Equatable {
    var contactEmail: String = ""
    var requestedHandle: String = ""
    var displayName: String = ""
    var roleTitle: String = ""
    var organization: String = ""
    var applicantType: CreatorApplicantType = .publisher
    var websiteURL: String = ""
    var applicationBio: String = ""
    var credentialSummary: String = ""
    var evidenceLinksText: String = ""

    var evidenceLinks: [String] {
        evidenceLinksText
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

struct CreatorApplicationSummary: Equatable {
    let creatorProfileID: UUID?
    let requestedHandle: String
    let displayName: String
    let roleTitle: String
    let organization: String
    let applicationBio: String
    let websiteURL: String
    let credentialSummary: String
    let evidenceLinks: [String]
    let status: CreatorApplicationStatus
    let reviewerNotes: String
    let createdAt: Date?
    let reviewedAt: Date?
    let isVerifiedCreator: Bool
    let canPublish: Bool
    let hasCompletedProfileSetup: Bool
}

struct CreatorProfileDraft: Equatable {
    var displayName: String = ""
    var roleTitle: String = ""
    var organization: String = ""
    var bio: String = ""
    var websiteURL: String = ""
}

struct CreatorPostDraft: Equatable {
    var title: String = ""
    var contentFormat: FeedContentFormat = .post
    var postType: CreatorPostType = .insight
    var excerpt: String = ""
    var body: String = ""
    var sourceURL: String = ""
    var linkedStudyTitle: String = ""
    var linkedStudyURL: String = ""
    var tagsText: String = ""
    var mediaAttachmentsText: String = ""

    var tags: [String] {
        tagsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    var mediaAttachments: [FeedMediaAttachment] {
        mediaAttachmentsText
            .split(whereSeparator: \.isNewline)
            .compactMap { line in
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return nil }

                let components = trimmed.split(separator: "|", maxSplits: 2).map {
                    $0.trimmingCharacters(in: .whitespacesAndNewlines)
                }

                guard components.count >= 2,
                      let mediaType = FeedMediaType(rawValue: components[0].lowercased()) else {
                    return nil
                }

                let url = components[1]
                let thumbnailURL = components.count == 3 ? components[2] : nil
                guard !url.isEmpty else { return nil }

                return FeedMediaAttachment(
                    mediaType: mediaType,
                    url: url,
                    thumbnailURL: thumbnailURL?.isEmpty == false ? thumbnailURL : nil
                )
            }
    }
}

enum CreatorPostType: String, Codable, CaseIterable {
    case insight
    case study
    case explainer
    case update
    case guide
    case other

    var title: String {
        switch self {
        case .insight: return "Insight"
        case .study: return "Study"
        case .explainer: return "Explainer"
        case .update: return "Update"
        case .guide: return "Guide"
        case .other: return "Other"
        }
    }
}

struct CreatorPostSubmissionSummary: Equatable {
    let title: String
    let status: String
    let createdAt: Date?
}

struct CreatorAccessRequestSubmissionSummary: Equatable {
    let contactEmail: String
    let status: String
    let createdAt: Date?
}

@MainActor
protocol LookupServicing {
    func fetchCatalog() async throws -> LookupCatalog
    func fetchSchoolMajorCatalog(forSchool schoolName: String) async throws -> SchoolMajorLookupResult
    func fetchMajors(forSchool schoolName: String) async throws -> [String]
    func fetchPaths(forSchool schoolName: String) async throws -> [AcademicPathOption]
}

@MainActor
protocol ContentServicing {
    func fetchDashboardContent() async throws -> DashboardContentPayload
    func fetchFeedPage(limit: Int, publishedBefore: Date?) async throws -> FeedPageResult
    func fetchFeedRefresh(limit: Int, publishedAfter: Date?) async throws -> FeedPageResult
    func fetchInteractionState() async throws -> ContentInteractionState
    func fetchComments(for creatorPostID: UUID, offset: Int, limit: Int) async throws -> [PostComment]
    func fetchPublicStudentProfile(authUserID: UUID) async throws -> PublicStudentProfile?
    func fetchFollowingList(for authUserID: UUID, offset: Int, limit: Int) async throws -> [FollowListEntry]
    func fetchStudentFollowers(for authUserID: UUID, offset: Int, limit: Int) async throws -> [FollowListEntry]
    func fetchCreatorFollowers(for creatorProfileID: UUID, offset: Int, limit: Int) async throws -> [FollowListEntry]
    func fetchStudentCommentActivity(for authUserID: UUID, offset: Int, limit: Int) async throws -> [StudentCommentActivity]
    func fetchStudentRepostActivity(for authUserID: UUID, offset: Int, limit: Int) async throws -> [StudentRepostActivity]
    func fetchAdminStatus() async throws -> AdminStatus?
    func fetchPendingCreatorPosts() async throws -> [AdminPendingCreatorPost]
    func fetchContentReports() async throws -> [AdminContentReport]
    func fetchCreatorAccessRequests() async throws -> [AdminCreatorAccessRequest]
    func fetchCreatorApplication(for authUserID: UUID) async throws -> CreatorApplicationSummary?
    func submitCreatorApplication(_ application: CreatorApplicationDraft, for authUserID: UUID) async throws -> CreatorApplicationSummary
    func submitCreatorPost(_ draft: CreatorPostDraft, creatorProfileID: UUID) async throws -> CreatorPostSubmissionSummary
    func submitComment(body: String, creatorPostID: UUID, creatorProfileID: UUID?) async throws -> PostComment
    func submitReport(reason: ContentReportReason, notes: String, creatorPostID: UUID?, postCommentID: UUID?) async throws
    func setReaction(_ reaction: PostReactionType?, creatorPostID: UUID) async throws
    func setRepost(creatorPostID: UUID, shouldRepost: Bool) async throws
    func reviewCreatorPost(postID: UUID, action: String, moderationNotes: String) async throws
    func reviewContentReport(reportID: UUID, action: String) async throws
    func reviewCreatorAccessRequest(requestID: UUID, action: String, reviewerNotes: String) async throws
    func submitCreatorAccessRequest(_ draft: CreatorAccessRequestDraft) async throws -> CreatorAccessRequestSubmissionSummary
    func claimApprovedCreatorAccess(contactEmail: String) async throws
    func updateCreatorProfile(_ draft: CreatorProfileDraft, creatorProfileID: UUID) async throws -> CreatorApplicationSummary
    func setCreatorFollow(creatorProfileID: UUID, shouldFollow: Bool) async throws
    func setStudentFollow(targetUserID: UUID, shouldFollow: Bool) async throws
    func setSavedContent(contentType: FeedContentType, targetID: UUID, shouldSave: Bool) async throws
    func setBlockedContent(contentType: FeedContentType, targetID: UUID, shouldBlock: Bool) async throws
    func setBlockedCreator(creatorProfileID: UUID, shouldBlock: Bool) async throws
    func logContentInteraction(
        type: ContentInteractionType,
        contentType: FeedContentType,
        targetID: UUID,
        creatorProfileID: UUID?,
        tags: [String]
    ) async throws
}

@MainActor
final class SupabaseLookupService: LookupServicing {
    private let client: SupabaseClient

    init(client: SupabaseClient) {
        self.client = client
    }

    func fetchCatalog() async throws -> LookupCatalog {
        let schoolResponse: PostgrestResponse<[InstitutionRow]> = try await client
            .from("institutions")
            .select("name")
            .order("name", ascending: true)
            .execute()

        let majorResponse: PostgrestResponse<[ProgramRow]> = try await client
            .from("program_taxonomy")
            .select("name")
            .order("name", ascending: true)
            .execute()

        let schools = schoolResponse.value.map(\.name)
        let majors = majorResponse.value.map(\.name)

        return LookupCatalog(
            schools: schools.isEmpty ? OnboardingOptions.schools : schools,
            defaultMajors: majors.isEmpty ? OnboardingOptions.majors : majors
        )
    }

    func fetchMajors(forSchool schoolName: String) async throws -> [String] {
        try await fetchSchoolMajorCatalog(forSchool: schoolName).majors
    }

    func fetchSchoolMajorCatalog(forSchool schoolName: String) async throws -> SchoolMajorLookupResult {
        let officialMajors = try await fetchOfficialMajors(forSchool: schoolName)
        if !officialMajors.isEmpty {
            return SchoolMajorLookupResult(
                majors: officialMajors,
                source: .officialOverride
            )
        }

        return SchoolMajorLookupResult(
            majors: formattedProgramNames(from: try await fetchInstitutionPrograms(forSchool: schoolName)),
            source: .schoolSpecificPrograms
        )
    }

    func fetchPaths(forSchool schoolName: String) async throws -> [AcademicPathOption] {
        let normalizedSchoolName = schoolName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedSchoolName.isEmpty else {
            return []
        }

        let secondaryPathResponse: PostgrestResponse<[InstitutionSecondaryPathRow]> = try await client
            .from("institution_secondary_paths")
            .select("path_label,path_type,source")
            .eq("institution_name", value: normalizedSchoolName)
            .order("path_type", ascending: true)
            .order("path_label", ascending: true)
            .execute()

        if !secondaryPathResponse.value.isEmpty {
            return secondaryPathResponse.value.map {
                AcademicPathOption(
                    label: $0.pathLabel,
                    type: AcademicPathType(rawValue: $0.pathType) ?? .other,
                    source: $0.source
                )
            }
        }

        return formattedPathSuggestions(from: try await fetchInstitutionPrograms(forSchool: schoolName))
    }

    private func fetchInstitutionPrograms(forSchool schoolName: String) async throws -> [InstitutionProgramRow] {
        let normalizedSchoolName = schoolName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedSchoolName.isEmpty else {
            return []
        }

        let response: PostgrestResponse<[InstitutionProgramRow]> = try await client
            .from("institution_programs")
            .select("program_name,credential_level,credential_title")
            .eq("institution_name", value: normalizedSchoolName)
            .order("program_name", ascending: true)
            .order("credential_level", ascending: true)
            .execute()

        return response.value
    }

    private func fetchOfficialMajors(forSchool schoolName: String) async throws -> [String] {
        let normalizedSchoolName = schoolName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedSchoolName.isEmpty else {
            return []
        }

        let response: PostgrestResponse<[OfficialMajorRow]> = try await client
            .from("official_institution_majors")
            .select("major_name")
            .eq("institution_name", value: normalizedSchoolName)
            .order("major_name", ascending: true)
            .execute()

        return response.value.map(\.majorName)
    }

    private func formattedProgramNames(from rows: [InstitutionProgramRow]) -> [String] {
        let groupedCounts = Dictionary(
            grouping: rows,
            by: { $0.programName.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current) }
        )
        var seen = Set<String>()
        var ordered: [String] = []

        for row in rows {
            let normalizedProgramName = row.programName.folding(
                options: [.caseInsensitive, .diacriticInsensitive],
                locale: .current
            )
            let hasMultipleCredentials = (groupedCounts[normalizedProgramName]?.count ?? 0) > 1
            let value = hasMultipleCredentials
                ? "\(row.programName) (\(row.credentialTitle))"
                : row.programName
            let normalizedValue = value.folding(
                options: [.caseInsensitive, .diacriticInsensitive],
                locale: .current
            )

            if seen.insert(normalizedValue).inserted {
                ordered.append(value)
            }
        }

        return ordered
    }

    private func formattedPathSuggestions(from rows: [InstitutionProgramRow]) -> [AcademicPathOption] {
        var seen = Set<String>()
        var ordered: [AcademicPathOption] = []

        for row in rows {
            let option = pathOption(for: row)
            let normalizedValue = "\(option.type.rawValue)::\(option.label)".folding(
                options: [.caseInsensitive, .diacriticInsensitive],
                locale: .current
            )

            if seen.insert(normalizedValue).inserted {
                ordered.append(option)
            }
        }

        return ordered
    }

    private func pathOption(for row: InstitutionProgramRow) -> AcademicPathOption {
        let credentialTitle = row.credentialTitle.lowercased()

        if credentialTitle.contains("certificate") || credentialTitle.contains("diploma") {
            return AcademicPathOption(
                label: "Certificate in \(row.programName)",
                type: .certificate,
                source: "derived-from-institution-programs"
            )
        }

        if credentialTitle.contains("associate") || credentialTitle.contains("bachelor") {
            return AcademicPathOption(
                label: "Alternative major in \(row.programName)",
                type: .major,
                source: "derived-from-institution-programs"
            )
        }

        if credentialTitle.contains("master") || credentialTitle.contains("doctoral") || credentialTitle.contains("professional") {
            return AcademicPathOption(
                label: "Graduate path in \(row.programName)",
                type: .graduate,
                source: "derived-from-institution-programs"
            )
        }

        return AcademicPathOption(
            label: "\(row.programName) (\(row.credentialTitle))",
            type: .other,
            source: "derived-from-institution-programs"
        )
    }
}

@MainActor
final class DemoLookupService: LookupServicing {
    func fetchCatalog() async throws -> LookupCatalog {
        LookupCatalog(
            schools: OnboardingOptions.schools,
            defaultMajors: OnboardingOptions.majors
        )
    }

    func fetchSchoolMajorCatalog(forSchool schoolName: String) async throws -> SchoolMajorLookupResult {
        SchoolMajorLookupResult(
            majors: OnboardingOptions.majors,
            source: .generalFallback
        )
    }

    func fetchMajors(forSchool schoolName: String) async throws -> [String] {
        OnboardingOptions.majors
    }

    func fetchPaths(forSchool schoolName: String) async throws -> [AcademicPathOption] {
        OnboardingOptions.pathOptions
    }
}

@MainActor
final class SupabaseContentService: ContentServicing {
    private let client: SupabaseClient
    private enum FeedWindowDirection {
        case older
        case newer
    }

    init(client: SupabaseClient) {
        self.client = client
    }

    func fetchDashboardContent() async throws -> DashboardContentPayload {
        let page = try await fetchFeedPage(limit: 48, publishedBefore: nil)
        return DashboardContentPayload(creators: page.creators, posts: page.posts)
    }

    func fetchFeedPage(limit: Int, publishedBefore: Date?) async throws -> FeedPageResult {
        try await fetchFeedWindow(limit: limit, comparisonDate: publishedBefore, direction: .older)
    }

    func fetchFeedRefresh(limit: Int, publishedAfter: Date?) async throws -> FeedPageResult {
        try await fetchFeedWindow(limit: limit, comparisonDate: publishedAfter, direction: .newer)
    }

    private func fetchFeedWindow(
        limit: Int,
        comparisonDate: Date?,
        direction: FeedWindowDirection
    ) async throws -> FeedPageResult {
        let creatorSelect = "id,auth_user_id,handle,display_name,role_title,organization,bio,creator_type,is_verified,can_publish,topic_summary"
        let creatorPostSelect = "id,creator_profile_id,post_type,content_format,title,excerpt,body,cover_image_url,source_url,linked_study_url,linked_study_title,published_at"
        let marketSelect = "id,update_type,source_name,source_url,title,summary,pathivon_takeaway,image_url,published_at"

        async let creatorsTask: PostgrestResponse<[CreatorProfileRow]> = client
            .from("creator_profiles")
            .select(creatorSelect)
            .eq("is_verified", value: true)
            .eq("can_publish", value: true)
            .order("display_name", ascending: true)
            .execute()

        let creatorPostsResponse: PostgrestResponse<[CreatorPostRow]>
        let marketUpdatesResponse: PostgrestResponse<[MarketUpdateRow]>

        switch direction {
        case .older:
            let creatorPostsQueryBase = client
                .from("creator_posts")
                .select(creatorPostSelect)
                .eq("publication_status", value: "published")
            let marketUpdatesQueryBase = client
                .from("market_updates")
                .select(marketSelect)
                .eq("is_active", value: true)

            let creatorPostsFilteredQuery = if let comparisonDate {
                creatorPostsQueryBase.lt("published_at", value: iso8601Timestamp(comparisonDate))
            } else {
                creatorPostsQueryBase
            }

            let marketUpdatesFilteredQuery = if let comparisonDate {
                marketUpdatesQueryBase.lt("published_at", value: iso8601Timestamp(comparisonDate))
            } else {
                marketUpdatesQueryBase
            }

            let creatorPostsQuery = creatorPostsFilteredQuery
                .order("published_at", ascending: false)
                .limit(limit)

            let marketUpdatesQuery = marketUpdatesFilteredQuery
                .order("published_at", ascending: false)
                .limit(limit)

            async let creatorTask: PostgrestResponse<[CreatorPostRow]> = creatorPostsQuery.execute()
            async let marketTask: PostgrestResponse<[MarketUpdateRow]> = marketUpdatesQuery.execute()
            creatorPostsResponse = try await creatorTask
            marketUpdatesResponse = try await marketTask
        case .newer:
            guard let comparisonDate else {
                return FeedPageResult(creators: [], posts: [], hasMore: false)
            }

            let iso = iso8601Timestamp(comparisonDate)
            async let creatorTask: PostgrestResponse<[CreatorPostRow]> = client
                .from("creator_posts")
                .select(creatorPostSelect)
                .eq("publication_status", value: "published")
                .gt("published_at", value: iso)
                .order("published_at", ascending: false)
                .limit(limit)
                .execute()

            async let marketTask: PostgrestResponse<[MarketUpdateRow]> = client
                .from("market_updates")
                .select(marketSelect)
                .eq("is_active", value: true)
                .gt("published_at", value: iso)
                .order("published_at", ascending: false)
                .limit(limit)
                .execute()

            creatorPostsResponse = try await creatorTask
            marketUpdatesResponse = try await marketTask
        }

        let creatorPostIDs = creatorPostsResponse.value.map(\.id)
        let marketUpdateIDs = marketUpdatesResponse.value.map(\.id)
        let postModerationByID = await fetchPostModeration(for: creatorPostIDs)

        let creatorsResponse = try await creatorsTask
        let creatorPostTags: [CreatorPostTagRow]
        if creatorPostIDs.isEmpty {
            creatorPostTags = []
        } else {
            let response: PostgrestResponse<[CreatorPostTagRow]> = try await client
                .from("creator_post_tags")
                .select("creator_post_id,tag_type,tag_value")
                .in("creator_post_id", values: creatorPostIDs.map(\.uuidString))
                .execute()
            creatorPostTags = response.value
        }

        let creatorPostMedia: [CreatorPostMediaRow]
        if creatorPostIDs.isEmpty {
            creatorPostMedia = []
        } else {
            let response: PostgrestResponse<[CreatorPostMediaRow]> = try await client
                .from("creator_post_media")
                .select("id,creator_post_id,media_type,url,thumbnail_url,width,height,duration_seconds,sort_order")
                .in("creator_post_id", values: creatorPostIDs.map(\.uuidString))
                .order("sort_order", ascending: true)
                .execute()
            creatorPostMedia = response.value
        }

        let marketUpdateTags: [MarketUpdateTagRow]
        if marketUpdateIDs.isEmpty {
            marketUpdateTags = []
        } else {
            let response: PostgrestResponse<[MarketUpdateTagRow]> = try await client
                .from("market_update_tags")
                .select("market_update_id,tag_type,tag_value")
                .in("market_update_id", values: marketUpdateIDs.map(\.uuidString))
                .execute()
            marketUpdateTags = response.value
        }

        let creatorTagsByPostID = Dictionary(grouping: creatorPostTags, by: \.creatorPostID)
        let creatorMediaByPostID = Dictionary(grouping: creatorPostMedia, by: \.creatorPostID)
        let marketTagsByUpdateID = Dictionary(grouping: marketUpdateTags, by: \.marketUpdateID)

        let creators = creatorsResponse.value.map { row in
            DashboardCreatorProfile(
                id: row.id.uuidString,
                authUserID: row.authUserID?.uuidString,
                handle: row.handle,
                displayName: row.displayName,
                roleTitle: row.roleTitle,
                organization: row.organization,
                summary: row.topicSummary?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                    ? row.topicSummary ?? row.bio
                    : row.bio,
                topicTags: inferredCreatorTags(from: row),
                isVerified: row.isVerified
            )
        }

        let creatorPosts = creatorPostsResponse.value.map { row in
            let tags = (creatorTagsByPostID[row.id] ?? []).map(\.tagValue)
            let media = (creatorMediaByPostID[row.id] ?? []).map(\.attachment)
            let normalizedExcerpt = row.excerpt.trimmingCharacters(in: .whitespacesAndNewlines)
            let normalizedBody = row.body.trimmingCharacters(in: .whitespacesAndNewlines)
            return DashboardContentPost(
                id: row.id.uuidString,
                kind: row.postType == "update" || row.postType == "guide" ? .pathivonBrief : .educatorNote,
                title: row.title,
                summary: !normalizedExcerpt.isEmpty ? normalizedExcerpt : normalizedBody,
                body: normalizedBody.isEmpty ? normalizedExcerpt : normalizedBody,
                sourceLabel: creatorName(for: row.creatorProfileID, creators: creators) ?? "Trusted voice",
                timestampLabel: relativeTimestampLabel(for: row.publishedAt),
                topicLabel: displayTopicLabel(firstTopicLabel(from: creatorTagsByPostID[row.id] ?? [])) ?? "Voices",
                tags: tags,
                hashtags: tags,
                creatorID: row.creatorProfileID.uuidString,
                publishedAt: row.publishedAt,
                contentFormat: row.contentFormat,
                mediaAttachments: creatorPostMediaAttachments(
                    mediaRows: creatorMediaByPostID[row.id] ?? [],
                    coverImageURL: row.coverImageURL
                ),
                sourceURL: row.sourceURL,
                creatorPostType: CreatorPostType(rawValue: row.postType),
                moderationPolicy: postModerationByID[row.id] ?? .unrestricted
            )
        }

        let marketPosts = marketUpdatesResponse.value.map { row in
            let tags = (marketTagsByUpdateID[row.id] ?? []).map(\.tagValue)
            let summary = !row.pathivonTakeaway.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? row.pathivonTakeaway : row.summary
            return DashboardContentPost(
                id: row.id.uuidString,
                kind: .marketUpdate,
                title: row.title,
                summary: summary,
                body: row.summary,
                sourceLabel: row.sourceName,
                timestampLabel: relativeTimestampLabel(for: row.publishedAt),
                topicLabel: displayTopicLabel(firstTopicLabel(from: marketTagsByUpdateID[row.id] ?? [])) ?? "Job Market",
                tags: tags,
                hashtags: tags,
                creatorID: nil,
                publishedAt: row.publishedAt,
                contentFormat: .article,
                mediaAttachments: marketUpdateMediaAttachments(from: row),
                sourceURL: row.sourceURL,
                creatorPostType: nil
            )
        }

        let posts = (marketPosts + creatorPosts).sorted {
            ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast)
        }

        let hasMore: Bool
        switch direction {
        case .older:
            hasMore = creatorPostsResponse.value.count == limit || marketUpdatesResponse.value.count == limit
        case .newer:
            hasMore = false
        }

        return FeedPageResult(
            creators: creators,
            posts: posts,
            hasMore: hasMore
        )
    }

    /// Kept separate from the base feed query so pre-migration builds continue
    /// to load content. Missing columns yield unrestricted legacy behavior.
    private func fetchPostModeration(for postIDs: [UUID]) async -> [UUID: PostModerationPolicy] {
        guard !postIDs.isEmpty else { return [:] }
        do {
            let response: PostgrestResponse<[CreatorPostModerationRow]> = try await client
                .from("creator_posts")
                .select("id,ops_moderation_state,ops_distribution_level,ops_audience_level")
                .in("id", values: postIDs.map(\.uuidString))
                .execute()
            return Dictionary(uniqueKeysWithValues: response.value.map { row in
                (row.id, PostModerationPolicy(
                    state: row.moderationState,
                    distributionLevel: row.distributionLevel,
                    audienceLevel: row.audienceLevel
                ))
            })
        } catch {
            return [:]
        }
    }

    func fetchInteractionState() async throws -> ContentInteractionState {
        let followResponse: PostgrestResponse<[UserCreatorFollowRow]> = try await client
            .from("user_creator_follows")
            .select("auth_user_id,creator_profile_id")
            .execute()

        let studentFollowResponse: PostgrestResponse<[UserStudentFollowRow]> = try await client
            .from("user_student_follows")
            .select("auth_user_id,target_user_id")
            .execute()

        let saveResponse: PostgrestResponse<[UserSavedContentRow]> = try await client
            .from("user_saved_content")
            .select("auth_user_id,content_type,market_update_id,creator_post_id")
            .execute()

        let commentResponse: PostgrestResponse<[PostCommentCountRow]> = try await client
            .from("post_comments")
            .select("creator_post_id,status")
            .eq("status", value: "active")
            .execute()

        let reactionResponse: PostgrestResponse<[PostReactionRow]> = try await client
            .from("post_reactions")
            .select("auth_user_id,creator_post_id,reaction_type")
            .execute()

        let repostResponse: PostgrestResponse<[PostRepostRow]> = try await client
            .from("post_reposts")
            .select("auth_user_id,creator_post_id")
            .execute()

        let blockedContentResponse: PostgrestResponse<[BlockedContentRow]> = try await client
            .from("user_blocked_content")
            .select("auth_user_id,content_type,market_update_id,creator_post_id")
            .execute()

        let blockedCreatorResponse: PostgrestResponse<[BlockedCreatorRow]> = try await client
            .from("user_blocked_creators")
            .select("auth_user_id,creator_profile_id")
            .execute()

        let interactionResponse: PostgrestResponse<[UserContentInteractionRow]> = try await client
            .from("user_content_interactions")
            .select("id,auth_user_id,content_type,market_update_id,creator_post_id,creator_profile_id,interaction_type,tag_snapshot,created_at")
            .order("created_at", ascending: false)
            .limit(300)
            .execute()

        let currentUserID = try? await client.auth.session.user.id
        let currentUserIDString = currentUserID?.uuidString.lowercased()

        var followedCreatorIDs = Set<String>()
        var followedStudentIDs = Set<String>()
        var followerCountsByCreatorID: [String: Int] = [:]
        var followerCountsByStudentID: [String: Int] = [:]
        var followingCountsByUserID: [String: Int] = [:]

        for follow in followResponse.value {
            let creatorID = follow.creatorProfileID.uuidString
            followerCountsByCreatorID[creatorID, default: 0] += 1
            followingCountsByUserID[follow.authUserID.uuidString, default: 0] += 1

            if follow.authUserID.uuidString.lowercased() == currentUserIDString {
                followedCreatorIDs.insert(creatorID)
            }
        }

        for follow in studentFollowResponse.value {
            let targetID = follow.targetUserID.uuidString
            followerCountsByStudentID[targetID, default: 0] += 1
            followingCountsByUserID[follow.authUserID.uuidString, default: 0] += 1

            if follow.authUserID.uuidString.lowercased() == currentUserIDString {
                followedStudentIDs.insert(targetID)
            }
        }

        var savedMarketUpdateIDs = Set<String>()
        var savedCreatorPostIDs = Set<String>()
        var blockedPostIDs = Set<String>()
        var blockedCreatorIDs = Set<String>()

        for savedItem in saveResponse.value where savedItem.authUserID.uuidString.lowercased() == currentUserIDString {
            switch savedItem.contentType {
            case .marketUpdate:
                if let marketUpdateID = savedItem.marketUpdateID {
                    savedMarketUpdateIDs.insert(marketUpdateID.uuidString)
                }
            case .creatorPost:
                if let creatorPostID = savedItem.creatorPostID {
                    savedCreatorPostIDs.insert(creatorPostID.uuidString)
                }
            }
        }

        for blockedItem in blockedContentResponse.value where blockedItem.authUserID.uuidString.lowercased() == currentUserIDString {
            switch blockedItem.contentType {
            case .marketUpdate:
                if let marketUpdateID = blockedItem.marketUpdateID {
                    blockedPostIDs.insert(marketUpdateID.uuidString)
                }
            case .creatorPost:
                if let creatorPostID = blockedItem.creatorPostID {
                    blockedPostIDs.insert(creatorPostID.uuidString)
                }
            }
        }

        for blockedCreator in blockedCreatorResponse.value where blockedCreator.authUserID.uuidString.lowercased() == currentUserIDString {
            blockedCreatorIDs.insert(blockedCreator.creatorProfileID.uuidString)
        }

        var commentCountsByPostID: [String: Int] = [:]
        for comment in commentResponse.value {
            commentCountsByPostID[comment.creatorPostID.uuidString, default: 0] += 1
        }

        var likeCountsByPostID: [String: Int] = [:]
        var dislikeCountsByPostID: [String: Int] = [:]
        var currentUserReactionsByPostID: [String: PostReactionType] = [:]

        for reaction in reactionResponse.value {
            let postID = reaction.creatorPostID.uuidString
            if reaction.reactionType == .like {
                likeCountsByPostID[postID, default: 0] += 1
            } else {
                dislikeCountsByPostID[postID, default: 0] += 1
            }

            if reaction.authUserID.uuidString.lowercased() == currentUserIDString {
                currentUserReactionsByPostID[postID] = reaction.reactionType
            }
        }

        var repostCountsByPostID: [String: Int] = [:]
        var currentUserRepostedPostIDs = Set<String>()
        for repost in repostResponse.value {
            let postID = repost.creatorPostID.uuidString
            repostCountsByPostID[postID, default: 0] += 1

            if repost.authUserID.uuidString.lowercased() == currentUserIDString {
                currentUserRepostedPostIDs.insert(postID)
            }
        }

        let interactions: [UserContentInteraction] = interactionResponse.value.compactMap { (row: UserContentInteractionRow) -> UserContentInteraction? in
            guard row.authUserID.uuidString.lowercased() == currentUserIDString else {
                return nil
            }

            let contentID: String?
            switch row.contentType {
            case .marketUpdate:
                contentID = row.marketUpdateID?.uuidString
            case .creatorPost:
                contentID = row.creatorPostID?.uuidString
            }

            guard let contentID else { return nil }

            return UserContentInteraction(
                id: row.id,
                authUserID: row.authUserID.uuidString,
                contentID: contentID,
                contentType: row.contentType,
                creatorID: row.creatorProfileID?.uuidString,
                interactionType: row.interactionType,
                tags: row.tagSnapshot,
                recordedAt: row.createdAt
            )
        }

        return ContentInteractionState(
            followedCreatorIDs: followedCreatorIDs,
            followedStudentIDs: followedStudentIDs,
            savedMarketUpdateIDs: savedMarketUpdateIDs,
            savedCreatorPostIDs: savedCreatorPostIDs,
            blockedCreatorIDs: blockedCreatorIDs,
            blockedPostIDs: blockedPostIDs,
            followerCountsByCreatorID: followerCountsByCreatorID,
            followerCountsByStudentID: followerCountsByStudentID,
            followingCountsByUserID: followingCountsByUserID,
            commentCountsByPostID: commentCountsByPostID,
            likeCountsByPostID: likeCountsByPostID,
            dislikeCountsByPostID: dislikeCountsByPostID,
            currentUserReactionsByPostID: currentUserReactionsByPostID,
            repostCountsByPostID: repostCountsByPostID,
            currentUserRepostedPostIDs: currentUserRepostedPostIDs,
            interactions: interactions
        )
    }

    func fetchComments(for creatorPostID: UUID, offset: Int, limit: Int) async throws -> [PostComment] {
        let response: PostgrestResponse<[PostCommentRow]> = try await client
            .from("post_comments")
            .select("id,creator_post_id,auth_user_id,creator_profile_id,body,status,created_at")
            .eq("creator_post_id", value: creatorPostID.uuidString)
            .eq("status", value: "active")
            .order("created_at", ascending: true)
            .range(from: offset, to: offset + limit - 1)
            .execute()

        // Author lookups scoped to just this page's commenters — previously
        // both profile tables were downloaded whole per fetch.
        let creatorProfileIDs = Set(response.value.compactMap(\.creatorProfileID))
        var creatorsByID: [UUID: CommentCreatorProfileRow] = [:]
        if !creatorProfileIDs.isEmpty {
            let creatorProfilesResponse: PostgrestResponse<[CommentCreatorProfileRow]> = try await client
                .from("creator_profiles")
                .select("id,display_name,handle")
                .in("id", values: creatorProfileIDs.map(\.uuidString))
                .execute()
            creatorsByID = Dictionary(uniqueKeysWithValues: creatorProfilesResponse.value.map { ($0.id, $0) })
        }

        let commenterUserIDs = Set(response.value.map(\.authUserID))
        var usersByID: [UUID: CommentUserProfileRow] = [:]
        if !commenterUserIDs.isEmpty {
            let userProfilesResponse: PostgrestResponse<[CommentUserProfileRow]> = try await client
                .from("user_profiles")
                .select("auth_user_id,username,preferred_name,first_name,last_name")
                .in("auth_user_id", values: commenterUserIDs.map(\.uuidString))
                .execute()
            usersByID = Dictionary(uniqueKeysWithValues: userProfilesResponse.value.map { ($0.authUserID, $0) })
        }

        return response.value.map { row in
            if let creatorProfileID = row.creatorProfileID,
               let creatorProfile = creatorsByID[creatorProfileID] {
                return PostComment(
                    id: row.id,
                    creatorPostID: row.creatorPostID.uuidString,
                    authorUserID: row.authUserID.uuidString,
                    authorDisplayName: creatorProfile.displayName,
                    authorHandle: creatorProfile.handle,
                    authorIsCreator: true,
                    body: row.body,
                    createdAt: row.createdAt
                )
            }

            let userProfile = usersByID[row.authUserID]
            let preferredName = userProfile?.preferredName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let firstName = userProfile?.firstName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let fallbackName = [userProfile?.firstName ?? "", userProfile?.lastName ?? ""]
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")

            let displayName = !preferredName.isEmpty
                ? preferredName
                : (!firstName.isEmpty ? firstName : (!fallbackName.isEmpty ? fallbackName : "Student"))

            return PostComment(
                id: row.id,
                creatorPostID: row.creatorPostID.uuidString,
                authorUserID: row.authUserID.uuidString,
                authorDisplayName: displayName,
                authorHandle: userProfile?.username,
                authorIsCreator: false,
                body: row.body,
                createdAt: row.createdAt
            )
        }
    }

    func fetchPublicStudentProfile(authUserID: UUID) async throws -> PublicStudentProfile? {
        let response: PostgrestResponse<[PublicStudentProfileRow]> = try await client
            .rpc("get_public_student_profile", params: PublicStudentProfileParams(targetAuthUserID: authUserID))
            .execute()

        guard let row = response.value.first else { return nil }
        return PublicStudentProfile(
            id: row.authUserID,
            displayName: row.displayName,
            handle: row.handle?.isEmpty == true ? nil : row.handle,
            school: row.school,
            standing: row.standing,
            currentMajor: row.currentMajor,
            primaryGoal: row.primaryGoal,
            followerCount: row.followerCount,
            followingCount: row.followingCount,
            commentCount: row.commentCount,
            repostCount: row.repostCount
        )
    }

    func fetchFollowingList(for authUserID: UUID, offset: Int, limit: Int) async throws -> [FollowListEntry] {
        let response: PostgrestResponse<[FollowListEntryRow]> = try await client
            .rpc("list_public_following", params: PublicStudentProfileParams(targetAuthUserID: authUserID))
            .range(from: offset, to: offset + limit - 1)
            .execute()
        return response.value.map(FollowListEntry.init(row:))
    }

    func fetchStudentFollowers(for authUserID: UUID, offset: Int, limit: Int) async throws -> [FollowListEntry] {
        let response: PostgrestResponse<[FollowListEntryRow]> = try await client
            .rpc("list_public_student_followers", params: PublicStudentProfileParams(targetAuthUserID: authUserID))
            .range(from: offset, to: offset + limit - 1)
            .execute()
        return response.value.map(FollowListEntry.init(row:))
    }

    func fetchCreatorFollowers(for creatorProfileID: UUID, offset: Int, limit: Int) async throws -> [FollowListEntry] {
        let response: PostgrestResponse<[FollowListEntryRow]> = try await client
            .rpc("list_public_creator_followers", params: CreatorFollowersParams(targetCreatorProfileID: creatorProfileID))
            .range(from: offset, to: offset + limit - 1)
            .execute()
        return response.value.map(FollowListEntry.init(row:))
    }

    func fetchStudentCommentActivity(for authUserID: UUID, offset: Int, limit: Int) async throws -> [StudentCommentActivity] {
        let commentsResponse: PostgrestResponse<[StudentCommentActivityRow]> = try await client
            .from("post_comments")
            .select("id,creator_post_id,body,created_at")
            .eq("auth_user_id", value: authUserID.uuidString)
            .eq("status", value: "active")
            .order("created_at", ascending: false)
            .range(from: offset, to: offset + limit - 1)
            .execute()

        let postIDs = Array(Set(commentsResponse.value.map(\.creatorPostID)))
        guard !postIDs.isEmpty else { return [] }
        let postsResponse: PostgrestResponse<[CommentActivityPostRow]> = try await client
            .from("creator_posts")
            .select("id,title")
            .in("id", values: postIDs.map(\.uuidString))
            .execute()

        let titlesByID = Dictionary(uniqueKeysWithValues: postsResponse.value.map { ($0.id, $0.title) })

        return commentsResponse.value.map { row in
            StudentCommentActivity(
                id: row.id,
                postTitle: titlesByID[row.creatorPostID] ?? "Trusted voice post",
                commentBody: row.body,
                createdAt: row.createdAt
            )
        }
    }

    func fetchStudentRepostActivity(for authUserID: UUID, offset: Int, limit: Int) async throws -> [StudentRepostActivity] {
        let repostsResponse: PostgrestResponse<[StudentRepostRow]> = try await client
            .from("post_reposts")
            .select("id,creator_post_id,created_at")
            .eq("auth_user_id", value: authUserID.uuidString)
            .order("created_at", ascending: false)
            .range(from: offset, to: offset + limit - 1)
            .execute()

        let postIDs = Array(Set(repostsResponse.value.map(\.creatorPostID)))
        guard !postIDs.isEmpty else { return [] }
        let postsResponse: PostgrestResponse<[StudentRepostPostRow]> = try await client
            .from("creator_posts")
            .select("id,creator_profile_id,title,excerpt,body")
            .in("id", values: postIDs.map(\.uuidString))
            .execute()

        let creatorIDs = Array(Set(postsResponse.value.map(\.creatorProfileID)))
        let creatorsResponse: PostgrestResponse<[CommentCreatorProfileRow]> = try await client
            .from("creator_profiles")
            .select("id,display_name,handle")
            .in("id", values: creatorIDs.map(\.uuidString))
            .execute()

        let postsByID = Dictionary(uniqueKeysWithValues: postsResponse.value.map { ($0.id, $0) })
        let creatorsByID = Dictionary(uniqueKeysWithValues: creatorsResponse.value.map { ($0.id, $0) })

        return repostsResponse.value.compactMap { row in
            guard let post = postsByID[row.creatorPostID] else { return nil }
            let creator = creatorsByID[post.creatorProfileID]
            return StudentRepostActivity(
                id: row.id,
                creatorPostID: row.creatorPostID.uuidString,
                postTitle: post.title,
                postSummary: !post.excerpt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? post.excerpt : post.body,
                creatorName: creator?.displayName ?? "Trusted voice",
                creatorHandle: creator?.handle,
                createdAt: row.createdAt
            )
        }
    }

    func fetchAdminStatus() async throws -> AdminStatus? {
        let currentUserID = try await client.auth.session.user.id
        let response: PostgrestResponse<[AdminUserRow]> = try await client
            .from("admin_users")
            .select("auth_user_id,admin_role,can_moderate_reports,can_review_creators,can_publish_posts")
            .eq("auth_user_id", value: currentUserID.uuidString)
            .limit(1)
            .execute()

        guard let row = response.value.first else {
            return nil
        }

        return AdminStatus(
            adminRole: row.adminRole,
            canModerateReports: row.canModerateReports,
            canReviewCreators: row.canReviewCreators,
            canPublishPosts: row.canPublishPosts
        )
    }

    func fetchPendingCreatorPosts() async throws -> [AdminPendingCreatorPost] {
        let postsResponse: PostgrestResponse<[AdminCreatorPostRow]> = try await client
            .from("creator_posts")
            .select("id,creator_profile_id,post_type,title,excerpt,body,source_url,linked_study_title,linked_study_url,moderation_notes,created_at")
            .eq("publication_status", value: "pending_review")
            .order("created_at", ascending: true)
            .execute()

        let creatorsResponse: PostgrestResponse<[CommentCreatorProfileRow]> = try await client
            .from("creator_profiles")
            .select("id,display_name,handle")
            .execute()

        let creatorsByID = Dictionary(uniqueKeysWithValues: creatorsResponse.value.map { ($0.id, $0) })

        return postsResponse.value.map { row in
            let creator = creatorsByID[row.creatorProfileID]
            return AdminPendingCreatorPost(
                id: row.id,
                creatorProfileID: row.creatorProfileID,
                creatorName: creator?.displayName ?? "Unknown creator",
                creatorHandle: creator?.handle ?? "unknown",
                postType: row.postType,
                title: row.title,
                excerpt: row.excerpt,
                body: row.body,
                sourceURL: row.sourceURL,
                linkedStudyTitle: row.linkedStudyTitle,
                linkedStudyURL: row.linkedStudyURL,
                moderationNotes: row.moderationNotes,
                createdAt: row.createdAt
            )
        }
    }

    func fetchContentReports() async throws -> [AdminContentReport] {
        let reportsResponse: PostgrestResponse<[ContentReportRow]> = try await client
            .from("content_reports")
            .select("id,creator_post_id,post_comment_id,reason,notes,status,created_at")
            .order("created_at", ascending: false)
            .execute()

        let postsResponse: PostgrestResponse<[AdminReportPostRow]> = try await client
            .from("creator_posts")
            .select("id,title,body")
            .execute()

        let commentsResponse: PostgrestResponse<[AdminReportCommentRow]> = try await client
            .from("post_comments")
            .select("id,body")
            .execute()

        let postsByID = Dictionary(uniqueKeysWithValues: postsResponse.value.map { ($0.id, $0.title) })
        let postsBodyByID = Dictionary(uniqueKeysWithValues: postsResponse.value.map { ($0.id, $0.body) })
        let commentsByID = Dictionary(uniqueKeysWithValues: commentsResponse.value.map { ($0.id, $0.body) })

        return reportsResponse.value.map { row in
            AdminContentReport(
                id: row.id,
                creatorPostID: row.creatorPostID,
                postCommentID: row.postCommentID,
                reason: row.reason,
                notes: row.notes ?? "",
                status: row.status,
                creatorPostTitle: row.creatorPostID.flatMap { postsByID[$0] },
                creatorPostBody: row.creatorPostID.flatMap { postsBodyByID[$0] },
                commentBody: row.postCommentID.flatMap { commentsByID[$0] },
                reportedAt: row.createdAt
            )
        }
    }

    func fetchCreatorAccessRequests() async throws -> [AdminCreatorAccessRequest] {
        let response: PostgrestResponse<[CreatorAccessRequestAdminRow]> = try await client
            .from("creator_access_requests")
            .select("id,contact_email,requested_handle,display_name,role_title,organization,applicant_type,application_bio,website_url,credential_summary,evidence_links,reviewer_notes,status,created_at")
            .order("created_at", ascending: false)
            .execute()

        return response.value.map { row in
            AdminCreatorAccessRequest(
                id: row.id,
                contactEmail: row.contactEmail,
                requestedHandle: row.requestedHandle,
                displayName: row.displayName,
                roleTitle: row.roleTitle,
                organization: row.organization,
                applicantType: row.applicantType,
                applicationBio: row.applicationBio,
                websiteURL: row.websiteURL,
                credentialSummary: row.credentialSummary,
                evidenceLinks: row.evidenceLinks,
                reviewerNotes: row.reviewerNotes,
                status: row.status,
                createdAt: row.createdAt
            )
        }
    }

    func fetchCreatorApplication(for authUserID: UUID) async throws -> CreatorApplicationSummary? {
        let profileResponse: PostgrestResponse<[CreatorProfileApplicationStateRow]>

        do {
            profileResponse = try await client
                .rpc("get_my_creator_session")
                .execute()
        } catch {
            profileResponse = try await client
                .from("creator_profiles")
                .select("id,handle,display_name,role_title,organization,bio,website_url,verification_status,is_verified,can_publish,profile_setup_completed,created_at,updated_at")
                .eq("auth_user_id", value: authUserID.uuidString)
                .limit(1)
                .execute()
        }

        if let profile = profileResponse.value.first {
            return CreatorApplicationSummary(
                creatorProfileID: profile.id,
                requestedHandle: profile.handle,
                displayName: profile.displayName,
                roleTitle: profile.roleTitle,
                organization: profile.organization,
                applicationBio: profile.bio,
                websiteURL: profile.websiteURL ?? "",
                credentialSummary: "",
                evidenceLinks: [],
                status: .approved,
                reviewerNotes: "",
                createdAt: profile.createdAt,
                reviewedAt: profile.updatedAt,
                isVerifiedCreator: profile.isVerified,
                canPublish: profile.canPublish,
                hasCompletedProfileSetup: profile.profileSetupCompleted
            )
        }

        let applicationResponse: PostgrestResponse<[CreatorVerificationApplicationRow]> = try await client
            .from("creator_verification_applications")
            .select("id,requested_handle,display_name,role_title,organization,application_bio,website_url,credential_summary,evidence_links,status,reviewer_notes,created_at,reviewed_at")
            .eq("auth_user_id", value: authUserID.uuidString)
            .order("created_at", ascending: false)
            .limit(1)
            .execute()

        guard let application = applicationResponse.value.first else {
            return nil
        }

        return CreatorApplicationSummary(
            creatorProfileID: nil,
            requestedHandle: application.requestedHandle,
            displayName: application.displayName,
            roleTitle: application.roleTitle,
            organization: application.organization,
            applicationBio: application.applicationBio,
            websiteURL: application.websiteURL ?? "",
            credentialSummary: application.credentialSummary,
            evidenceLinks: application.evidenceLinks,
            status: application.status,
            reviewerNotes: application.reviewerNotes,
            createdAt: application.createdAt,
            reviewedAt: application.reviewedAt,
            isVerifiedCreator: false,
            canPublish: false,
            hasCompletedProfileSetup: false
        )
    }

    func submitCreatorApplication(_ application: CreatorApplicationDraft, for authUserID: UUID) async throws -> CreatorApplicationSummary {
        let latestResponse: PostgrestResponse<[ExistingApplicationIDRow]> = try await client
            .from("creator_verification_applications")
            .select("id")
            .eq("auth_user_id", value: authUserID.uuidString)
            .order("created_at", ascending: false)
            .limit(1)
            .execute()

        let row = CreatorVerificationApplicationUpsertRow(
            id: latestResponse.value.first?.id ?? UUID(),
            authUserID: authUserID,
            requestedHandle: application.requestedHandle.trimmingCharacters(in: .whitespacesAndNewlines),
            displayName: application.displayName.trimmingCharacters(in: .whitespacesAndNewlines),
            roleTitle: application.roleTitle.trimmingCharacters(in: .whitespacesAndNewlines),
            organization: application.organization.trimmingCharacters(in: .whitespacesAndNewlines),
            applicationBio: application.applicationBio.trimmingCharacters(in: .whitespacesAndNewlines),
            websiteURL: application.websiteURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : application.websiteURL.trimmingCharacters(in: .whitespacesAndNewlines),
            credentialSummary: application.credentialSummary.trimmingCharacters(in: .whitespacesAndNewlines),
            evidenceLinks: application.evidenceLinks,
            status: .submitted,
            reviewerNotes: "",
            reviewedBy: nil,
            reviewedAt: nil
        )

        let response: PostgrestResponse<[CreatorVerificationApplicationRow]> = try await client
            .from("creator_verification_applications")
            .upsert(row, onConflict: "id")
            .select("id,requested_handle,display_name,role_title,organization,application_bio,website_url,credential_summary,evidence_links,status,reviewer_notes,created_at,reviewed_at")
            .execute()

        guard let saved = response.value.first else {
            throw NSError(domain: "Pathivon", code: 7, userInfo: [NSLocalizedDescriptionKey: "Creator application could not be saved."])
        }

        return CreatorApplicationSummary(
            creatorProfileID: nil,
            requestedHandle: saved.requestedHandle,
            displayName: saved.displayName,
            roleTitle: saved.roleTitle,
            organization: saved.organization,
            applicationBio: saved.applicationBio,
            websiteURL: saved.websiteURL ?? "",
            credentialSummary: saved.credentialSummary,
            evidenceLinks: saved.evidenceLinks,
            status: saved.status,
            reviewerNotes: saved.reviewerNotes,
            createdAt: saved.createdAt,
            reviewedAt: saved.reviewedAt,
            isVerifiedCreator: false,
            canPublish: false,
            hasCompletedProfileSetup: false
        )
    }

    func submitCreatorPost(_ draft: CreatorPostDraft, creatorProfileID: UUID) async throws -> CreatorPostSubmissionSummary {
        let slugBase = draft.title
            .lowercased()
            .replacingOccurrences(of: "'", with: "")
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "-")

        let row = CreatorPostUpsertRow(
            creatorProfileID: creatorProfileID,
            postType: draft.postType.rawValue,
            contentFormat: draft.contentFormat.rawValue,
            publicationStatus: "pending_review",
            title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines),
            slug: "\(slugBase)-\(UUID().uuidString.prefix(8))",
            excerpt: draft.excerpt.trimmingCharacters(in: .whitespacesAndNewlines),
            body: draft.body.trimmingCharacters(in: .whitespacesAndNewlines),
            coverImageURL: draft.mediaAttachments.first(where: { $0.mediaType == .image || $0.mediaType == .gif })?.url,
            sourceURL: draft.sourceURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : draft.sourceURL.trimmingCharacters(in: .whitespacesAndNewlines),
            linkedStudyURL: draft.linkedStudyURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : draft.linkedStudyURL.trimmingCharacters(in: .whitespacesAndNewlines),
            linkedStudyTitle: draft.linkedStudyTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : draft.linkedStudyTitle.trimmingCharacters(in: .whitespacesAndNewlines),
            moderationNotes: "",
            publishedAt: nil
        )

        let response: PostgrestResponse<[CreatorPostInsertResponseRow]> = try await client
            .from("creator_posts")
            .insert(row)
            .select("id,title,publication_status,created_at")
            .execute()

        guard let saved = response.value.first else {
            throw NSError(domain: "Pathivon", code: 8, userInfo: [NSLocalizedDescriptionKey: "Creator post could not be submitted."])
        }

        let tags = Array(Set(draft.tags)).sorted()
        if !tags.isEmpty {
            let tagRows = tags.map {
                CreatorPostTagInsertRow(
                    creatorPostID: saved.id,
                    tagType: "topic",
                    tagValue: $0
                )
            }

            let _: PostgrestResponse<[CreatorPostTagInsertRow]> = try await client
                .from("creator_post_tags")
                .insert(tagRows)
                .select()
                .execute()
        }

        let mediaRows = draft.mediaAttachments.enumerated().map { index, attachment in
            CreatorPostMediaInsertRow(
                creatorPostID: saved.id,
                mediaType: attachment.mediaType.rawValue,
                url: attachment.url,
                thumbnailURL: attachment.thumbnailURL,
                width: attachment.width,
                height: attachment.height,
                durationSeconds: attachment.durationSeconds,
                sortOrder: index
            )
        }

        if !mediaRows.isEmpty {
            let _: PostgrestResponse<Void> = try await client
                .from("creator_post_media")
                .insert(mediaRows)
                .execute()
        }

        return CreatorPostSubmissionSummary(
            title: saved.title,
            status: saved.publicationStatus,
            createdAt: saved.createdAt
        )
    }

    func submitComment(body: String, creatorPostID: UUID, creatorProfileID: UUID?) async throws -> PostComment {
        let currentUserID = try await client.auth.session.user.id
        let row = PostCommentInsertRow(
            creatorPostID: creatorPostID,
            authUserID: currentUserID,
            creatorProfileID: creatorProfileID,
            body: body.trimmingCharacters(in: .whitespacesAndNewlines),
            status: "active"
        )

        let response: PostgrestResponse<[PostCommentRow]> = try await client
            .from("post_comments")
            .insert(row)
            .select("id,creator_post_id,auth_user_id,creator_profile_id,body,status,created_at")
            .limit(1)
            .execute()

        guard let saved = response.value.first else {
            throw NSError(domain: "Pathivon", code: 11, userInfo: [NSLocalizedDescriptionKey: "Comment could not be submitted."])
        }

        let creatorProfile: CommentCreatorProfileRow?
        if let creatorProfileID {
            let creatorProfileResponse: PostgrestResponse<[CommentCreatorProfileRow]> = try await client
                .from("creator_profiles")
                .select("id,display_name,handle")
                .eq("id", value: creatorProfileID.uuidString)
                .limit(1)
                .execute()
            creatorProfile = creatorProfileResponse.value.first
        } else {
            creatorProfile = nil
        }

        if let creatorProfile {
            return PostComment(
                id: saved.id,
                creatorPostID: saved.creatorPostID.uuidString,
                authorUserID: saved.authUserID.uuidString,
                authorDisplayName: creatorProfile.displayName,
                authorHandle: creatorProfile.handle,
                authorIsCreator: true,
                body: saved.body,
                createdAt: saved.createdAt
            )
        }

        let userProfileResponse: PostgrestResponse<[CommentUserProfileRow]> = try await client
            .from("user_profiles")
            .select("auth_user_id,username,preferred_name,first_name,last_name")
            .eq("auth_user_id", value: currentUserID.uuidString)
            .limit(1)
            .execute()

        let userProfile = userProfileResponse.value.first
        let preferredName = userProfile?.preferredName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let firstName = userProfile?.firstName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let fallbackName = [userProfile?.firstName ?? "", userProfile?.lastName ?? ""]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        let displayName = !preferredName.isEmpty
            ? preferredName
            : (!firstName.isEmpty ? firstName : (!fallbackName.isEmpty ? fallbackName : "Student"))

        return PostComment(
            id: saved.id,
            creatorPostID: saved.creatorPostID.uuidString,
            authorUserID: saved.authUserID.uuidString,
            authorDisplayName: displayName,
            authorHandle: userProfile?.username,
            authorIsCreator: false,
            body: saved.body,
            createdAt: saved.createdAt
        )
    }

    func submitReport(reason: ContentReportReason, notes: String, creatorPostID: UUID?, postCommentID: UUID?) async throws {
        let currentUserID = try await client.auth.session.user.id
        let row = ContentReportInsertRow(
            authUserID: currentUserID,
            creatorPostID: creatorPostID,
            postCommentID: postCommentID,
            reason: reason.rawValue,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? nil
                : notes.trimmingCharacters(in: .whitespacesAndNewlines),
            status: "submitted"
        )

        let _: PostgrestResponse<Void> = try await client
            .from("content_reports")
            .insert(row)
            .execute()
    }

    func setReaction(_ reaction: PostReactionType?, creatorPostID: UUID) async throws {
        let currentUserID = try await client.auth.session.user.id

        if let reaction {
            let row = PostReactionInsertRow(
                authUserID: currentUserID,
                creatorPostID: creatorPostID,
                reactionType: reaction.rawValue
            )

            let _: PostgrestResponse<Void> = try await client
                .from("post_reactions")
                .upsert(row, onConflict: "auth_user_id,creator_post_id")
                .execute()
        } else {
            let _: PostgrestResponse<Void> = try await client
                .from("post_reactions")
                .delete()
                .eq("auth_user_id", value: currentUserID.uuidString)
                .eq("creator_post_id", value: creatorPostID.uuidString)
                .execute()
        }
    }

    func setRepost(creatorPostID: UUID, shouldRepost: Bool) async throws {
        let currentUserID = try await client.auth.session.user.id

        if shouldRepost {
            let row = PostRepostInsertRow(
                authUserID: currentUserID,
                creatorPostID: creatorPostID
            )

            let _: PostgrestResponse<Void> = try await client
                .from("post_reposts")
                .upsert(row, onConflict: "auth_user_id,creator_post_id")
                .execute()
        } else {
            let _: PostgrestResponse<Void> = try await client
                .from("post_reposts")
                .delete()
                .eq("auth_user_id", value: currentUserID.uuidString)
                .eq("creator_post_id", value: creatorPostID.uuidString)
                .execute()
        }
    }

    func reviewCreatorPost(postID: UUID, action: String, moderationNotes: String) async throws {
        let params = AdminReviewCreatorPostParams(
            targetPostID: postID,
            reviewAction: action,
            moderationNotes: moderationNotes
        )

        let _: PostgrestResponse<Void> = try await client
            .rpc("admin_review_creator_post", params: params)
            .execute()
    }

    func reviewContentReport(reportID: UUID, action: String) async throws {
        let params = AdminReviewContentReportParams(
            targetReportID: reportID,
            reviewAction: action
        )

        let _: PostgrestResponse<Void> = try await client
            .rpc("admin_review_content_report", params: params)
            .execute()
    }

    func reviewCreatorAccessRequest(requestID: UUID, action: String, reviewerNotes: String) async throws {
        let params = AdminReviewCreatorAccessRequestParams(
            targetRequestID: requestID,
            reviewAction: action,
            reviewerNotes: reviewerNotes
        )

        let _: PostgrestResponse<Void> = try await client
            .rpc("admin_review_creator_access_request", params: params)
            .execute()
    }

    func submitCreatorAccessRequest(_ draft: CreatorAccessRequestDraft) async throws -> CreatorAccessRequestSubmissionSummary {
        let trimmedContactEmail = draft.contactEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        let row = CreatorAccessRequestRow(
            contactEmail: trimmedContactEmail,
            requestedHandle: draft.requestedHandle.trimmingCharacters(in: .whitespacesAndNewlines),
            displayName: draft.displayName.trimmingCharacters(in: .whitespacesAndNewlines),
            roleTitle: draft.roleTitle.trimmingCharacters(in: .whitespacesAndNewlines),
            organization: draft.organization.trimmingCharacters(in: .whitespacesAndNewlines),
            applicantType: draft.applicantType.rawValue,
            websiteURL: draft.websiteURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : draft.websiteURL.trimmingCharacters(in: .whitespacesAndNewlines),
            applicationBio: draft.applicationBio.trimmingCharacters(in: .whitespacesAndNewlines),
            credentialSummary: draft.credentialSummary.trimmingCharacters(in: .whitespacesAndNewlines),
            evidenceLinks: draft.evidenceLinks,
            status: "submitted",
            reviewerNotes: ""
        )

        let _: PostgrestResponse<Void> = try await client
            .from("creator_access_requests")
            .insert(row)
            .execute()

        return CreatorAccessRequestSubmissionSummary(
            contactEmail: trimmedContactEmail,
            status: "submitted",
            createdAt: Date()
        )
    }

    func claimApprovedCreatorAccess(contactEmail: String) async throws {
        let params = ClaimCreatorAccessParams(
            requestEmail: contactEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        )

        let _: PostgrestResponse<Void> = try await client
            .rpc("claim_creator_access", params: params)
            .execute()
    }

    func updateCreatorProfile(_ draft: CreatorProfileDraft, creatorProfileID: UUID) async throws -> CreatorApplicationSummary {
        let params = UpdateMyCreatorProfileParams(
            displayName: draft.displayName.trimmingCharacters(in: .whitespacesAndNewlines),
            roleTitle: draft.roleTitle.trimmingCharacters(in: .whitespacesAndNewlines),
            organization: draft.organization.trimmingCharacters(in: .whitespacesAndNewlines),
            bio: draft.bio.trimmingCharacters(in: .whitespacesAndNewlines),
            websiteURL: draft.websiteURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? nil
                : draft.websiteURL.trimmingCharacters(in: .whitespacesAndNewlines),
            profileSetupCompleted: true
        )

        let response: PostgrestResponse<[CreatorProfileApplicationStateRow]> = try await client
            .rpc("update_my_creator_profile", params: params)
            .execute()

        guard let profile = response.value.first else {
            throw NSError(domain: "Pathivon", code: 10, userInfo: [NSLocalizedDescriptionKey: "Creator profile could not be updated."])
        }

        return CreatorApplicationSummary(
            creatorProfileID: profile.id,
            requestedHandle: profile.handle,
            displayName: profile.displayName,
            roleTitle: profile.roleTitle,
            organization: profile.organization,
            applicationBio: profile.bio,
            websiteURL: profile.websiteURL ?? "",
            credentialSummary: "",
            evidenceLinks: [],
            status: .approved,
            reviewerNotes: "",
            createdAt: profile.createdAt,
            reviewedAt: profile.updatedAt,
            isVerifiedCreator: profile.isVerified,
            canPublish: profile.canPublish,
            hasCompletedProfileSetup: profile.profileSetupCompleted
        )
    }

    func setCreatorFollow(creatorProfileID: UUID, shouldFollow: Bool) async throws {
        let currentUserID = try await client.auth.session.user.id

        if shouldFollow {
            let row = UserCreatorFollowInsertRow(
                authUserID: currentUserID,
                creatorProfileID: creatorProfileID
            )

            let _: PostgrestResponse<Void> = try await client
                .from("user_creator_follows")
                .upsert(row, onConflict: "auth_user_id,creator_profile_id")
                .execute()
        } else {
            let _: PostgrestResponse<Void> = try await client
                .from("user_creator_follows")
                .delete()
                .eq("auth_user_id", value: currentUserID.uuidString)
                .eq("creator_profile_id", value: creatorProfileID.uuidString)
                .execute()
        }
    }

    func setStudentFollow(targetUserID: UUID, shouldFollow: Bool) async throws {
        let currentUserID = try await client.auth.session.user.id

        if shouldFollow {
            let row = UserStudentFollowWriteRow(
                authUserID: currentUserID,
                targetUserID: targetUserID
            )

            let _: PostgrestResponse<Void> = try await client
                .from("user_student_follows")
                .upsert(row, onConflict: "auth_user_id,target_user_id")
                .execute()
        } else {
            let _: PostgrestResponse<Void> = try await client
                .from("user_student_follows")
                .delete()
                .eq("auth_user_id", value: currentUserID.uuidString)
                .eq("target_user_id", value: targetUserID.uuidString)
                .execute()
        }
    }

    func setSavedContent(contentType: FeedContentType, targetID: UUID, shouldSave: Bool) async throws {
        let currentUserID = try await client.auth.session.user.id

        if shouldSave {
            let row = UserSavedContentInsertRow(
                authUserID: currentUserID,
                contentType: contentType,
                marketUpdateID: contentType == .marketUpdate ? targetID : nil,
                creatorPostID: contentType == .creatorPost ? targetID : nil
            )
            let conflictTarget = contentType == .marketUpdate
                ? "auth_user_id,market_update_id"
                : "auth_user_id,creator_post_id"

            let _: PostgrestResponse<Void> = try await client
                .from("user_saved_content")
                .upsert(row, onConflict: conflictTarget)
                .execute()
        } else if contentType == .marketUpdate {
            let _: PostgrestResponse<Void> = try await client
                .from("user_saved_content")
                .delete()
                .eq("auth_user_id", value: currentUserID.uuidString)
                .eq("market_update_id", value: targetID.uuidString)
                .execute()
        } else {
            let _: PostgrestResponse<Void> = try await client
                .from("user_saved_content")
                .delete()
                .eq("auth_user_id", value: currentUserID.uuidString)
                .eq("creator_post_id", value: targetID.uuidString)
                .execute()
        }
    }

    func setBlockedContent(contentType: FeedContentType, targetID: UUID, shouldBlock: Bool) async throws {
        let currentUserID = try await client.auth.session.user.id

        if shouldBlock {
            let row = BlockedContentInsertRow(
                authUserID: currentUserID,
                contentType: contentType,
                marketUpdateID: contentType == .marketUpdate ? targetID : nil,
                creatorPostID: contentType == .creatorPost ? targetID : nil
            )
            let conflictTarget = contentType == .marketUpdate
                ? "auth_user_id,market_update_id"
                : "auth_user_id,creator_post_id"

            let _: PostgrestResponse<Void> = try await client
                .from("user_blocked_content")
                .upsert(row, onConflict: conflictTarget)
                .execute()
        } else if contentType == .marketUpdate {
            let _: PostgrestResponse<Void> = try await client
                .from("user_blocked_content")
                .delete()
                .eq("auth_user_id", value: currentUserID.uuidString)
                .eq("market_update_id", value: targetID.uuidString)
                .execute()
        } else {
            let _: PostgrestResponse<Void> = try await client
                .from("user_blocked_content")
                .delete()
                .eq("auth_user_id", value: currentUserID.uuidString)
                .eq("creator_post_id", value: targetID.uuidString)
                .execute()
        }
    }

    func setBlockedCreator(creatorProfileID: UUID, shouldBlock: Bool) async throws {
        let currentUserID = try await client.auth.session.user.id

        if shouldBlock {
            let row = BlockedCreatorInsertRow(
                authUserID: currentUserID,
                creatorProfileID: creatorProfileID
            )

            let _: PostgrestResponse<Void> = try await client
                .from("user_blocked_creators")
                .upsert(row, onConflict: "auth_user_id,creator_profile_id")
                .execute()
        } else {
            let _: PostgrestResponse<Void> = try await client
                .from("user_blocked_creators")
                .delete()
                .eq("auth_user_id", value: currentUserID.uuidString)
                .eq("creator_profile_id", value: creatorProfileID.uuidString)
                .execute()
        }
    }

    func logContentInteraction(
        type: ContentInteractionType,
        contentType: FeedContentType,
        targetID: UUID,
        creatorProfileID: UUID?,
        tags: [String]
    ) async throws {
        let currentUserID = try await client.auth.session.user.id
        let row = UserContentInteractionInsertRow(
            authUserID: currentUserID,
            contentType: contentType,
            marketUpdateID: contentType == .marketUpdate ? targetID : nil,
            creatorPostID: contentType == .creatorPost ? targetID : nil,
            creatorProfileID: creatorProfileID,
            interactionType: type,
            tagSnapshot: Array(Set(tags)).sorted()
        )

        let _: PostgrestResponse<Void> = try await client
            .from("user_content_interactions")
            .insert(row)
            .execute()
    }

    private func firstTopicLabel<T: DashboardTagReadable>(from tags: [T]) -> String? {
        tags.first(where: { $0.tagType.caseInsensitiveCompare("topic") == .orderedSame })?.tagValue
    }

    private func inferredCreatorTags(from row: CreatorProfileRow) -> [String] {
        var tags: [String] = []

        let summary = [row.roleTitle, row.organization, row.bio, row.topicSummary ?? ""]
            .joined(separator: " ")
            .lowercased()

        if summary.contains("engineer") || summary.contains("technical") || summary.contains("technology") {
            tags.append("engineering")
            tags.append("technology")
        }
        if summary.contains("business") || summary.contains("career") || summary.contains("strategy") {
            tags.append("business")
        }
        if summary.contains("health") || summary.contains("graduate") {
            tags.append("healthcare")
            tags.append("graduate-school")
        }
        if summary.contains("location") || summary.contains("mobility") || summary.contains("relocation") {
            tags.append("location")
        }
        if summary.contains("pathivon") || summary.contains("editorial") {
            tags.append("job-market")
            tags.append("planning")
        }

        return Array(Set(tags))
    }

    private func creatorName(for creatorProfileID: UUID, creators: [DashboardCreatorProfile]) -> String? {
        creators.first(where: { $0.id == creatorProfileID.uuidString })?.displayName
    }

    private func creatorPostMediaAttachments(
        mediaRows: [CreatorPostMediaRow],
        coverImageURL: String?
    ) -> [FeedMediaAttachment] {
        if !mediaRows.isEmpty {
            return mediaRows.map(\.attachment)
        }

        guard let coverImageURL, !coverImageURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return []
        }

        return [
            FeedMediaAttachment(
                id: "cover-\(coverImageURL)",
                mediaType: .image,
                url: coverImageURL
            )
        ]
    }

    private func marketUpdateMediaAttachments(from row: MarketUpdateRow) -> [FeedMediaAttachment] {
        guard let imageURL = row.imageURL?.trimmingCharacters(in: .whitespacesAndNewlines), !imageURL.isEmpty else {
            return []
        }

        return [
            FeedMediaAttachment(
                id: "market-\(row.id.uuidString)",
                mediaType: .image,
                url: imageURL
            )
        ]
    }

    private func relativeTimestampLabel(for date: Date?) -> String {
        guard let date else {
            return "Recently"
        }

        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        let value = formatter.localizedString(for: date, relativeTo: .now)
        return value.prefix(1).uppercased() + value.dropFirst()
    }

    private func displayTopicLabel(_ rawValue: String?) -> String? {
        guard let rawValue, !rawValue.isEmpty else {
            return nil
        }

        switch rawValue.lowercased() {
        case "job-market":
            return "Job Market"
        case "graduate-school":
            return "Graduate School"
        case "secondary-path":
            return "Secondary Paths"
        case "time-to-degree":
            return "Time to Degree"
        default:
            return rawValue
                .split(separator: "-")
                .map { fragment in
                    fragment.prefix(1).uppercased() + fragment.dropFirst()
                }
                .joined(separator: " ")
        }
    }

    private func iso8601Timestamp(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }
}

@MainActor
final class DemoContentService: ContentServicing {
    private var creatorApplication: CreatorApplicationSummary?
    private var followedCreatorIDs = Set<String>()
    private var followedStudentIDs = Set<String>()
    private var savedMarketUpdateIDs = Set<String>()
    private var savedCreatorPostIDs = Set<String>()
    private var blockedCreatorIDs = Set<String>()
    private var blockedPostIDs = Set<String>()
    private var interactionHistory: [UserContentInteraction] = []

    func fetchDashboardContent() async throws -> DashboardContentPayload {
        DashboardContentPayload(
            creators: DashboardContentStudio.seededCreators,
            posts: DashboardContentStudio.seededPosts
        )
    }

    func fetchFeedPage(limit: Int, publishedBefore: Date?) async throws -> FeedPageResult {
        let sorted = DashboardContentStudio.seededPosts
            .sorted { ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast) }
        let filtered = sorted.filter { post in
            guard let publishedBefore else { return true }
            return (post.publishedAt ?? .distantPast) < publishedBefore
        }
        let page = Array(filtered.prefix(limit))
        let hasMore = filtered.count > page.count
        return FeedPageResult(
            creators: DashboardContentStudio.seededCreators,
            posts: page,
            hasMore: hasMore
        )
    }

    func fetchFeedRefresh(limit: Int, publishedAfter: Date?) async throws -> FeedPageResult {
        let sorted = DashboardContentStudio.seededPosts
            .sorted { ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast) }
        let filtered = sorted.filter { post in
            guard let publishedAfter else { return false }
            return (post.publishedAt ?? .distantPast) > publishedAfter
        }
        return FeedPageResult(
            creators: DashboardContentStudio.seededCreators,
            posts: Array(filtered.prefix(limit)),
            hasMore: false
        )
    }

    func fetchInteractionState() async throws -> ContentInteractionState {
        var followerCounts: [String: Int] = [:]
        for creator in DashboardContentStudio.seededCreators {
            followerCounts[creator.id] = followedCreatorIDs.contains(creator.id) ? 1 : 0
        }

        return ContentInteractionState(
            followedCreatorIDs: followedCreatorIDs,
            followedStudentIDs: followedStudentIDs,
            savedMarketUpdateIDs: savedMarketUpdateIDs,
            savedCreatorPostIDs: savedCreatorPostIDs,
            blockedCreatorIDs: blockedCreatorIDs,
            blockedPostIDs: blockedPostIDs,
            followerCountsByCreatorID: followerCounts,
            followerCountsByStudentID: [:],
            followingCountsByUserID: [:],
            commentCountsByPostID: [:],
            likeCountsByPostID: [:],
            dislikeCountsByPostID: [:],
            currentUserReactionsByPostID: [:],
            repostCountsByPostID: [:],
            currentUserRepostedPostIDs: [],
            interactions: interactionHistory
        )
    }

    func fetchPublicStudentProfile(authUserID: UUID) async throws -> PublicStudentProfile? {
        PublicStudentProfile(
            id: authUserID,
            displayName: "Student",
            handle: "student",
            school: "Pathivon",
            standing: "Student",
            currentMajor: "",
            primaryGoal: "",
            followerCount: 0,
            followingCount: followedCreatorIDs.count + followedStudentIDs.count,
            commentCount: 0,
            repostCount: 0
        )
    }

    func fetchFollowingList(for authUserID: UUID, offset: Int, limit: Int) async throws -> [FollowListEntry] { [] }
    func fetchStudentFollowers(for authUserID: UUID, offset: Int, limit: Int) async throws -> [FollowListEntry] { [] }
    func fetchCreatorFollowers(for creatorProfileID: UUID, offset: Int, limit: Int) async throws -> [FollowListEntry] { [] }
    func fetchStudentCommentActivity(for authUserID: UUID, offset: Int, limit: Int) async throws -> [StudentCommentActivity] { [] }
    func fetchStudentRepostActivity(for authUserID: UUID, offset: Int, limit: Int) async throws -> [StudentRepostActivity] { [] }

    func fetchCreatorApplication(for authUserID: UUID) async throws -> CreatorApplicationSummary? {
        creatorApplication
    }

    func submitCreatorApplication(_ application: CreatorApplicationDraft, for authUserID: UUID) async throws -> CreatorApplicationSummary {
        let summary = CreatorApplicationSummary(
            creatorProfileID: nil,
            requestedHandle: application.requestedHandle,
            displayName: application.displayName,
            roleTitle: application.roleTitle,
            organization: application.organization,
            applicationBio: application.applicationBio,
            websiteURL: application.websiteURL,
            credentialSummary: application.credentialSummary,
            evidenceLinks: application.evidenceLinks,
            status: .submitted,
            reviewerNotes: "",
            createdAt: Date(),
            reviewedAt: nil,
            isVerifiedCreator: false,
            canPublish: false,
            hasCompletedProfileSetup: false
        )
        creatorApplication = summary
        return summary
    }

    func submitCreatorPost(_ draft: CreatorPostDraft, creatorProfileID: UUID) async throws -> CreatorPostSubmissionSummary {
        CreatorPostSubmissionSummary(
            title: draft.title,
            status: "pending_review",
            createdAt: Date()
        )
    }

    func fetchComments(for creatorPostID: UUID, offset: Int, limit: Int) async throws -> [PostComment] {
        []
    }

    func fetchAdminStatus() async throws -> AdminStatus? {
        AdminStatus(
            adminRole: "super_admin",
            canModerateReports: true,
            canReviewCreators: true,
            canPublishPosts: true
        )
    }

    func fetchPendingCreatorPosts() async throws -> [AdminPendingCreatorPost] {
        []
    }

    func fetchContentReports() async throws -> [AdminContentReport] {
        []
    }

    func fetchCreatorAccessRequests() async throws -> [AdminCreatorAccessRequest] {
        []
    }

    func submitComment(body: String, creatorPostID: UUID, creatorProfileID: UUID?) async throws -> PostComment {
        PostComment(
            id: UUID(),
            creatorPostID: creatorPostID.uuidString,
            authorUserID: UUID().uuidString,
            authorDisplayName: creatorApplication?.displayName.isEmpty == false
                ? creatorApplication?.displayName ?? "Trusted Voice"
                : "Student",
            authorHandle: creatorApplication?.requestedHandle,
            authorIsCreator: creatorProfileID != nil,
            body: body,
            createdAt: Date()
        )
    }

    func submitReport(reason: ContentReportReason, notes: String, creatorPostID: UUID?, postCommentID: UUID?) async throws {}

    func setReaction(_ reaction: PostReactionType?, creatorPostID: UUID) async throws {}

    func setRepost(creatorPostID: UUID, shouldRepost: Bool) async throws {}

    func reviewCreatorPost(postID: UUID, action: String, moderationNotes: String) async throws {}

    func reviewContentReport(reportID: UUID, action: String) async throws {}

    func reviewCreatorAccessRequest(requestID: UUID, action: String, reviewerNotes: String) async throws {}

    func submitCreatorAccessRequest(_ draft: CreatorAccessRequestDraft) async throws -> CreatorAccessRequestSubmissionSummary {
        CreatorAccessRequestSubmissionSummary(
            contactEmail: draft.contactEmail,
            status: "submitted",
            createdAt: Date()
        )
    }

    func claimApprovedCreatorAccess(contactEmail: String) async throws {
        let summary = CreatorApplicationSummary(
            creatorProfileID: UUID(),
            requestedHandle: "demo-voice",
            displayName: "Demo Trusted Voice",
            roleTitle: "Publisher",
            organization: "Pathivon Demo",
            applicationBio: "Demo trusted voice account.",
            websiteURL: "",
            credentialSummary: "Demo credential summary",
            evidenceLinks: [],
            status: .approved,
            reviewerNotes: "",
            createdAt: Date(),
            reviewedAt: Date(),
            isVerifiedCreator: true,
            canPublish: true,
            hasCompletedProfileSetup: false
        )
        creatorApplication = summary
    }

    func updateCreatorProfile(_ draft: CreatorProfileDraft, creatorProfileID: UUID) async throws -> CreatorApplicationSummary {
        let summary = CreatorApplicationSummary(
            creatorProfileID: creatorProfileID,
            requestedHandle: creatorApplication?.requestedHandle ?? "demo-voice",
            displayName: draft.displayName,
            roleTitle: draft.roleTitle,
            organization: draft.organization,
            applicationBio: draft.bio,
            websiteURL: draft.websiteURL,
            credentialSummary: creatorApplication?.credentialSummary ?? "",
            evidenceLinks: creatorApplication?.evidenceLinks ?? [],
            status: .approved,
            reviewerNotes: "",
            createdAt: creatorApplication?.createdAt ?? Date(),
            reviewedAt: Date(),
            isVerifiedCreator: true,
            canPublish: true,
            hasCompletedProfileSetup: true
        )
        creatorApplication = summary
        return summary
    }

    func setCreatorFollow(creatorProfileID: UUID, shouldFollow: Bool) async throws {
        let creatorID = creatorProfileID.uuidString
        if shouldFollow {
            followedCreatorIDs.insert(creatorID)
        } else {
            followedCreatorIDs.remove(creatorID)
        }
    }

    func setStudentFollow(targetUserID: UUID, shouldFollow: Bool) async throws {
        let userID = targetUserID.uuidString
        if shouldFollow {
            followedStudentIDs.insert(userID)
        } else {
            followedStudentIDs.remove(userID)
        }
    }

    func setSavedContent(contentType: FeedContentType, targetID: UUID, shouldSave: Bool) async throws {
        let targetKey = targetID.uuidString

        switch contentType {
        case .marketUpdate:
            if shouldSave {
                savedMarketUpdateIDs.insert(targetKey)
            } else {
                savedMarketUpdateIDs.remove(targetKey)
            }
        case .creatorPost:
            if shouldSave {
                savedCreatorPostIDs.insert(targetKey)
            } else {
                savedCreatorPostIDs.remove(targetKey)
            }
        }
    }

    func setBlockedContent(contentType: FeedContentType, targetID: UUID, shouldBlock: Bool) async throws {
        let targetKey = targetID.uuidString
        if shouldBlock {
            blockedPostIDs.insert(targetKey)
        } else {
            blockedPostIDs.remove(targetKey)
        }
    }

    func setBlockedCreator(creatorProfileID: UUID, shouldBlock: Bool) async throws {
        let creatorKey = creatorProfileID.uuidString
        if shouldBlock {
            blockedCreatorIDs.insert(creatorKey)
        } else {
            blockedCreatorIDs.remove(creatorKey)
        }
    }

    func logContentInteraction(
        type: ContentInteractionType,
        contentType: FeedContentType,
        targetID: UUID,
        creatorProfileID: UUID?,
        tags: [String]
    ) async throws {
        interactionHistory.insert(
            UserContentInteraction(
                id: UUID(),
                authUserID: nil,
                contentID: targetID.uuidString,
                contentType: contentType,
                creatorID: creatorProfileID?.uuidString,
                interactionType: type,
                tags: tags,
                recordedAt: Date()
            ),
            at: 0
        )
        interactionHistory = Array(interactionHistory.prefix(300))
    }
}

private struct InstitutionRow: Decodable {
    let name: String
}

private protocol DashboardTagReadable {
    var tagType: String { get }
    var tagValue: String { get }
}

private struct CreatorProfileRow: Decodable {
    let id: UUID
    let authUserID: UUID?
    let handle: String
    let displayName: String
    let roleTitle: String
    let organization: String
    let bio: String
    let creatorType: String
    let isVerified: Bool
    let canPublish: Bool
    let topicSummary: String?

    enum CodingKeys: String, CodingKey {
        case id
        case authUserID = "auth_user_id"
        case handle
        case displayName = "display_name"
        case roleTitle = "role_title"
        case organization
        case bio
        case creatorType = "creator_type"
        case isVerified = "is_verified"
        case canPublish = "can_publish"
        case topicSummary = "topic_summary"
    }
}

private struct CreatorProfileApplicationStateRow: Decodable {
    let id: UUID
    let handle: String
    let displayName: String
    let roleTitle: String
    let organization: String
    let bio: String
    let websiteURL: String?
    let verificationStatus: String
    let isVerified: Bool
    let canPublish: Bool
    let profileSetupCompleted: Bool
    let createdAt: Date?
    let updatedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case handle
        case displayName = "display_name"
        case roleTitle = "role_title"
        case organization
        case bio
        case websiteURL = "website_url"
        case verificationStatus = "verification_status"
        case isVerified = "is_verified"
        case canPublish = "can_publish"
        case profileSetupCompleted = "profile_setup_completed"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

private struct CreatorProfileUpdateRow: Encodable {
    let displayName: String
    let roleTitle: String
    let organization: String
    let bio: String
    let websiteURL: String?
    let profileSetupCompleted: Bool

    enum CodingKeys: String, CodingKey {
        case displayName = "display_name"
        case roleTitle = "role_title"
        case organization
        case bio
        case websiteURL = "website_url"
        case profileSetupCompleted = "profile_setup_completed"
    }
}

private struct UpdateMyCreatorProfileParams: Encodable {
    let displayName: String
    let roleTitle: String
    let organization: String
    let bio: String
    let websiteURL: String?
    let profileSetupCompleted: Bool

    enum CodingKeys: String, CodingKey {
        case displayName = "display_name_input"
        case roleTitle = "role_title_input"
        case organization = "organization_input"
        case bio = "bio_input"
        case websiteURL = "website_url_input"
        case profileSetupCompleted = "profile_setup_completed_input"
    }
}

private struct ExistingApplicationIDRow: Decodable {
    let id: UUID
}

private struct CreatorVerificationApplicationUpsertRow: Codable {
    let id: UUID
    let authUserID: UUID
    let requestedHandle: String
    let displayName: String
    let roleTitle: String
    let organization: String
    let applicationBio: String
    let websiteURL: String?
    let credentialSummary: String
    let evidenceLinks: [String]
    let status: CreatorApplicationStatus
    let reviewerNotes: String
    let reviewedBy: UUID?
    let reviewedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case authUserID = "auth_user_id"
        case requestedHandle = "requested_handle"
        case displayName = "display_name"
        case roleTitle = "role_title"
        case organization
        case applicationBio = "application_bio"
        case websiteURL = "website_url"
        case credentialSummary = "credential_summary"
        case evidenceLinks = "evidence_links"
        case status
        case reviewerNotes = "reviewer_notes"
        case reviewedBy = "reviewed_by"
        case reviewedAt = "reviewed_at"
    }
}

private struct CreatorVerificationApplicationRow: Decodable {
    let id: UUID
    let requestedHandle: String
    let displayName: String
    let roleTitle: String
    let organization: String
    let applicationBio: String
    let websiteURL: String?
    let credentialSummary: String
    let evidenceLinks: [String]
    let status: CreatorApplicationStatus
    let reviewerNotes: String
    let createdAt: Date?
    let reviewedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case requestedHandle = "requested_handle"
        case displayName = "display_name"
        case roleTitle = "role_title"
        case organization
        case applicationBio = "application_bio"
        case websiteURL = "website_url"
        case credentialSummary = "credential_summary"
        case evidenceLinks = "evidence_links"
        case status
        case reviewerNotes = "reviewer_notes"
        case createdAt = "created_at"
        case reviewedAt = "reviewed_at"
    }
}

private struct CreatorPostUpsertRow: Codable {
    let creatorProfileID: UUID
    let postType: String
    let contentFormat: String
    let publicationStatus: String
    let title: String
    let slug: String
    let excerpt: String
    let body: String
    let coverImageURL: String?
    let sourceURL: String?
    let linkedStudyURL: String?
    let linkedStudyTitle: String?
    let moderationNotes: String
    let publishedAt: Date?

    enum CodingKeys: String, CodingKey {
        case creatorProfileID = "creator_profile_id"
        case postType = "post_type"
        case contentFormat = "content_format"
        case publicationStatus = "publication_status"
        case title
        case slug
        case excerpt
        case body
        case coverImageURL = "cover_image_url"
        case sourceURL = "source_url"
        case linkedStudyURL = "linked_study_url"
        case linkedStudyTitle = "linked_study_title"
        case moderationNotes = "moderation_notes"
        case publishedAt = "published_at"
    }
}

private struct CreatorPostInsertResponseRow: Decodable {
    let id: UUID
    let title: String
    let publicationStatus: String
    let createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case publicationStatus = "publication_status"
        case createdAt = "created_at"
    }
}

private struct UserCreatorFollowRow: Decodable {
    let authUserID: UUID
    let creatorProfileID: UUID

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case creatorProfileID = "creator_profile_id"
    }
}

private struct UserStudentFollowRow: Decodable {
    let authUserID: UUID
    let targetUserID: UUID

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case targetUserID = "target_user_id"
    }
}

private struct UserCreatorFollowInsertRow: Encodable {
    let authUserID: UUID
    let creatorProfileID: UUID

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case creatorProfileID = "creator_profile_id"
    }
}

private struct UserStudentFollowWriteRow: Encodable {
    let authUserID: UUID
    let targetUserID: UUID

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case targetUserID = "target_user_id"
    }
}

private struct UserSavedContentRow: Decodable {
    let authUserID: UUID
    let contentType: FeedContentType
    let marketUpdateID: UUID?
    let creatorPostID: UUID?

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case contentType = "content_type"
        case marketUpdateID = "market_update_id"
        case creatorPostID = "creator_post_id"
    }
}

private struct UserSavedContentInsertRow: Encodable {
    let authUserID: UUID
    let contentType: FeedContentType
    let marketUpdateID: UUID?
    let creatorPostID: UUID?

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case contentType = "content_type"
        case marketUpdateID = "market_update_id"
        case creatorPostID = "creator_post_id"
    }
}

private struct BlockedContentRow: Decodable {
    let authUserID: UUID
    let contentType: FeedContentType
    let marketUpdateID: UUID?
    let creatorPostID: UUID?

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case contentType = "content_type"
        case marketUpdateID = "market_update_id"
        case creatorPostID = "creator_post_id"
    }
}

private struct BlockedContentInsertRow: Encodable {
    let authUserID: UUID
    let contentType: FeedContentType
    let marketUpdateID: UUID?
    let creatorPostID: UUID?

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case contentType = "content_type"
        case marketUpdateID = "market_update_id"
        case creatorPostID = "creator_post_id"
    }
}

private struct BlockedCreatorRow: Decodable {
    let authUserID: UUID
    let creatorProfileID: UUID

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case creatorProfileID = "creator_profile_id"
    }
}

private struct BlockedCreatorInsertRow: Encodable {
    let authUserID: UUID
    let creatorProfileID: UUID

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case creatorProfileID = "creator_profile_id"
    }
}

private struct UserContentInteractionRow: Decodable {
    let id: UUID
    let authUserID: UUID
    let contentType: FeedContentType
    let marketUpdateID: UUID?
    let creatorPostID: UUID?
    let creatorProfileID: UUID?
    let interactionType: ContentInteractionType
    let tagSnapshot: [String]
    let createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case authUserID = "auth_user_id"
        case contentType = "content_type"
        case marketUpdateID = "market_update_id"
        case creatorPostID = "creator_post_id"
        case creatorProfileID = "creator_profile_id"
        case interactionType = "interaction_type"
        case tagSnapshot = "tag_snapshot"
        case createdAt = "created_at"
    }
}

private struct UserContentInteractionInsertRow: Encodable {
    let authUserID: UUID
    let contentType: FeedContentType
    let marketUpdateID: UUID?
    let creatorPostID: UUID?
    let creatorProfileID: UUID?
    let interactionType: ContentInteractionType
    let tagSnapshot: [String]

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case contentType = "content_type"
        case marketUpdateID = "market_update_id"
        case creatorPostID = "creator_post_id"
        case creatorProfileID = "creator_profile_id"
        case interactionType = "interaction_type"
        case tagSnapshot = "tag_snapshot"
    }
}

private struct PostCommentCountRow: Decodable {
    let creatorPostID: UUID
    let status: String

    enum CodingKeys: String, CodingKey {
        case creatorPostID = "creator_post_id"
        case status
    }
}

private struct PostCommentRow: Decodable {
    let id: UUID
    let creatorPostID: UUID
    let authUserID: UUID
    let creatorProfileID: UUID?
    let body: String
    let status: String
    let createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case creatorPostID = "creator_post_id"
        case authUserID = "auth_user_id"
        case creatorProfileID = "creator_profile_id"
        case body
        case status
        case createdAt = "created_at"
    }
}

private struct PostCommentInsertRow: Encodable {
    let creatorPostID: UUID
    let authUserID: UUID
    let creatorProfileID: UUID?
    let body: String
    let status: String

    enum CodingKeys: String, CodingKey {
        case creatorPostID = "creator_post_id"
        case authUserID = "auth_user_id"
        case creatorProfileID = "creator_profile_id"
        case body
        case status
    }
}

private struct CommentCreatorProfileRow: Decodable {
    let id: UUID
    let displayName: String
    let handle: String

    enum CodingKeys: String, CodingKey {
        case id
        case displayName = "display_name"
        case handle
    }
}

private struct CommentUserProfileRow: Decodable {
    let authUserID: UUID
    let username: String?
    let preferredName: String
    let firstName: String
    let lastName: String

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case username
        case preferredName = "preferred_name"
        case firstName = "first_name"
        case lastName = "last_name"
    }
}

private struct ContentReportInsertRow: Encodable {
    let authUserID: UUID
    let creatorPostID: UUID?
    let postCommentID: UUID?
    let reason: String
    let notes: String?
    let status: String

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case creatorPostID = "creator_post_id"
        case postCommentID = "post_comment_id"
        case reason
        case notes
        case status
    }
}

private struct PostReactionRow: Decodable {
    let authUserID: UUID
    let creatorPostID: UUID
    let reactionType: PostReactionType

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case creatorPostID = "creator_post_id"
        case reactionType = "reaction_type"
    }
}

private struct PostReactionInsertRow: Encodable {
    let authUserID: UUID
    let creatorPostID: UUID
    let reactionType: String

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case creatorPostID = "creator_post_id"
        case reactionType = "reaction_type"
    }
}

private struct PostRepostRow: Decodable {
    let authUserID: UUID
    let creatorPostID: UUID

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case creatorPostID = "creator_post_id"
    }
}

private struct PostRepostInsertRow: Encodable {
    let authUserID: UUID
    let creatorPostID: UUID

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case creatorPostID = "creator_post_id"
    }
}

private struct AdminUserRow: Decodable {
    let authUserID: UUID
    let adminRole: String
    let canModerateReports: Bool
    let canReviewCreators: Bool
    let canPublishPosts: Bool

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case adminRole = "admin_role"
        case canModerateReports = "can_moderate_reports"
        case canReviewCreators = "can_review_creators"
        case canPublishPosts = "can_publish_posts"
    }
}

private struct AdminCreatorPostRow: Decodable {
    let id: UUID
    let creatorProfileID: UUID
    let postType: String
    let title: String
    let excerpt: String
    let body: String
    let sourceURL: String?
    let linkedStudyTitle: String?
    let linkedStudyURL: String?
    let moderationNotes: String
    let createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case creatorProfileID = "creator_profile_id"
        case postType = "post_type"
        case title
        case excerpt
        case body
        case sourceURL = "source_url"
        case linkedStudyTitle = "linked_study_title"
        case linkedStudyURL = "linked_study_url"
        case moderationNotes = "moderation_notes"
        case createdAt = "created_at"
    }
}

private struct ContentReportRow: Decodable {
    let id: UUID
    let creatorPostID: UUID?
    let postCommentID: UUID?
    let reason: String
    let notes: String?
    let status: String
    let createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case creatorPostID = "creator_post_id"
        case postCommentID = "post_comment_id"
        case reason
        case notes
        case status
        case createdAt = "created_at"
    }
}

private struct PublicStudentProfileParams: Encodable {
    let targetAuthUserID: UUID

    enum CodingKeys: String, CodingKey {
        case targetAuthUserID = "target_auth_user_id"
    }
}

private struct CreatorFollowersParams: Encodable {
    let targetCreatorProfileID: UUID

    enum CodingKeys: String, CodingKey {
        case targetCreatorProfileID = "target_creator_profile_id"
    }
}

private struct PublicStudentProfileRow: Decodable {
    let authUserID: UUID
    let displayName: String
    let handle: String?
    let school: String
    let standing: String
    let currentMajor: String
    let primaryGoal: String
    let followerCount: Int
    let followingCount: Int
    let commentCount: Int
    let repostCount: Int

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case displayName = "display_name"
        case handle
        case school
        case standing
        case currentMajor = "current_major"
        case primaryGoal = "primary_goal"
        case followerCount = "follower_count"
        case followingCount = "following_count"
        case commentCount = "comment_count"
        case repostCount = "repost_count"
    }
}

private struct FollowListEntryRow: Decodable {
    let entryKind: String
    let authUserID: UUID?
    let creatorProfileID: UUID?
    let displayName: String
    let handle: String?
    let subtitle: String
    let isVerified: Bool

    enum CodingKeys: String, CodingKey {
        case entryKind = "entry_kind"
        case authUserID = "auth_user_id"
        case creatorProfileID = "creator_profile_id"
        case displayName = "display_name"
        case handle
        case subtitle
        case isVerified = "is_verified"
    }
}

private struct AdminReportPostRow: Decodable {
    let id: UUID
    let title: String
    let body: String
}

private struct AdminReportCommentRow: Decodable {
    let id: UUID
    let body: String
}

private struct StudentCommentActivityRow: Decodable {
    let id: UUID
    let creatorPostID: UUID
    let body: String
    let createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case creatorPostID = "creator_post_id"
        case body
        case createdAt = "created_at"
    }
}

private struct CommentActivityPostRow: Decodable {
    let id: UUID
    let title: String
}

private struct StudentRepostRow: Decodable {
    let id: UUID
    let creatorPostID: UUID
    let createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case creatorPostID = "creator_post_id"
        case createdAt = "created_at"
    }
}

private struct StudentRepostPostRow: Decodable {
    let id: UUID
    let creatorProfileID: UUID
    let title: String
    let excerpt: String
    let body: String

    enum CodingKeys: String, CodingKey {
        case id
        case creatorProfileID = "creator_profile_id"
        case title
        case excerpt
        case body
    }
}

private struct CreatorAccessRequestAdminRow: Decodable {
    let id: UUID
    let contactEmail: String
    let requestedHandle: String
    let displayName: String
    let roleTitle: String
    let organization: String
    let applicantType: String
    let applicationBio: String
    let websiteURL: String?
    let credentialSummary: String
    let evidenceLinks: [String]
    let reviewerNotes: String
    let status: String
    let createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case contactEmail = "contact_email"
        case requestedHandle = "requested_handle"
        case displayName = "display_name"
        case roleTitle = "role_title"
        case organization
        case applicantType = "applicant_type"
        case applicationBio = "application_bio"
        case websiteURL = "website_url"
        case credentialSummary = "credential_summary"
        case evidenceLinks = "evidence_links"
        case reviewerNotes = "reviewer_notes"
        case status
        case createdAt = "created_at"
    }
}

private struct AdminReviewCreatorPostParams: Encodable {
    let targetPostID: UUID
    let reviewAction: String
    let moderationNotes: String

    enum CodingKeys: String, CodingKey {
        case targetPostID = "target_post_id"
        case reviewAction = "review_action"
        case moderationNotes = "moderation_notes"
    }
}

private struct AdminReviewContentReportParams: Encodable {
    let targetReportID: UUID
    let reviewAction: String

    enum CodingKeys: String, CodingKey {
        case targetReportID = "target_report_id"
        case reviewAction = "review_action"
    }
}

private struct AdminReviewCreatorAccessRequestParams: Encodable {
    let targetRequestID: UUID
    let reviewAction: String
    let reviewerNotes: String

    enum CodingKeys: String, CodingKey {
        case targetRequestID = "target_request_id"
        case reviewAction = "review_action"
        case reviewerNotes = "reviewer_notes"
    }
}

private struct CreatorPostTagInsertRow: Codable {
    let creatorPostID: UUID
    let tagType: String
    let tagValue: String

    enum CodingKeys: String, CodingKey {
        case creatorPostID = "creator_post_id"
        case tagType = "tag_type"
        case tagValue = "tag_value"
    }
}

private struct CreatorAccessRequestRow: Codable {
    let contactEmail: String
    let requestedHandle: String
    let displayName: String
    let roleTitle: String
    let organization: String
    let applicantType: String
    let websiteURL: String?
    let applicationBio: String
    let credentialSummary: String
    let evidenceLinks: [String]
    let status: String
    let reviewerNotes: String

    enum CodingKeys: String, CodingKey {
        case contactEmail = "contact_email"
        case requestedHandle = "requested_handle"
        case displayName = "display_name"
        case roleTitle = "role_title"
        case organization
        case applicantType = "applicant_type"
        case websiteURL = "website_url"
        case applicationBio = "application_bio"
        case credentialSummary = "credential_summary"
        case evidenceLinks = "evidence_links"
        case status
        case reviewerNotes = "reviewer_notes"
    }
}

private struct CreatorAccessRequestResponseRow: Decodable {
    let contactEmail: String
    let status: String
    let createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case contactEmail = "contact_email"
        case status
        case createdAt = "created_at"
    }
}

private struct ClaimCreatorAccessParams: Encodable {
    let requestEmail: String

    enum CodingKeys: String, CodingKey {
        case requestEmail = "request_email"
    }
}

private struct CreatorPostRow: Decodable {
    let id: UUID
    let creatorProfileID: UUID
    let postType: String
    let contentFormat: FeedContentFormat
    let title: String
    let excerpt: String
    let body: String
    let coverImageURL: String?
    let sourceURL: String?
    let linkedStudyURL: String?
    let linkedStudyTitle: String?
    let publishedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case creatorProfileID = "creator_profile_id"
        case postType = "post_type"
        case contentFormat = "content_format"
        case title
        case excerpt
        case body
        case coverImageURL = "cover_image_url"
        case sourceURL = "source_url"
        case linkedStudyURL = "linked_study_url"
        case linkedStudyTitle = "linked_study_title"
        case publishedAt = "published_at"
    }
}

private struct CreatorPostModerationRow: Decodable {
    let id: UUID
    let moderationState: PostModerationState
    let distributionLevel: ContentDistributionLevel
    let audienceLevel: ContentAudienceLevel

    enum CodingKeys: String, CodingKey {
        case id
        case moderationState = "ops_moderation_state"
        case distributionLevel = "ops_distribution_level"
        case audienceLevel = "ops_audience_level"
    }
}

private struct CreatorPostMediaRow: Decodable {
    let id: UUID
    let creatorPostID: UUID
    let mediaType: FeedMediaType
    let url: String
    let thumbnailURL: String?
    let width: Int?
    let height: Int?
    let durationSeconds: Double?
    let sortOrder: Int

    enum CodingKeys: String, CodingKey {
        case id
        case creatorPostID = "creator_post_id"
        case mediaType = "media_type"
        case url
        case thumbnailURL = "thumbnail_url"
        case width
        case height
        case durationSeconds = "duration_seconds"
        case sortOrder = "sort_order"
    }

    var attachment: FeedMediaAttachment {
        FeedMediaAttachment(
            id: id.uuidString,
            mediaType: mediaType,
            url: url,
            thumbnailURL: thumbnailURL,
            width: width,
            height: height,
            durationSeconds: durationSeconds
        )
    }
}

private struct CreatorPostMediaInsertRow: Encodable {
    let creatorPostID: UUID
    let mediaType: String
    let url: String
    let thumbnailURL: String?
    let width: Int?
    let height: Int?
    let durationSeconds: Double?
    let sortOrder: Int

    enum CodingKeys: String, CodingKey {
        case creatorPostID = "creator_post_id"
        case mediaType = "media_type"
        case url
        case thumbnailURL = "thumbnail_url"
        case width
        case height
        case durationSeconds = "duration_seconds"
        case sortOrder = "sort_order"
    }
}

private struct CreatorPostTagRow: Decodable, DashboardTagReadable {
    let creatorPostID: UUID
    let tagType: String
    let tagValue: String

    enum CodingKeys: String, CodingKey {
        case creatorPostID = "creator_post_id"
        case tagType = "tag_type"
        case tagValue = "tag_value"
    }
}

private struct MarketUpdateRow: Decodable {
    let id: UUID
    let updateType: String
    let sourceName: String
    let sourceURL: String
    let title: String
    let summary: String
    let pathivonTakeaway: String
    let imageURL: String?
    let publishedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case updateType = "update_type"
        case sourceName = "source_name"
        case sourceURL = "source_url"
        case title
        case summary
        case pathivonTakeaway = "pathivon_takeaway"
        case imageURL = "image_url"
        case publishedAt = "published_at"
    }
}

private struct MarketUpdateTagRow: Decodable, DashboardTagReadable {
    let marketUpdateID: UUID
    let tagType: String
    let tagValue: String

    enum CodingKeys: String, CodingKey {
        case marketUpdateID = "market_update_id"
        case tagType = "tag_type"
        case tagValue = "tag_value"
    }
}

private struct ProgramRow: Decodable {
    let name: String
}

private struct InstitutionProgramRow: Decodable {
    let programName: String
    let credentialLevel: Int
    let credentialTitle: String

    enum CodingKeys: String, CodingKey {
        case programName = "program_name"
        case credentialLevel = "credential_level"
        case credentialTitle = "credential_title"
    }
}

private struct InstitutionSecondaryPathRow: Decodable {
    let pathLabel: String
    let pathType: String
    let source: String

    enum CodingKeys: String, CodingKey {
        case pathLabel = "path_label"
        case pathType = "path_type"
        case source
    }
}

private struct OfficialMajorRow: Decodable {
    let majorName: String

    enum CodingKeys: String, CodingKey {
        case majorName = "major_name"
    }
}
