import Foundation

/// Bottom tabs. Home is the personal feed; Discover is campus forums.
enum AppTab: String, Codable, CaseIterable, Hashable {
    case home
    case discover
    case huddles
    case profile

    var title: String {
        switch self {
        case .home: "Home"
        case .discover: "Discover"
        case .huddles: "Huddles"
        case .profile: "Profile"
        }
    }

    var symbolName: String {
        switch self {
        case .home: "house"
        case .discover: "safari"
        case .huddles: "bubble.left.and.bubble.right"
        case .profile: "person"
        }
    }
}

/// A school that accepts a `.edu` address.
struct University: Codable, Hashable, Identifiable {
    var id: UUID
    var name: String
    var emailDomain: String
}

/// Which alerts the student wants. Push delivery can attach to these flags later.
struct NoticeSettings: Codable, Hashable {
    var comments: Bool = true
    var huddleActivity: Bool = true
    var dailyPrompts: Bool = true
    var invitations: Bool = true
    var communityUpdates: Bool = true
    var inactivityReminders: Bool = false
}

/// A student account. The public profile and the private login live together until a server splits them.
struct StudentAccount: Codable, Hashable, Identifiable {
    var id: UUID
    var email: String
    var passwordHash: String
    var isEmailVerified: Bool
    var verificationCode: String?
    var universityID: UUID
    var firstName: String
    var username: String
    var bio: String
    var interests: [String]
    var profileImageData: Data?
    var answers: [String: String]
    var hasFinishedOnboarding: Bool
    var huddleNameVisible: Bool
    var noticeSettings: NoticeSettings
    var createdAt: Date
}

/// A large campus forum. Joining does not need approval.
struct CampusForum: Codable, Hashable, Identifiable {
    var id: UUID
    var universityID: UUID
    var name: String
    var summary: String
    var category: String
    var hashtag: String
    var creatorID: UUID
    var coverImageData: Data?
    var coverAssetName: String?
    var createdAt: Date
}

/// A small interest group. Membership stays capped so it feels closer than a forum.
struct HuddleGroup: Codable, Hashable, Identifiable {
    var id: UUID
    var universityID: UUID
    var name: String
    var summary: String
    var category: String
    var tags: [String]
    var memberLimit: Int
    var createdAt: Date
}

struct ForumMembership: Codable, Hashable, Identifiable {
    var id: UUID
    var forumID: UUID
    var studentID: UUID
    var isCreator: Bool
    var joinedAt: Date
}

struct HuddleMembership: Codable, Hashable, Identifiable {
    var id: UUID
    var huddleID: UUID
    var studentID: UUID
    var joinedAt: Date
}

/// Where a post lives. Prompt shares are yesterday's huddle answers released to Home.
enum PostOrigin: String, Codable, Hashable {
    case forum
    case huddle
    case promptShare
}

/// A post. `authorID` stays on the account for reports even when the feed shows an anonymous student. Editorial prompts are not tied to a student.
struct CommunityPost: Codable, Hashable, Identifiable {
    var id: UUID
    var authorID: UUID
    var origin: PostOrigin
    var forumID: UUID?
    var huddleID: UUID?
    var promptResponseID: UUID?
    var body: String
    var imageData: Data?
    var imageAssetName: String?
    var isAnonymous: Bool
    var isAnnouncement: Bool
    /// A campus-written prompt. It is not a student, and it has no likes or replies until real students add them.
    var isEditorial: Bool = false
    var createdAt: Date
}

struct PostLike: Codable, Hashable, Identifiable {
    var id: UUID
    var postID: UUID
    var studentID: UUID
}

struct PostComment: Codable, Hashable, Identifiable {
    var id: UUID
    var postID: UUID
    var parentID: UUID?
    var authorID: UUID
    var body: String
    var isAnonymous: Bool
    var createdAt: Date
}

struct DailyPrompt: Codable, Hashable, Identifiable {
    var id: UUID
    var huddleID: UUID
    var question: String
    var day: Date
}

struct PromptResponse: Codable, Hashable, Identifiable {
    var id: UUID
    var promptID: UUID
    var authorID: UUID
    var body: String
    var createdAt: Date
}

struct WeeklyChallenge: Codable, Hashable, Identifiable {
    var id: UUID
    var title: String
    var question: String
    var huddleIDs: [UUID]
    var weekOf: Date
}

struct ChallengeResponse: Codable, Hashable, Identifiable {
    var id: UUID
    var challengeID: UUID
    var authorID: UUID
    var body: String
    var voterIDs: [UUID]
}

struct HuddleInvite: Codable, Hashable, Identifiable {
    var id: UUID
    var huddleID: UUID
    var code: String
    var createdBy: UUID
    var createdAt: Date
}

enum NoticeKind: String, Codable, Hashable {
    case comment
    case huddle
    case prompt
    case invitation
    case update
    case inactivity
}

struct CampusNotice: Codable, Hashable, Identifiable {
    var id: UUID
    var studentID: UUID
    var kind: NoticeKind
    var title: String
    var body: String
    var isRead: Bool
    var createdAt: Date
}

enum ReportTarget: String, Codable, Hashable {
    case post
    case comment
    case forum
    case huddle
}

struct ContentReport: Codable, Hashable, Identifiable {
    var id: UUID
    var reporterID: UUID
    var target: ReportTarget
    var targetID: UUID
    var reason: String
    var createdAt: Date
}

/// The whole campus graph. A database can store each array as its own table.
struct CommunitySnapshot: Codable {
    static let currentSchema = 3

    var schemaVersion: Int
    var selectedTab: AppTab
    var sessionStudentID: UUID?
    var universities: [University]
    var students: [StudentAccount]
    var forums: [CampusForum]
    var huddles: [HuddleGroup]
    var forumMemberships: [ForumMembership]
    var huddleMemberships: [HuddleMembership]
    var posts: [CommunityPost]
    var likes: [PostLike]
    var comments: [PostComment]
    var prompts: [DailyPrompt]
    var promptResponses: [PromptResponse]
    var challenges: [WeeklyChallenge]
    var challengeResponses: [ChallengeResponse]
    var invites: [HuddleInvite]
    var notices: [CampusNotice]
    var reports: [ContentReport]
}

enum CampusStoreError: LocalizedError {
    case invalidEmail
    case weakPassword
    case emailTaken
    case badLogin
    case unverified
    case badCode
    case missingName
    case usernameTaken
    case notMember
    case notYourPost
    case huddleFull
    case badInvite
    case alreadyJoined
    case missingPost
    case editWindowClosed
    case notForumCreator

    var errorDescription: String? {
        switch self {
        case .invalidEmail:
            "Use a university .edu email address."
        case .weakPassword:
            "Use at least 8 characters."
        case .emailTaken:
            "An account with that email already exists."
        case .badLogin:
            "That email and password do not match."
        case .unverified:
            "Verify your .edu email before entering campus."
        case .badCode:
            "That verification code does not match."
        case .missingName:
            "Add your first name and a username."
        case .usernameTaken:
            "That username is already taken."
        case .notMember:
            "Join this community before posting."
        case .notYourPost:
            "You can only delete your own posts and comments."
        case .huddleFull:
            "This huddle is full."
        case .badInvite:
            "That invitation code does not match a huddle."
        case .alreadyJoined:
            "You are already in this community."
        case .missingPost:
            "Write something before you post."
        case .editWindowClosed:
            "Huddle messages can only be edited for 15 minutes. You can still delete it."
        case .notForumCreator:
            "Only the student who created this forum can remove a reported post."
        }
    }
}

/// How long a huddle message can be rewritten after it is sent. Forum text has no limit.
enum CampusEditing {
    static let window: TimeInterval = 15 * 60
}

enum CampusInterests {
    static let all = ["Music", "Campus life", "Gaming", "Art", "Study", "Greek life", "Sports", "Food"]

    /// Questions used when a saved onboarding script is not already in the project.
    static let questions: [(id: String, prompt: String, choices: [String])] = [
        ("community", "Where do you want to spend your time?", ["Big campus forums", "Small huddles", "Both"]),
        ("semester", "What are you looking for this semester?", ["Friends", "Study partners", "Events", "A creative outlet"]),
        ("style", "How do you like to join in?", ["Listen first", "Jump into the conversation", "A mix"]),
    ]
}
