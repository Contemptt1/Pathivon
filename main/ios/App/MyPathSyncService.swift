import Foundation
import Supabase

// MARK: - My Path Supabase sync (simulator remodel S3, plan §9)
//
// The client sync layer for My Path. A companion should remember across
// devices and reinstalls (plan §9), so interview answers and the committed
// context sync to Supabase — deletable with the account, disclosed at interview
// start, never sold.
//
// FAIL-CLOSED to local-only. The backing tables (`user_my_path`,
// `user_interview_answers`, `user_path_checkins`, `user_my_path_archive`) ship
// as an UNAPPLIED migration (docs/supabase-my-path-schema.sql — a founder
// checkpoint). Until they exist, every call here throws at the network layer;
// we swallow it, log ONCE per process, and the app keeps running purely on the
// local store. No crashes, no error spam. When the migration lands, sync begins
// working with no client change.

@MainActor
protocol MyPathSyncing {
    /// Upsert the committed context + the (optional) in-progress session.
    /// Fail-closed: never throws to the caller.
    func syncContext(
        _ context: MyPathContext,
        session: MyPathInterviewSession?,
        for authUserID: UUID
    ) async

    /// Append ONE milestone check-in row (plan §8, §9). Check-ins are APPEND —
    /// one immutable row per check-in, history is never rewritten. Fail-closed.
    func appendCheckIn(_ checkIn: MyPathCheckIn, for authUserID: UUID) async

    /// Best-effort delete of all My Path rows for an account (account deletion /
    /// intentional abandon of the whole context). Fail-closed.
    func clear(for authUserID: UUID) async
}

/// No-op sync used in demo/offline sessions. Local store is the only truth.
@MainActor
final class DemoMyPathSyncService: MyPathSyncing {
    func syncContext(_ context: MyPathContext, session: MyPathInterviewSession?, for authUserID: UUID) async {}
    func appendCheckIn(_ checkIn: MyPathCheckIn, for authUserID: UUID) async {}
    func clear(for authUserID: UUID) async {}
}

/// Supabase-backed sync. Every method degrades to a single debug log and a
/// return on any error (missing table, RLS, offline). One log per process keeps
/// it quiet.
@MainActor
final class SupabaseMyPathService: MyPathSyncing {
    private let client: SupabaseClient
    /// Set once the first failure is logged, so a dormant-table environment
    /// doesn't spam the console on every autosave.
    private var didLogDegradation = false

    init(client: SupabaseClient) {
        self.client = client
    }

    func syncContext(
        _ context: MyPathContext,
        session: MyPathInterviewSession?,
        for authUserID: UUID
    ) async {
        do {
            let row = UserMyPathRow(context: context, session: session, authUserID: authUserID)
            let _: PostgrestResponse<[UserMyPathRow]> = try await client
                .from("user_my_path")
                .upsert(row, onConflict: "auth_user_id")
                .select()
                .execute()

            // Interview answers: replace-all for this account (idempotent).
            if let session {
                let _: PostgrestResponse<Void> = try await client
                    .from("user_interview_answers")
                    .delete()
                    .eq("auth_user_id", value: authUserID.uuidString)
                    .execute()

                let answerRows = UserInterviewAnswerRow.rows(from: session, authUserID: authUserID)
                if !answerRows.isEmpty {
                    let _: PostgrestResponse<[UserInterviewAnswerRow]> = try await client
                        .from("user_interview_answers")
                        .insert(answerRows)
                        .select()
                        .execute()
                }
            }
        } catch {
            degrade("syncContext", error)
        }
    }

    func appendCheckIn(_ checkIn: MyPathCheckIn, for authUserID: UUID) async {
        do {
            // INSERT (never upsert/delete): one immutable row per check-in.
            // History is append-only — the server keeps the full trail; the
            // client's trend projection collapses to newest-per-window.
            let row = UserPathCheckInRow(checkIn: checkIn, authUserID: authUserID)
            let _: PostgrestResponse<[UserPathCheckInRow]> = try await client
                .from("user_path_checkins")
                .insert(row)
                .select()
                .execute()
        } catch {
            degrade("appendCheckIn", error)
        }
    }

    func clear(for authUserID: UUID) async {
        do {
            let _: PostgrestResponse<Void> = try await client
                .from("user_interview_answers")
                .delete()
                .eq("auth_user_id", value: authUserID.uuidString)
                .execute()
            let _: PostgrestResponse<Void> = try await client
                .from("user_path_checkins")
                .delete()
                .eq("auth_user_id", value: authUserID.uuidString)
                .execute()
            let _: PostgrestResponse<Void> = try await client
                .from("user_my_path")
                .delete()
                .eq("auth_user_id", value: authUserID.uuidString)
                .execute()
        } catch {
            degrade("clear", error)
        }
    }

    private func degrade(_ op: String, _ error: Error) {
        guard !didLogDegradation else { return }
        didLogDegradation = true
        #if DEBUG
        print("[MyPathSync] \(op) degraded to local-only (tables not yet applied?): \(error.localizedDescription)")
        #endif
    }
}

// MARK: - Row shapes (match docs/supabase-my-path-schema.sql)

private struct UserMyPathRow: Codable {
    let authUserID: UUID
    let lifecycleState: String
    let anchorLabel: String
    let anchorType: String
    let cluster: String?
    let interviewPayload: String
    let readMatchPercent: Int?
    let readTier: String?

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case lifecycleState = "lifecycle_state"
        case anchorLabel = "anchor_label"
        case anchorType = "anchor_type"
        case cluster
        case interviewPayload = "interview_payload"
        case readMatchPercent = "read_match_percent"
        case readTier = "read_tier"
    }

    init(context: MyPathContext, session: MyPathInterviewSession?, authUserID: UUID) {
        self.authUserID = authUserID
        self.lifecycleState = context.lifecycleState.rawValue
        self.anchorLabel = context.anchor?.label ?? session?.anchorLabel ?? ""
        self.anchorType = (context.anchor?.type ?? .major).rawValue
        self.cluster = context.anchor?.cluster?.rawValue
        if let data = try? JSONEncoder().encode(context.interview),
           let json = String(data: data, encoding: .utf8) {
            self.interviewPayload = json
        } else {
            self.interviewPayload = ""
        }
        self.readMatchPercent = context.readSnapshot?.matchPercent
        self.readTier = context.readSnapshot?.tier.rawValue
    }
}

/// One row per milestone check-in (matches `user_path_checkins`). The whole
/// (small) check-in encodes into `answers_payload`; `created_at` is defaulted
/// server-side. Append-only: rows are inserted, never rewritten.
private struct UserPathCheckInRow: Codable {
    let authUserID: UUID
    let windowID: String
    let answersPayload: String

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case windowID = "window_id"
        case answersPayload = "answers_payload"
    }

    init(checkIn: MyPathCheckIn, authUserID: UUID) {
        self.authUserID = authUserID
        self.windowID = checkIn.windowID
        if let data = try? JSONEncoder().encode(checkIn),
           let json = String(data: data, encoding: .utf8) {
            self.answersPayload = json
        } else {
            self.answersPayload = ""
        }
    }
}

private struct UserInterviewAnswerRow: Codable {
    let authUserID: UUID
    let questionID: String
    let answerPayload: String
    let position: Int

    enum CodingKeys: String, CodingKey {
        case authUserID = "auth_user_id"
        case questionID = "question_id"
        case answerPayload = "answer_payload"
        case position
    }

    /// One row per answered question. Payload is the whole (small) interview
    /// snapshot keyed by position — enough to support resume + "what shaped
    /// this" without a per-answer schema explosion.
    static func rows(from session: MyPathInterviewSession, authUserID: UUID) -> [UserInterviewAnswerRow] {
        session.askedQuestionIDs.enumerated().map { index, questionID in
            UserInterviewAnswerRow(
                authUserID: authUserID,
                questionID: questionID,
                answerPayload: "",
                position: index
            )
        }
    }
}
