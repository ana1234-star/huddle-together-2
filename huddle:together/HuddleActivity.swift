import Foundation
import Supabase

/// One message inside a Huddle the student has joined.
struct HuddleMessage: Identifiable, Equatable {
    let id: UUID
    let authorName: String
    let text: String
    let createdAt: Date?
    let isMine: Bool
    /// The account that sent the message. Nil after that account is deleted.
    let authorID: UUID?
}

/// An anonymous answer that is old enough to leave its Huddle.
struct HuddlePromptResponse: Identifiable, Equatable {
    let id: UUID
    let huddleID: String
    var huddleName: String
    let promptText: String
    let body: String
    let promptDate: String
    let createdAt: Date?
    let isMine: Bool
    let likeCount: Int
    let likedByMe: Bool
    let replyCount: Int
    /// Kept off screen for released responses. Used only for Block.
    let authorID: UUID?
}

/// A reply on an anonymous Huddle response. The author name stays off screen.
struct HuddlePromptReply: Identifiable, Equatable {
    let id: UUID
    let body: String
    let createdAt: Date?
    let isMine: Bool
    /// Kept off screen. Used only so Block can hide this author's replies.
    let authorID: UUID?
}

/// Real votes for one Huddle during the current week.
struct HuddleVoteTotal: Equatable {
    let huddleID: String
    let voteCount: Int
    let voted: Bool
}

/// The question a Huddle shows for one calendar day.
enum HuddleDailyPrompt {
    private static let questions = [
        "What's something you've been wanting to try?",
        "What's a song you've had on repeat?",
        "What's one thing you enjoy about college?",
        "What's something new you learned recently?",
        "Where do you go when you want a quiet hour?",
        "What campus meal can you count on?",
        "What would you do if one other person was up for it?",
        "What are you looking forward to this week?"
    ]

    /// Picks today's question for one Huddle. The same Huddle gets the same question all day.
    /// - Parameter huddleID: The Huddle id.
    /// - Returns: The question text.
    static func question(for huddleID: String) -> String {
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 1
        let nameValue = huddleID.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return questions[(day + nameValue) % questions.count]
    }
}

/// Calendar stamps stored beside prompt responses and weekly votes.
enum HuddleCalendarDay {
    /// The local calendar day as `yyyy-MM-dd`.
    /// - Parameter date: The moment to stamp. The default is now.
    /// - Returns: The day string.
    static func stamp(_ date: Date = Date()) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Monday of the current week, as `yyyy-MM-dd`.
    /// - Returns: The week stamp used for one vote.
    static func weekStart() -> String {
        let calendar = Calendar.current
        let weekday = calendar.component(.weekday, from: Date())
        let daysFromMonday = (weekday + 5) % 7
        let start = calendar.date(byAdding: .day, value: -daysFromMonday, to: calendar.startOfDay(for: Date())) ?? Date()
        return stamp(start)
    }
}

/// Reads a `huddle://huddle/<id>` invite.
enum HuddleInvite {
    /// The shareable link for one Huddle.
    /// - Parameter huddleID: The Huddle id.
    /// - Returns: A link the app can open.
    static func link(for huddleID: String) -> String {
        "huddle://huddle/\(huddleID)"
    }

    /// Pulls a Huddle id out of an invite link or a typed id.
    /// - Parameters:
    ///   - raw: The pasted link or Huddle id.
    ///   - huddles: Known Huddles, used when the text is a name.
    /// - Returns: The Huddle id, or nil when nothing matches.
    static func id(from raw: String, huddles: [CampusHuddle] = []) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let url = URL(string: trimmed), let huddleID = id(from: url) {
            return huddleID
        }
        return huddles.first {
            $0.id.caseInsensitiveCompare(trimmed) == .orderedSame
                || $0.name.caseInsensitiveCompare(trimmed) == .orderedSame
        }?.id
    }

    /// Pulls a Huddle id out of an opened URL.
    /// - Parameter url: The URL the app received.
    /// - Returns: The Huddle id, or nil when the URL is not an invite.
    static func id(from url: URL) -> String? {
        guard url.scheme == "huddle" else { return nil }
        let pieces = url.path.split(separator: "/").map(String.init)
        if url.host == "huddle" {
            return pieces.first
        }
        return pieces.first
    }
}

extension SupabaseHuddleRepository {
    func loadHuddleMessages(huddleID: String) async throws -> [HuddleMessage] {
        let userID = try await currentUserID()
        let blocked = (try? await blockedAuthorIDs()) ?? []
        let rows: [ActivityMessageRow] = try await connectedClient()
            .from("messages")
            .select("id,author_id,author_name,text,created_at")
            .eq("huddle_id", value: huddleID)
            .order("created_at")
            .execute()
            .value
        return rows.compactMap { row in
            guard let id = UUID(uuidString: row.id) else { return nil }
            return HuddleMessage(
                id: id,
                authorName: row.authorName,
                text: row.text,
                createdAt: HuddleTimestamp.date(from: row.createdAt),
                isMine: row.authorID == userID,
                authorID: row.authorID
            )
        }.filter { message in
            guard let authorID = message.authorID else { return true }
            return !blocked.contains(authorID)
        }
    }

    func sendHuddleMessage(huddleID: String, text: String) async throws {
        guard let userID = try await currentUserID() else { throw HuddleRepositoryError.notSignedIn }
        let authorName = try await displayName(for: userID)
        let row = ActivityMessageInsert(
            id: UUID(),
            huddleID: huddleID,
            authorID: userID,
            authorName: authorName,
            text: text
        )
        try await connectedClient().from("messages").insert(row).execute()
    }

    func updateHuddleMessage(id: UUID, text: String) async throws {
        try await connectedClient()
            .from("messages")
            .update(ActivityTextUpdate(text: text))
            .eq("id", value: id.uuidString)
            .execute()
    }

    func deleteHuddleMessage(id: UUID) async throws {
        try await connectedClient()
            .from("messages")
            .delete()
            .eq("id", value: id.uuidString)
            .execute()
    }

    func loadReleasedPromptResponses() async throws -> [HuddlePromptResponse] {
        let userID = try await currentUserID()
        let blocked = (try? await blockedAuthorIDs()) ?? []
        let today = HuddleCalendarDay.stamp()
        let rows: [PromptResponseRow] = try await connectedClient()
            .from("huddle_prompt_responses")
            .select("id,huddle_id,author_id,prompt_text,body,prompt_date,created_at")
            .order("created_at", ascending: false)
            .execute()
            .value
        let likes: [PromptLikeRow] = try await connectedClient()
            .from("huddle_response_likes")
            .select("response_id,user_id")
            .execute()
            .value
        let replies: [PromptReplyLinkRow] = try await connectedClient()
            .from("huddle_response_replies")
            .select("response_id")
            .execute()
            .value
        return rows.compactMap { row in
            guard row.promptDate < today, let id = row.id else { return nil }
            let responseLikes = likes.filter { $0.responseID == id }
            let replyCount = replies.filter { $0.responseID == id }.count
            return HuddlePromptResponse(
                id: id,
                huddleID: row.huddleID,
                huddleName: row.huddleID,
                promptText: row.promptText,
                body: row.body,
                promptDate: row.promptDate,
                createdAt: HuddleTimestamp.date(from: row.createdAt),
                isMine: row.authorID == userID,
                likeCount: responseLikes.count,
                likedByMe: responseLikes.contains { $0.userID == userID },
                replyCount: replyCount,
                authorID: row.authorID
            )
        }.filter { response in
            guard let authorID = response.authorID else { return true }
            return !blocked.contains(authorID)
        }
    }

    func myPromptResponse(huddleID: String) async throws -> HuddlePromptResponse? {
        guard let userID = try await currentUserID() else { throw HuddleRepositoryError.notSignedIn }
        let rows: [PromptResponseRow] = try await connectedClient()
            .from("huddle_prompt_responses")
            .select("id,huddle_id,author_id,prompt_text,body,prompt_date,created_at")
            .eq("huddle_id", value: huddleID)
            .eq("author_id", value: userID.uuidString)
            .eq("prompt_date", value: HuddleCalendarDay.stamp())
            .limit(1)
            .execute()
            .value
        guard let row = rows.first, let id = row.id else { return nil }
        return HuddlePromptResponse(
            id: id,
            huddleID: row.huddleID,
            huddleName: row.huddleID,
            promptText: row.promptText,
            body: row.body,
            promptDate: row.promptDate,
            createdAt: HuddleTimestamp.date(from: row.createdAt),
            isMine: true,
            likeCount: 0,
            likedByMe: false,
            replyCount: 0,
            authorID: userID
        )
    }

    func savePromptResponse(huddleID: String, promptText: String, body: String) async throws {
        guard let userID = try await currentUserID() else { throw HuddleRepositoryError.notSignedIn }
        let row = PromptResponseInsert(
            huddleID: huddleID,
            authorID: userID,
            promptDate: HuddleCalendarDay.stamp(),
            promptText: promptText,
            body: body
        )
        try await connectedClient().from("huddle_prompt_responses").insert(row).execute()
    }

    func updatePromptResponse(id: UUID, body: String) async throws {
        try await connectedClient()
            .from("huddle_prompt_responses")
            .update(ActivityBodyUpdate(body: body))
            .eq("id", value: id.uuidString)
            .execute()
    }

    func deletePromptResponse(id: UUID) async throws {
        try await connectedClient()
            .from("huddle_prompt_responses")
            .delete()
            .eq("id", value: id.uuidString)
            .execute()
    }

    func setPromptResponseLiked(id: UUID, liked: Bool) async throws {
        guard let userID = try await currentUserID() else { throw HuddleRepositoryError.notSignedIn }
        let client = try connectedClient()
        if liked {
            try await client
                .from("huddle_response_likes")
                .insert(PromptLikeInsert(responseID: id, userID: userID))
                .execute()
        } else {
            try await client
                .from("huddle_response_likes")
                .delete()
                .eq("response_id", value: id.uuidString)
                .eq("user_id", value: userID.uuidString)
                .execute()
        }
    }

    func loadPromptReplies(responseID: UUID) async throws -> [HuddlePromptReply] {
        let userID = try await currentUserID()
        let blocked = (try? await blockedAuthorIDs()) ?? []
        let rows: [PromptReplyRow] = try await connectedClient()
            .from("huddle_response_replies")
            .select("id,author_id,body,created_at")
            .eq("response_id", value: responseID.uuidString)
            .order("created_at")
            .execute()
            .value
        return rows.compactMap { row in
            guard let id = row.id else { return nil }
            return HuddlePromptReply(
                id: id,
                body: row.body,
                createdAt: HuddleTimestamp.date(from: row.createdAt),
                isMine: row.authorID == userID,
                authorID: row.authorID
            )
        }.filter { reply in
            guard let authorID = reply.authorID else { return true }
            return !blocked.contains(authorID)
        }
    }

    func addPromptReply(responseID: UUID, body: String) async throws {
        guard let userID = try await currentUserID() else { throw HuddleRepositoryError.notSignedIn }
        let row = PromptReplyInsert(responseID: responseID, authorID: userID, body: body)
        try await connectedClient().from("huddle_response_replies").insert(row).execute()
    }

    func updatePromptReply(id: UUID, body: String) async throws {
        try await connectedClient()
            .from("huddle_response_replies")
            .update(ActivityBodyUpdate(body: body))
            .eq("id", value: id.uuidString)
            .execute()
    }

    func deletePromptReply(id: UUID) async throws {
        try await connectedClient()
            .from("huddle_response_replies")
            .delete()
            .eq("id", value: id.uuidString)
            .execute()
    }

    func loadWeekVotes() async throws -> [HuddleVoteTotal] {
        let rows: [WeekResultRow] = try await connectedClient()
            .rpc("huddle_week_results", params: WeekTarget(target: HuddleCalendarDay.weekStart()))
            .execute()
            .value
        return rows.map {
            HuddleVoteTotal(huddleID: $0.huddleID, voteCount: $0.voteCount, voted: $0.voted)
        }
    }

    func voteForHuddle(id: String) async throws {
        guard let userID = try await currentUserID() else { throw HuddleRepositoryError.notSignedIn }
        let row = WeekVoteWrite(weekStart: HuddleCalendarDay.weekStart(), voterID: userID, huddleID: id)
        try await connectedClient()
            .from("huddle_week_votes")
            .upsert(row, onConflict: "week_start,voter_id")
            .execute()
    }

    func updateForumComment(id: UUID, body: String) async throws {
        try await connectedClient()
            .from("forum_comments")
            .update(ActivityBodyUpdate(body: body))
            .eq("id", value: id.uuidString)
            .execute()
    }

    /// The username stored on the profile, used as the name inside a Huddle.
    /// - Parameter userID: The signed-in user.
    /// - Returns: The username, or "Student" when the profile has none.
    private func displayName(for userID: UUID) async throws -> String {
        let rows: [ActivityNameRow] = try await connectedClient()
            .from("profiles")
            .select("username")
            .eq("id", value: userID.uuidString)
            .limit(1)
            .execute()
            .value
        guard ProfileExtrasStore.showsNameInHuddles(for: userID) else { return "Anonymous" }
        let name = rows.first?.username.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? "Student" : name
    }
}

private struct ActivityMessageRow: Decodable {
    let id: String
    let authorID: UUID?
    let authorName: String
    let text: String
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, text
        case authorID = "author_id"
        case authorName = "author_name"
        case createdAt = "created_at"
    }
}

private struct ActivityMessageInsert: Encodable {
    let id: UUID
    let huddleID: String
    let authorID: UUID
    let authorName: String
    let text: String

    enum CodingKeys: String, CodingKey {
        case id, text
        case huddleID = "huddle_id"
        case authorID = "author_id"
        case authorName = "author_name"
    }
}

private struct ActivityTextUpdate: Encodable {
    let text: String
}

private struct ActivityBodyUpdate: Encodable {
    let body: String
}

private struct ActivityNameRow: Decodable {
    let username: String
}

private struct PromptResponseRow: Decodable {
    let id: UUID?
    let huddleID: String
    let authorID: UUID?
    let promptText: String
    let body: String
    let promptDate: String
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, body
        case huddleID = "huddle_id"
        case authorID = "author_id"
        case promptText = "prompt_text"
        case promptDate = "prompt_date"
        case createdAt = "created_at"
    }
}

private struct PromptResponseInsert: Encodable {
    let huddleID: String
    let authorID: UUID
    let promptDate: String
    let promptText: String
    let body: String

    enum CodingKeys: String, CodingKey {
        case body
        case huddleID = "huddle_id"
        case authorID = "author_id"
        case promptDate = "prompt_date"
        case promptText = "prompt_text"
    }
}

private struct PromptLikeRow: Decodable {
    let responseID: UUID
    let userID: UUID?

    enum CodingKeys: String, CodingKey {
        case responseID = "response_id"
        case userID = "user_id"
    }
}

private struct PromptLikeInsert: Encodable {
    let responseID: UUID
    let userID: UUID

    enum CodingKeys: String, CodingKey {
        case responseID = "response_id"
        case userID = "user_id"
    }
}

private struct PromptReplyLinkRow: Decodable {
    let responseID: UUID

    enum CodingKeys: String, CodingKey {
        case responseID = "response_id"
    }
}

private struct PromptReplyRow: Decodable {
    let id: UUID?
    let authorID: UUID?
    let body: String
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, body
        case authorID = "author_id"
        case createdAt = "created_at"
    }
}

private struct PromptReplyInsert: Encodable {
    let responseID: UUID
    let authorID: UUID
    let body: String

    enum CodingKeys: String, CodingKey {
        case body
        case responseID = "response_id"
        case authorID = "author_id"
    }
}

private struct WeekTarget: Encodable {
    let target: String
}

private struct WeekResultRow: Decodable {
    let huddleID: String
    let voteCount: Int
    let voted: Bool

    enum CodingKeys: String, CodingKey {
        case voted
        case huddleID = "huddle_id"
        case voteCount = "vote_count"
    }
}

private struct WeekVoteWrite: Encodable {
    let weekStart: String
    let voterID: UUID
    let huddleID: String

    enum CodingKeys: String, CodingKey {
        case weekStart = "week_start"
        case voterID = "voter_id"
        case huddleID = "huddle_id"
    }
}
