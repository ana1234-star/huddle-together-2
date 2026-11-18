import Foundation

// Group names stay in the app. Profiles, memberships, and messages live in Supabase.
struct UserProfile: Codable, Equatable {
    var username = ""
    var bio = ""
    var avatar: Int? = nil
    var interests: Set<String> = []
    var goals: Set<String> = []

    // Privacy comes from reminders, not unreliable real-name detection.
    var isUsernameValid: Bool {
        (3...24).contains(username.count)
            && username.unicodeScalars.allSatisfy {
                CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_").contains($0)
            }
    }

    var isValid: Bool {
        isUsernameValid && avatar != nil && !interests.isEmpty && !goals.isEmpty
    }
}

struct DemoMessage: Identifiable, Codable, Equatable {
    var id = UUID()
    let author: String
    let text: String
    var isMine = true
    var authorID: String? = nil
    var replyTo: UUID? = nil
}

struct LocalData: Codable, Equatable {
    var profile = UserProfile()
    var completedOnboarding = false
    var joined: Set<String> = []
    var messages: [String: [DemoMessage]] = [:]
    var growth: [String: GrowthState] = [:]
    var settings = DemoSettings()
    var blocked: Set<String> = []
    var blockedNames: [String: String] = [:]
    var reports: [LocalReport] = []
    var memberCounts: [String: Int] = [:]

    init() {}

    /// The joined-member count from the server, once a refresh has stored it.
    /// - Parameter huddle: The group whose count is needed.
    /// - Returns: The live count, or the catalog count before the first refresh.
    func displayedCount(for huddle: Huddle) -> Int {
        memberCounts[huddle.id] ?? huddle.memberCount
    }

    // Missing new fields get defaults, so existing demo profiles are not erased.
    enum CodingKeys: String, CodingKey {
        case profile, completedOnboarding, joined, messages, growth, settings, blocked, blockedNames, reports, memberCounts
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        profile = try values.decodeIfPresent(UserProfile.self, forKey: .profile) ?? UserProfile()
        completedOnboarding = try values.decodeIfPresent(Bool.self, forKey: .completedOnboarding) ?? false
        joined = try values.decodeIfPresent(Set<String>.self, forKey: .joined) ?? []
        messages = try values.decodeIfPresent([String: [DemoMessage]].self, forKey: .messages) ?? [:]
        growth = try values.decodeIfPresent([String: GrowthState].self, forKey: .growth) ?? [:]
        settings = try values.decodeIfPresent(DemoSettings.self, forKey: .settings) ?? DemoSettings()
        blocked = try values.decodeIfPresent(Set<String>.self, forKey: .blocked) ?? []
        blockedNames = try values.decodeIfPresent([String: String].self, forKey: .blockedNames) ?? [:]
        reports = try values.decodeIfPresent([LocalReport].self, forKey: .reports) ?? []
        memberCounts = try values.decodeIfPresent([String: Int].self, forKey: .memberCounts) ?? [:]
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(profile, forKey: .profile)
        try container.encode(completedOnboarding, forKey: .completedOnboarding)
        try container.encode(joined, forKey: .joined)
        try container.encode(messages, forKey: .messages)
        try container.encode(growth, forKey: .growth)
        try container.encode(settings, forKey: .settings)
        try container.encode(blocked, forKey: .blocked)
        try container.encode(blockedNames, forKey: .blockedNames)
        try container.encode(reports, forKey: .reports)
        try container.encode(memberCounts, forKey: .memberCounts)
    }

    mutating func migrateInterests() {
        let renamed = profile.interests.map { ["Art", "Art & Making"].contains($0) ? "Arts" : $0 }
        profile.interests = Set(renamed).intersection(Interest.all.map(\.name))
        // Retired group data stays saved, but only official IDs appear in the UI.
    }
}

struct Interest: Identifiable {
    let name: String
    let icon: String
    var id: String { name }

    static let all = [
        Interest(name: "Sports", icon: "basketball"),
        Interest(name: "Music", icon: "headphones"),
        Interest(name: "Arts", icon: "paintpalette"),
        Interest(name: "Dance", icon: "figure.dance"),
        Interest(name: "Just Exploring", icon: "sparkles")
    ]
}

struct ConnectionGoal: Identifiable {
    let name: String
    let subtitle: String
    let icon: String
    var id: String { name }

    static let all = [
        ConnectionGoal(name: "Make new friends", subtitle: "Meet people to hang out with.", icon: "bubble.left.and.bubble.right"),
        ConnectionGoal(name: "Find hobby partners", subtitle: "Do more of what you enjoy.", icon: "puzzlepiece"),
        ConnectionGoal(name: "Meet similar people", subtitle: "Connect over shared interests.", icon: "person.2")
    ]
}

struct Huddle: Identifiable, Hashable {
    let id: String
    let name: String
    let description: String
    let icon: String
    let interests: [String]
    let goals: [String]
    let memberCount: Int
    let capacity: Int

    func score(for profile: UserProfile) -> Int {
        profile.interests.intersection(interests).count * 3
            + profile.goals.intersection(goals).count
    }

    // Keep the existing property name so all current screens use the same catalog.
    static let samples: [Huddle] = [
        Huddle(id: "sports", name: "Sports", description: "Celebrate small wins, favorite teams, and the joy of playing.", icon: "basketball", interests: ["Sports"], goals: ["Make new friends", "Find hobby partners"], memberCount: 5, capacity: 15),
        Huddle(id: "music", name: "Music", description: "Swap songs, discover sounds, and find your rhythm together.", icon: "headphones", interests: ["Music"], goals: ["Make new friends", "Meet similar people"], memberCount: 5, capacity: 15),
        Huddle(id: "arts", name: "Arts", description: "Share little creations and big ideas. Every kind of creativity belongs.", icon: "paintpalette", interests: ["Arts"], goals: ["Find hobby partners", "Meet similar people"], memberCount: 5, capacity: 15),
        Huddle(id: "dance", name: "Dance", description: "Explore movement, favorite styles, and the stories behind them.", icon: "figure.dance", interests: ["Dance"], goals: ["Make new friends", "Find hobby partners"], memberCount: 5, capacity: 15),
        Huddle(id: "exploring", name: "Just Exploring", description: "Follow your curiosity. Discover something new with a friendly circle.", icon: "sparkles", interests: ["Just Exploring"], goals: ["Make new friends", "Meet similar people"], memberCount: 5, capacity: 15)
    ]

    var challengeTitle: String {
        switch id {
        case "sports": "A moment worth cheering"
        case "music": "Our little listening party"
        case "arts": "A spark of creativity"
        case "dance": "Find your own rhythm"
        default: "Something new to you"
        }
    }

    var challengeDescription: String {
        switch id {
        case "sports": "Share your favorite sport or a fun sports experience."
        case "music": "Share a song you have been enjoying and what you like about it."
        case "arts": "Tell us about something creative you made or enjoyed."
        case "dance": "Share your favorite dance style or a dance-related experience."
        default: "Share something new you discovered this week."
        }
    }

    static func recommended(for data: LocalData) -> [Huddle] {
        samples.filter { !data.joined.contains($0.id) && data.displayedCount(for: $0) < $0.capacity }
            .sorted {
                let first = $0.score(for: data.profile)
                let second = $1.score(for: data.profile)
                return first == second ? $0.id < $1.id : first > second
            }
    }
}
