import Foundation
import os
import Supabase

let repositoryLog = Logger(subsystem: "Anayeli.huddle-together", category: "repository")

/// The project URL and anon key live in the app bundle. The service-role key never does.
enum SupabaseConfig {
    /// Reads the bundled project URL and anon key.
    /// - Returns: A usable URL and anon key.
    /// - Throws: `HuddleRepositoryError.missingConfiguration` when the plist is missing or still a placeholder.
    static func load() throws -> (url: URL, anonKey: String) {
        guard
            let fileURL = Bundle.main.url(forResource: "Supabase", withExtension: "plist"),
            let contents = try? Data(contentsOf: fileURL),
            let plist = try? PropertyListSerialization.propertyList(from: contents, format: nil) as? [String: String],
            let rawURL = plist["SUPABASE_URL"],
            let anonKey = plist["SUPABASE_ANON_KEY"],
            !rawURL.contains("YOUR_PROJECT"),
            !anonKey.contains("YOUR_ANON"),
            let url = URL(string: rawURL)
        else {
            throw HuddleRepositoryError.missingConfiguration
        }
        return (url, anonKey)
    }
}

/// Supabase Auth and the delete-account function.
final class SupabaseHuddleRepository: HuddleRepository {
    private var client: SupabaseClient?

    func currentUserID() async throws -> UUID? {
        let supabase = try connectedClient()
        do {
            return try await supabase.auth.session.user.id
        } catch let error as AuthError where error == .sessionMissing {
            return nil
        }
    }

    func signUp(email: String, password: String) async throws -> UUID {
        let response = try await connectedClient().auth.signUp(email: email, password: password)
        guard response.session != nil else { throw HuddleRepositoryError.confirmationRequired }
        return response.user.id
    }

    func signIn(email: String, password: String) async throws -> UUID {
        let session = try await connectedClient().auth.signIn(email: email, password: password)
        return session.user.id
    }

    func signOut() async throws {
        try await connectedClient().auth.signOut()
    }

    func deleteAccount() async throws {
        try await connectedClient().functions.invoke("delete-account")
        do {
            try await signOut()
        } catch {
            repositoryLog.error("The account was deleted, and local sign-out failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func loadProfile(userID: UUID) async throws -> StudentProfile {
        let rows: [ProfileRow] = try await connectedClient()
            .from("profiles")
            .select()
            .eq("id", value: userID.uuidString)
            .execute()
            .value
        guard let row = rows.first else { return StudentProfile() }
        var profile = row.studentProfile
        let storedName = ProfileExtrasStore.firstName(for: userID)
        if profile.firstName.isEmpty {
            profile.firstName = storedName
        }
        return profile
    }

    func saveProfile(_ profile: StudentProfile, userID: UUID, completedOnboarding: Bool) async throws {
        let row = ProfileWrite(id: userID, profile: profile, completedOnboarding: completedOnboarding)
        try await connectedClient()
            .from("profiles")
            .upsert(row)
            .execute()
        ProfileExtrasStore.saveFirstName(profile.firstName, userID: userID)
        do {
            try await connectedClient()
                .from("profiles")
                .update(FirstNameWrite(firstName: profile.firstName))
                .eq("id", value: userID.uuidString)
                .execute()
        } catch {
            repositoryLog.error("First name stayed on this device. Run the first-name migration to store it in Supabase: \(error.localizedDescription, privacy: .public)")
        }
    }

    func loadCampusHuddles() async throws -> [CampusHuddle] {
        let client = try connectedClient()
        let rows: [HuddleCatalogRow] = try await client
            .from("huddles")
            .select("id,name,description,icon,interests")
            .order("name")
            .execute()
            .value
        let counts: [HuddleCountRow] = try await client
            .rpc("huddle_member_counts")
            .execute()
            .value
        let memberships: [MembershipRow] = try await client
            .from("memberships")
            .select("huddle_id,status")
            .execute()
            .value
        let countByID = Dictionary(uniqueKeysWithValues: counts.map { ($0.huddleID, $0.memberCount) })
        let joinedIDs = Set(memberships.filter { $0.status == "joined" }.map(\.huddleID))
        return rows.map { row in
            CampusHuddle(
                id: row.id,
                name: row.name,
                description: row.description,
                icon: row.icon,
                interests: row.interests,
                memberCount: countByID[row.id] ?? 0,
                joined: joinedIDs.contains(row.id)
            )
        }
    }

    func loadHuddleUpdates() async throws -> [HuddleUpdate] {
        let rows: [HuddleMessageRow] = try await connectedClient()
            .from("messages")
            .select("id,huddle_id,author_name,text,created_at")
            .order("created_at", ascending: false)
            .limit(20)
            .execute()
            .value
        let names = Dictionary(uniqueKeysWithValues: try await loadCampusHuddles().map { ($0.id, $0.name) })
        return rows.compactMap { row in
            guard let id = UUID(uuidString: row.id) else { return nil }
            return HuddleUpdate(
                id: id,
                huddleID: row.huddleID,
                huddleName: names[row.huddleID] ?? "Huddle",
                authorName: row.authorName,
                text: row.text,
                createdAt: HuddleTimestamp.date(from: row.createdAt)
            )
        }
    }

    func joinHuddle(id: String) async throws {
        try await connectedClient()
            .rpc("join_huddle", params: HuddleTarget(target: id))
            .execute()
    }

    func leaveHuddle(id: String) async throws {
        try await connectedClient()
            .rpc("leave_huddle", params: HuddleTarget(target: id))
            .execute()
    }

    func loadStarterPrompts() async throws -> [StarterPrompt] {
        let client = try connectedClient()
        let userID = try await currentUserID()
        let prompts: [StarterPromptRow] = try await client
            .from("starter_prompts")
            .select("id,title,body,category,hashtag")
            .eq("active", value: true)
            .order("sort_order")
            .execute()
            .value
        let blocked = (try? await blockedAuthorIDs()) ?? []
        let replies: [StarterResponseRow] = try await client
            .from("starter_responses")
            .select("id,prompt_id,author_id,author_name,body,created_at")
            .order("created_at")
            .execute()
            .value
        return prompts.map { prompt in
            let responses = replies.compactMap { reply -> StarterResponse? in
                guard reply.promptID == prompt.id, let id = UUID(uuidString: reply.id) else { return nil }
                return StarterResponse(
                    id: id,
                    authorName: reply.authorName,
                    body: reply.body,
                    createdAt: HuddleTimestamp.date(from: reply.createdAt),
                    isMine: reply.authorID == userID,
                    authorID: reply.authorID
                )
            }.filter { response in
                guard let authorID = response.authorID else { return true }
                return !blocked.contains(authorID)
            }
            return StarterPrompt(
                id: prompt.id,
                title: prompt.title,
                body: prompt.body,
                category: prompt.category,
                hashtag: prompt.hashtag,
                responses: responses
            )
        }
    }

    func addStarterResponse(promptID: String, body: String) async throws {
        guard let userID = try await currentUserID() else {
            throw HuddleRepositoryError.notSignedIn
        }
        let row = StarterResponseWrite(promptID: promptID, authorID: userID, body: body)
        try await connectedClient()
            .from("starter_responses")
            .insert(row)
            .execute()
    }

    func deleteStarterResponse(id: UUID) async throws {
        try await connectedClient()
            .from("starter_responses")
            .delete()
            .eq("id", value: id.uuidString)
            .execute()
    }

    /// Builds one Supabase client from Supabase.plist.
    /// - Returns: The shared client for this repository.
    /// - Throws: `HuddleRepositoryError.missingConfiguration` when the plist cannot be read.
    func connectedClient() throws -> SupabaseClient {
        if let client { return client }
        let config = try SupabaseConfig.load()
        let created = SupabaseClient(
            supabaseURL: config.url,
            supabaseKey: config.anonKey,
            options: SupabaseClientOptions(
                auth: .init(emitLocalSessionAsInitialSession: true)
            )
        )
        client = created
        return created
    }
}

private struct ProfileRow: Decodable {
    let username: String
    let bio: String
    let avatar: Int?
    let interests: [String]
    let goals: [String]
    let firstName: String?
    let completedOnboarding: Bool

    enum CodingKeys: String, CodingKey {
        case username, bio, avatar, interests, goals
        case firstName = "first_name"
        case completedOnboarding = "completed_onboarding"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        username = try container.decodeIfPresent(String.self, forKey: .username) ?? ""
        bio = try container.decodeIfPresent(String.self, forKey: .bio) ?? ""
        avatar = try container.decodeIfPresent(Int.self, forKey: .avatar)
        interests = try container.decodeIfPresent([String].self, forKey: .interests) ?? []
        goals = try container.decodeIfPresent([String].self, forKey: .goals) ?? []
        firstName = try container.decodeIfPresent(String.self, forKey: .firstName)
        completedOnboarding = try container.decodeIfPresent(Bool.self, forKey: .completedOnboarding) ?? false
    }

    var studentProfile: StudentProfile {
        var profile = StudentProfile()
        profile.firstName = firstName ?? ""
        profile.username = username
        profile.bio = bio
        profile.avatar = avatar
        profile.interests = Set(interests)
        profile.goals = Set(goals)
        profile.completedOnboarding = completedOnboarding
        return profile
    }
}

private struct ProfileWrite: Encodable {
    let id: UUID
    let username: String
    let bio: String
    let avatar: Int?
    let interests: [String]
    let goals: [String]
    let profileVisibility: String
    let messagesFrom: String
    let messageUpdates: Bool
    let quietHours: Bool
    let quietStart: Int
    let quietEnd: Int
    let completedOnboarding: Bool

    enum CodingKeys: String, CodingKey {
        case id, username, bio, avatar, interests, goals
        case profileVisibility = "profile_visibility"
        case messagesFrom = "messages_from"
        case messageUpdates = "message_updates"
        case quietHours = "quiet_hours"
        case quietStart = "quiet_start"
        case quietEnd = "quiet_end"
        case completedOnboarding = "completed_onboarding"
    }

    init(id: UUID, profile: StudentProfile, completedOnboarding: Bool) {
        self.id = id
        username = profile.username
        bio = profile.bio
        avatar = profile.avatar
        interests = profile.interests.sorted()
        goals = profile.goals.sorted()
        profileVisibility = "Joined Huddles"
        messagesFrom = "Group conversations only"
        messageUpdates = true
        quietHours = false
        quietStart = 22
        quietEnd = 8
        self.completedOnboarding = completedOnboarding
    }
}

private struct HuddleCatalogRow: Decodable {
    let id: String
    let name: String
    let description: String
    let icon: String
    let interests: [String]
}

private struct HuddleCountRow: Decodable {
    let huddleID: String
    let memberCount: Int

    enum CodingKeys: String, CodingKey {
        case huddleID = "huddle_id"
        case memberCount = "member_count"
    }
}

private struct MembershipRow: Decodable {
    let huddleID: String
    let status: String

    enum CodingKeys: String, CodingKey {
        case huddleID = "huddle_id"
        case status
    }
}

private struct HuddleMessageRow: Decodable {
    let id: String
    let huddleID: String
    let authorName: String
    let text: String
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id
        case huddleID = "huddle_id"
        case authorName = "author_name"
        case text
        case createdAt = "created_at"
    }
}

private struct HuddleTarget: Encodable {
    let target: String
}

private struct StarterPromptRow: Decodable {
    let id: String
    let title: String
    let body: String
    let category: String
    let hashtag: String
}

private struct StarterResponseRow: Decodable {
    let id: String
    let promptID: String
    let authorID: UUID
    let authorName: String
    let body: String
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, body
        case promptID = "prompt_id"
        case authorID = "author_id"
        case authorName = "author_name"
        case createdAt = "created_at"
    }
}

private struct StarterResponseWrite: Encodable {
    let promptID: String
    let authorID: UUID
    let body: String

    enum CodingKeys: String, CodingKey {
        case body
        case promptID = "prompt_id"
        case authorID = "author_id"
    }
}

enum HuddleTimestamp {
    /// Parses a Postgres timestamp, including fractional seconds.
    /// - Parameter value: The timestamp text from Supabase.
    /// - Returns: The date, or nil when the text is not a timestamp.
    nonisolated static func date(from value: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: value) { return date }
        let basic = ISO8601DateFormatter()
        basic.formatOptions = [.withInternetDateTime]
        return basic.date(from: value)
    }
}

private struct FirstNameWrite: Encodable {
    let firstName: String

    enum CodingKeys: String, CodingKey {
        case firstName = "first_name"
    }
}
