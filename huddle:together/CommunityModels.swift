import Foundation

/// A Huddle stored in Supabase, with a member count counted from real memberships.
struct CampusHuddle: Identifiable, Equatable {
    let id: String
    let name: String
    let description: String
    let icon: String
    let interests: [String]
    let memberCount: Int
    let joined: Bool

    var memberLabel: String {
        switch memberCount {
        case 0: "No members yet"
        case 1: "1 member"
        default: "\(memberCount) members"
        }
    }
}

/// A message from a Huddle the signed-in student has joined.
struct HuddleUpdate: Identifiable, Equatable {
    let id: UUID
    let huddleID: String
    let huddleName: String
    let authorName: String
    let text: String
    let createdAt: Date?
}

/// An editorial question written by Huddle. Replies, when present, come from real students.
struct StarterPrompt: Identifiable, Equatable {
    let id: String
    let title: String
    let body: String
    let category: String
    let hashtag: String
    var responses: [StarterResponse]

    var replyLabel: String {
        switch responses.count {
        case 0: "No replies yet"
        case 1: "1 reply"
        default: "\(responses.count) replies"
        }
    }

    /// The same questions seeded in Supabase. Used only when that table is not installed yet.
    static let bundled: [StarterPrompt] = [
        StarterPrompt(id: "campus-small-thing", title: "A small campus moment", body: "What is one small thing that made campus feel a little more like yours?", category: "Campus life", hashtag: "#campuslife", responses: []),
        StarterPrompt(id: "campus-quiet-hour", title: "A quiet hour", body: "Where do you go when you want a quiet hour between classes?", category: "Campus life", hashtag: "#campuslife", responses: []),
        StarterPrompt(id: "college-first-week", title: "First-week advice", body: "What is something you wish you had known during your first week?", category: "College experiences", hashtag: "#college", responses: []),
        StarterPrompt(id: "college-surprise", title: "A surprise", body: "What class, club, or moment surprised you after you arrived?", category: "College experiences", hashtag: "#college", responses: []),
        StarterPrompt(id: "music-semester-song", title: "This semester's song", body: "What song feels like this semester for you?", category: "Music", hashtag: "#music", responses: []),
        StarterPrompt(id: "music-walking", title: "Walking music", body: "What do you play when you are walking across campus?", category: "Music", hashtag: "#music", responses: []),
        StarterPrompt(id: "sports-playing-watching", title: "Playing or watching", body: "Are you playing, watching, or both this season?", category: "Sports", hashtag: "#sports", responses: []),
        StarterPrompt(id: "sports-weeknight", title: "Worth staying out", body: "What game would you show up for, even on a weeknight?", category: "Sports", hashtag: "#sports", responses: []),
        StarterPrompt(id: "food-reliable-meal", title: "The reliable meal", body: "What campus meal can you count on when the day runs long?", category: "Food", hashtag: "#food", responses: []),
        StarterPrompt(id: "food-craving", title: "This week's craving", body: "What are you cooking, picking up, or craving this week?", category: "Food", hashtag: "#food", responses: []),
        StarterPrompt(id: "hobby-try-together", title: "Try it together", body: "What have you been wanting to try if someone else was up for it?", category: "Hobbies", hashtag: "#hobbies", responses: []),
        StarterPrompt(id: "hobby-learning", title: "Learning out loud", body: "What hobby would you pick up if someone else was learning too?", category: "Hobbies", hashtag: "#hobbies", responses: [])
    ]
}

/// A real student's reply to an editorial prompt.
struct StarterResponse: Identifiable, Equatable {
    let id: UUID
    let authorName: String
    let body: String
    let createdAt: Date?
    let isMine: Bool
    /// Kept off screen when the name is hidden. Used only for Block.
    let authorID: UUID?
}

/// Interest labels used to browse Huddles. A label is not a community by itself.
enum HuddleCategory {
    static let all = [
        "Sports", "Music", "Arts", "Dance", "Gaming", "Food",
        "Books", "Outdoors", "Travel", "Film & TV", "Just Exploring"
    ]
}
