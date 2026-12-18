import Foundation

/// A campus forum. Member counts come from students who have joined.
struct CampusForum: Identifiable, Equatable {
    let id: UUID
    let name: String
    let slug: String
    let description: String
    let category: String
    let coverURL: URL?
    let featuredPrompt: String
    let featuredLabel: String
    let memberCount: Int
    let joined: Bool
    let lastActive: Date?

    var identifier: String { "huddle:\(slug)" }

    var memberLabel: String {
        switch memberCount {
        case 0: "No members yet"
        case 1: "1 member"
        default: "\(memberCount) members"
        }
    }

    var activityLabel: String {
        guard let lastActive else { return "No posts yet" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return "Active \(formatter.localizedString(for: lastActive, relativeTo: Date()))"
    }
}

/// A forum post shown without the author's name.
struct ForumPost: Identifiable, Equatable {
    let id: UUID
    let forumID: UUID
    let forumName: String
    let forumSlug: String
    let body: String
    let createdAt: Date?
    let isMine: Bool
    let likeCount: Int
    let likedByMe: Bool
    let commentCount: Int
    /// Kept off screen. Used only so Block can hide this author's posts.
    let authorID: UUID?
}

/// An anonymous comment or reply on a forum post.
struct ForumComment: Identifiable, Equatable {
    let id: UUID
    let postID: UUID
    let parentID: UUID?
    let body: String
    let createdAt: Date?
    let isMine: Bool
    /// Kept off screen. Used only so Block can hide this author's comments.
    let authorID: UUID?
}

/// Categories a student can choose when creating a forum.
enum ForumCategory {
    static let all = [
        "Campus life", "Music", "Gaming", "Arts", "Sports",
        "Food", "College experiences", "Hobbies"
    ]
}
