import Foundation
import os
import Supabase

extension SupabaseHuddleRepository {
    func loadForums() async throws -> [CampusForum] {
        let rows: [ForumDirectoryRow] = try await connectedClient()
            .rpc("forum_directory")
            .execute()
            .value
        return rows.map { $0.forum(coverBase: coverBaseURL) }
    }

    func loadForumHome() async throws -> [ForumPost] {
        let rows: [ForumFeedRow] = try await connectedClient()
            .rpc("forum_home_feed")
            .execute()
            .value
        return rows.map(\.post)
    }

    func loadForumPosts(forumID: UUID) async throws -> [ForumPost] {
        let forum = try await loadForums().first { $0.id == forumID }
        let rows: [ForumPostRow] = try await connectedClient()
            .rpc("forum_posts_for", params: ForumTarget(target: forumID))
            .execute()
            .value
        return rows.map { $0.post(name: forum?.name ?? "Forum", slug: forum?.slug ?? "") }
    }

    func loadForumComments(postID: UUID) async throws -> [ForumComment] {
        let rows: [ForumCommentRow] = try await connectedClient()
            .rpc("forum_comments_for", params: ForumTarget(target: postID))
            .execute()
            .value
        return rows.map(\.comment)
    }

    func createForum(name: String, description: String, category: String, openingQuestion: String, coverData: Data?) async throws -> UUID {
        let slug = ForumSlug.make(from: name)
        guard !slug.isEmpty else { throw ForumWriteError.invalidName }
        var coverPath: String?
        if let coverData, let userID = try await currentUserID() {
            let path = "\(userID.uuidString)/\(UUID().uuidString).jpg"
            do {
                try await connectedClient()
                    .storage
                    .from("forum-covers")
                    .upload(path, data: coverData, options: FileOptions(contentType: "image/jpeg"))
                coverPath = path
            } catch {
                repositoryLog.error("Forum cover stayed off the forum: \(error.localizedDescription, privacy: .public)")
            }
        }
        let created: ForumIDRow = try await connectedClient()
            .from("forums")
            .insert(ForumInsert(
                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                slug: slug,
                description: description.trimmingCharacters(in: .whitespacesAndNewlines),
                category: category,
                featuredPrompt: openingQuestion.trimmingCharacters(in: .whitespacesAndNewlines),
                featuredLabel: "Opening question",
                coverPath: coverPath
            ))
            .select("id")
            .single()
            .execute()
            .value
        return created.id
    }

    func joinForum(id: UUID) async throws {
        try await connectedClient().rpc("join_forum", params: ForumTarget(target: id)).execute()
    }

    func leaveForum(id: UUID) async throws {
        try await connectedClient().rpc("leave_forum", params: ForumTarget(target: id)).execute()
    }

    func createForumPost(forumID: UUID, body: String) async throws {
        guard let userID = try await currentUserID() else { throw HuddleRepositoryError.notSignedIn }
        try await connectedClient()
            .from("forum_posts")
            .insert(ForumPostInsert(forumID: forumID, authorID: userID, body: body))
            .execute()
    }

    func updateForumPost(id: UUID, body: String) async throws {
        try await connectedClient()
            .from("forum_posts")
            .update(ForumBodyUpdate(body: body))
            .eq("id", value: id.uuidString)
            .execute()
    }

    func deleteForumPost(id: UUID) async throws {
        try await connectedClient()
            .from("forum_posts")
            .delete()
            .eq("id", value: id.uuidString)
            .execute()
    }

    func setForumPostLiked(postID: UUID, liked: Bool) async throws {
        guard let userID = try await currentUserID() else { throw HuddleRepositoryError.notSignedIn }
        let client = try connectedClient()
        if liked {
            try await client
                .from("forum_likes")
                .insert(ForumLikeInsert(postID: postID, userID: userID))
                .execute()
        } else {
            try await client
                .from("forum_likes")
                .delete()
                .eq("post_id", value: postID.uuidString)
                .eq("user_id", value: userID.uuidString)
                .execute()
        }
    }

    func addForumComment(postID: UUID, parentID: UUID?, body: String) async throws {
        guard let userID = try await currentUserID() else { throw HuddleRepositoryError.notSignedIn }
        try await connectedClient()
            .from("forum_comments")
            .insert(ForumCommentInsert(postID: postID, parentID: parentID, authorID: userID, body: body))
            .execute()
    }

    func deleteForumComment(id: UUID) async throws {
        try await connectedClient()
            .from("forum_comments")
            .delete()
            .eq("id", value: id.uuidString)
            .execute()
    }

    func submitReport(subject: String, reason: String) async throws -> UUID {
        guard let userID = try await currentUserID() else { throw HuddleRepositoryError.notSignedIn }
        let trimmed = String(reason.prefix(2000))
        let created: ReportIDRow = try await connectedClient()
            .from("reports")
            .insert(ReportInsert(reporterID: userID, subject: subject, reason: trimmed))
            .select("id")
            .single()
            .execute()
            .value
        return created.id
    }

    func emailReport(id: UUID, subject: String, reason: String) async throws {
        let inbox = "huddle.together.app@gmail.com"
        guard let url = URL(string: "https://formsubmit.co/ajax/\(inbox)") else {
            throw URLError(.badURL)
        }
        let message = [
            "Report id: \(id.uuidString)",
            "What was reported: \(subject)",
            "Reason: \(reason)"
        ].joined(separator: "\n")
        let payload: [String: String] = [
            "_subject": "Huddle report: \(subject)",
            "_captcha": "false",
            "_template": "box",
            "message": message
        ]
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        if let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let success = body["success"] as? String, success.lowercased() == "false" {
                throw URLError(.cannotParseResponse)
            }
            if let success = body["success"] as? Bool, !success {
                throw URLError(.cannotParseResponse)
            }
        }
    }

    private var coverBaseURL: URL? {
        guard let project = try? SupabaseConfig.load().url else { return nil }
        return project.appendingPathComponent("storage/v1/object/public/forum-covers")
    }
}

enum ForumWriteError: LocalizedError {
    case invalidName

    var errorDescription: String? {
        switch self {
        case .invalidName:
            "Use a forum name with letters or numbers."
        }
    }
}

enum ForumSlug {
    /// Builds the huddle: identifier from a forum name.
    /// - Parameter name: The name typed by the student.
    /// - Returns: Lowercase letters and numbers, with no spaces.
    static func make(from name: String) -> String {
        name.lowercased().unicodeScalars.filter {
            CharacterSet.alphanumerics.contains($0)
        }.map(String.init).joined()
    }
}

private struct ForumTarget: Encodable {
    let target: UUID
}

private struct ForumDirectoryRow: Decodable {
    let id: UUID
    let name: String
    let slug: String
    let description: String
    let category: String
    let coverPath: String?
    let featuredPrompt: String
    let featuredLabel: String
    let memberCount: Int
    let joined: Bool
    let lastActive: String?

    enum CodingKeys: String, CodingKey {
        case id, name, slug, description, category, joined
        case coverPath = "cover_path"
        case featuredPrompt = "featured_prompt"
        case featuredLabel = "featured_label"
        case memberCount = "member_count"
        case lastActive = "last_active"
    }

    func forum(coverBase: URL?) -> CampusForum {
        let coverURL: URL? = {
            guard let coverPath, let coverBase else { return nil }
            return URL(string: coverBase.absoluteString + "/" + coverPath)
        }()
        return CampusForum(
            id: id,
            name: name,
            slug: slug,
            description: description,
            category: category,
            coverURL: coverURL,
            featuredPrompt: featuredPrompt,
            featuredLabel: featuredLabel,
            memberCount: memberCount,
            joined: joined,
            lastActive: lastActive.flatMap(HuddleTimestamp.date(from:))
        )
    }
}

private struct ForumFeedRow: Decodable {
    let id: UUID
    let forumID: UUID
    let forumName: String
    let forumSlug: String
    let body: String
    let createdAt: String
    let isMine: Bool
    let likeCount: Int
    let likedByMe: Bool
    let commentCount: Int
    let authorID: UUID?

    enum CodingKeys: String, CodingKey {
        case id, body
        case forumID = "forum_id"
        case forumName = "forum_name"
        case forumSlug = "forum_slug"
        case createdAt = "created_at"
        case isMine = "is_mine"
        case likeCount = "like_count"
        case likedByMe = "liked_by_me"
        case commentCount = "comment_count"
        case authorID = "author_id"
    }

    var post: ForumPost {
        ForumPost(
            id: id,
            forumID: forumID,
            forumName: forumName,
            forumSlug: forumSlug,
            body: body,
            createdAt: HuddleTimestamp.date(from: createdAt),
            isMine: isMine,
            likeCount: likeCount,
            likedByMe: likedByMe,
            commentCount: commentCount,
            authorID: authorID
        )
    }
}

private struct ForumPostRow: Decodable {
    let id: UUID
    let forumID: UUID
    let body: String
    let createdAt: String
    let isMine: Bool
    let likeCount: Int
    let likedByMe: Bool
    let commentCount: Int
    let authorID: UUID?

    enum CodingKeys: String, CodingKey {
        case id, body
        case forumID = "forum_id"
        case createdAt = "created_at"
        case isMine = "is_mine"
        case likeCount = "like_count"
        case likedByMe = "liked_by_me"
        case commentCount = "comment_count"
        case authorID = "author_id"
    }

    func post(name: String, slug: String) -> ForumPost {
        ForumPost(
            id: id,
            forumID: forumID,
            forumName: name,
            forumSlug: slug,
            body: body,
            createdAt: HuddleTimestamp.date(from: createdAt),
            isMine: isMine,
            likeCount: likeCount,
            likedByMe: likedByMe,
            commentCount: commentCount,
            authorID: authorID
        )
    }
}

private struct ForumCommentRow: Decodable {
    let id: UUID
    let postID: UUID
    let parentID: UUID?
    let body: String
    let createdAt: String
    let isMine: Bool
    let authorID: UUID?

    enum CodingKeys: String, CodingKey {
        case id, body
        case postID = "post_id"
        case parentID = "parent_id"
        case createdAt = "created_at"
        case isMine = "is_mine"
        case authorID = "author_id"
    }

    var comment: ForumComment {
        ForumComment(
            id: id,
            postID: postID,
            parentID: parentID,
            body: body,
            createdAt: HuddleTimestamp.date(from: createdAt),
            isMine: isMine,
            authorID: authorID
        )
    }
}

private struct ForumInsert: Encodable {
    let name: String
    let slug: String
    let description: String
    let category: String
    let featuredPrompt: String
    let featuredLabel: String
    let coverPath: String?

    enum CodingKeys: String, CodingKey {
        case name, slug, description, category
        case featuredPrompt = "featured_prompt"
        case featuredLabel = "featured_label"
        case coverPath = "cover_path"
    }
}

private struct ForumIDRow: nonisolated Decodable {
    let id: UUID
}

private struct ForumPostInsert: Encodable {
    let forumID: UUID
    let authorID: UUID
    let body: String

    enum CodingKeys: String, CodingKey {
        case body
        case forumID = "forum_id"
        case authorID = "author_id"
    }
}

private struct ForumBodyUpdate: Encodable {
    let body: String
    let updatedAt: String

    enum CodingKeys: String, CodingKey {
        case body
        case updatedAt = "updated_at"
    }

    init(body: String) {
        self.body = body
        updatedAt = ISO8601DateFormatter().string(from: Date())
    }
}

private struct ForumLikeInsert: Encodable {
    let postID: UUID
    let userID: UUID

    enum CodingKeys: String, CodingKey {
        case postID = "post_id"
        case userID = "user_id"
    }
}

private struct ForumCommentInsert: Encodable {
    let postID: UUID
    let parentID: UUID?
    let authorID: UUID
    let body: String

    enum CodingKeys: String, CodingKey {
        case body
        case postID = "post_id"
        case parentID = "parent_id"
        case authorID = "author_id"
    }
}

private struct ReportIDRow: nonisolated Decodable {
    let id: UUID
}

private struct ReportInsert: Encodable {
    let reporterID: UUID
    let subject: String
    let reason: String

    enum CodingKeys: String, CodingKey {
        case subject, reason
        case reporterID = "reporter_id"
    }
}
