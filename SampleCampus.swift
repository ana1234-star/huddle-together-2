import Foundation

/// Campus prompts and open huddles. This list is the place to add, rewrite, or retire starter topics.
/// Launch copies it into the saved campus without creating students, comments, or likes.
enum StarterCatalog {
    static let editorialAuthorID = UUID(uuidString: "00000000-0000-4000-8000-000000000001")!
    static let universityID = UUID(uuidString: "00000000-0000-4000-8000-000000000010")!
    static let challengeID = UUID(uuidString: "00000000-0000-4000-8000-000000000401")!

    struct ForumTopic {
        var id: UUID
        var postID: UUID
        var name: String
        var summary: String
        var category: String
        var prompt: String
        var coverAssetName: String?
    }

    struct HuddleTopic {
        var id: UUID
        var name: String
        var summary: String
        var category: String
        var tags: [String]
        var dailyQuestion: String
    }

    static let forums: [ForumTopic] = [
        ForumTopic(id: id("101"), postID: id("201"), name: "the spot", summary: "Quiet corners and study plans.", category: "Study", prompt: "Where on campus can you actually get work done?", coverAssetName: "LibraryStudy"),
        ForumTopic(id: id("102"), postID: id("202"), name: "campus week", summary: "The small parts of the week worth mentioning.", category: "Campus life", prompt: "What is one small thing that made this week better?", coverAssetName: nil),
        ForumTopic(id: id("103"), postID: id("203"), name: "night playlist", summary: "Songs for the walk across campus.", category: "Music", prompt: "What song gets you across campus?", coverAssetName: nil),
        ForumTopic(id: id("104"), postID: id("204"), name: "game night", summary: "What people are playing between classes.", category: "Gaming", prompt: "What are you playing between classes?", coverAssetName: nil),
        ForumTopic(id: id("105"), postID: id("205"), name: "open studio", summary: "A place for unfinished ideas.", category: "Art", prompt: "What are you making, even if it is unfinished?", coverAssetName: nil),
        ForumTopic(id: id("106"), postID: id("206"), name: "greek life", summary: "Events worth leaving the dorm for.", category: "Greek life", prompt: "What kind of campus event is worth leaving the dorm for?", coverAssetName: nil),
        ForumTopic(id: id("107"), postID: id("207"), name: "game day", summary: "Games, workouts, and who is going.", category: "Sports", prompt: "Which game or workout are you looking forward to?", coverAssetName: nil),
        ForumTopic(id: id("108"), postID: id("208"), name: "between classes", summary: "Where to eat when you only have an hour.", category: "Food", prompt: "Where should someone eat if they have an hour between classes?", coverAssetName: nil),
    ]

    static let huddles: [HuddleTopic] = [
        HuddleTopic(id: id("301"), name: "Quiet floor", summary: "A small group for library nights.", category: "Study", tags: ["Study"], dailyQuestion: "Where on campus do you focus best?"),
        HuddleTopic(id: id("302"), name: "Campus wander", summary: "A short walk and one thing you noticed.", category: "Campus life", tags: ["Campus life"], dailyQuestion: "What did you notice on the walk over?"),
        HuddleTopic(id: id("303"), name: "Lyric lab", summary: "Trade one song a day.", category: "Music", tags: ["Music"], dailyQuestion: "What are you listening to on the way to class?"),
        HuddleTopic(id: id("304"), name: "Game table", summary: "A few people and one game.", category: "Gaming", tags: ["Gaming"], dailyQuestion: "What game should the group try this week?"),
        HuddleTopic(id: id("305"), name: "Sketch break", summary: "Ten-minute drawings between classes.", category: "Art", tags: ["Art"], dailyQuestion: "What is on the page today, finished or not?"),
        HuddleTopic(id: id("306"), name: "Chapter circle", summary: "A few people comparing notes before events.", category: "Greek life", tags: ["Greek life", "Campus life"], dailyQuestion: "Which event are you actually considering?"),
        HuddleTopic(id: id("307"), name: "Quad lap", summary: "A small group for a short workout.", category: "Sports", tags: ["Sports"], dailyQuestion: "What does a twenty-minute break look like for you?"),
        HuddleTopic(id: id("308"), name: "Late bite", summary: "Where to eat when the dining hall is closed.", category: "Food", tags: ["Food"], dailyQuestion: "What is the best thing to eat after a late class?"),
    ]

    static var editorialPostIDs: Set<UUID> { Set(forums.map(\.postID)) }

    /// Builds the first campus: open communities and prompts, with no students.
    static func snapshot(now: Date = Date()) -> CommunitySnapshot {
        let today = Calendar.current.startOfDay(for: now)
        let university = University(id: universityID, name: "Bradley University", emailDomain: "bradley.edu")
        return CommunitySnapshot(
            schemaVersion: CommunitySnapshot.currentSchema,
            selectedTab: .home,
            sessionStudentID: nil,
            universities: [university],
            students: [],
            forums: forums.map { forum($0, now: now) },
            huddles: huddles.map { huddle($0, now: now) },
            forumMemberships: [],
            huddleMemberships: [],
            posts: forums.map { post($0, now: now) },
            likes: [],
            comments: [],
            prompts: huddles.map { prompt($0, day: today) },
            promptResponses: [],
            challenges: [weeklyChallenge(weekOf: today)],
            challengeResponses: [],
            invites: [],
            notices: [],
            reports: []
        )
    }

    static func forum(_ topic: ForumTopic, now: Date) -> CampusForum {
        let slug = topic.category.lowercased().replacingOccurrences(of: " ", with: "")
        return CampusForum(
            id: topic.id,
            universityID: universityID,
            name: topic.name,
            summary: topic.summary,
            category: topic.category,
            hashtag: "huddle:\(slug)",
            creatorID: editorialAuthorID,
            coverImageData: nil,
            coverAssetName: topic.coverAssetName,
            createdAt: now
        )
    }

    static func post(_ topic: ForumTopic, now: Date) -> CommunityPost {
        CommunityPost(
            id: topic.postID,
            authorID: editorialAuthorID,
            origin: .forum,
            forumID: topic.id,
            huddleID: nil,
            promptResponseID: nil,
            body: topic.prompt,
            imageData: nil,
            imageAssetName: topic.coverAssetName,
            isAnonymous: false,
            isAnnouncement: false,
            isEditorial: true,
            createdAt: now
        )
    }

    static func huddle(_ topic: HuddleTopic, now: Date) -> HuddleGroup {
        HuddleGroup(
            id: topic.id,
            universityID: universityID,
            name: topic.name,
            summary: topic.summary,
            category: topic.category,
            tags: topic.tags,
            memberLimit: 8,
            createdAt: now
        )
    }

    static func prompt(_ topic: HuddleTopic, day: Date) -> DailyPrompt {
        DailyPrompt(id: UUID(), huddleID: topic.id, question: topic.dailyQuestion, day: day)
    }

    static func weeklyChallenge(weekOf: Date) -> WeeklyChallenge {
        WeeklyChallenge(
            id: challengeID,
            title: "A short break",
            question: "What does a twenty-minute break between classes look like?",
            huddleIDs: [id("301"), id("307")],
            weekOf: weekOf
        )
    }

    private static func id(_ suffix: String) -> UUID {
        UUID(uuidString: "00000000-0000-4000-8000-000000000\(suffix)")!
    }
}

extension CommunitySnapshot {
    /// The campus a new install opens with: prompts and open huddles, and no sample students.
    static var sample: CommunitySnapshot { StarterCatalog.snapshot() }
}
