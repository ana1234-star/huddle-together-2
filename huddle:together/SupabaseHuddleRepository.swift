import Foundation
import os
import Supabase

private let repositoryLog = Logger(subsystem: "Anayeli.huddle-together", category: "repository")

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

/// Supabase Auth, Postgres, and Realtime behind `HuddleRepository`.
final class SupabaseHuddleRepository: HuddleRepository {
    private var client: SupabaseClient?
    private var listenTask: Task<Void, Never>?
    private let cacheKey = "huddle.accountCache.v2"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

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
        listenTask?.cancel()
        listenTask = nil
        try await connectedClient().auth.signOut()
        defaults.removeObject(forKey: cacheKey)
    }

    func deleteAccount() async throws {
        try await connectedClient().functions.invoke("delete-account")
        do {
            try await signOut()
        } catch {
            listenTask?.cancel()
            listenTask = nil
            defaults.removeObject(forKey: cacheKey)
            repositoryLog.error("The account was deleted, and local sign-out failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func loadAccount() async throws -> AccountSnapshot {
        let supabase = try connectedClient()
        let userID = try await supabase.auth.session.user.id
        async let profileRows: [ProfileRow] = supabase.from("profiles").select().eq("id", value: userID.uuidString).execute().value
        async let membershipRows: [MembershipRow] = supabase.from("memberships").select().execute().value
        async let blockRows: [BlockRow] = supabase.from("blocks").select().eq("blocker_id", value: userID.uuidString).execute().value
        async let reportRows: [ReportRow] = supabase.from("reports").select().eq("reporter_id", value: userID.uuidString).order("created_at", ascending: false).execute().value
        async let countRows: [CountRow] = supabase.rpc("huddle_member_counts").execute().value
        let profiles = try await profileRows
        let memberships = try await membershipRows
        let blocks = try await blockRows
        let reports = try await reportRows
        let counts = try await countRows
        guard let profile = profiles.first else { throw HuddleRepositoryError.notSignedIn }

        let joinedIDs = Set(memberships.filter { $0.userId == userID && $0.status == "joined" }.map(\.huddleId))
        let messageRows = try await loadMessages(joinedIDs, userID: userID, client: supabase)
        let visibleProfiles = try await loadVisibleProfiles(client: supabase)
        let snapshot = makeSnapshot(
            userID: userID,
            profile: profile,
            memberships: memberships,
            messages: messageRows,
            blocks: blocks,
            reports: reports,
            counts: counts,
            visibleProfiles: visibleProfiles
        )
        cache(snapshot, userID: userID)
        return snapshot
    }

    func cachedAccount(for userID: UUID) -> AccountSnapshot? {
        guard
            let stored = defaults.data(forKey: cacheKey),
            let cache = try? JSONDecoder().decode(AccountCache.self, from: stored),
            cache.userID == userID.uuidString
        else { return nil }
        return AccountSnapshot(data: cache.data, role: cache.role, membersByHuddle: cache.membersByHuddle)
    }

    func saveProfile(_ profile: UserProfile, settings: DemoSettings, userID: UUID, completedOnboarding: Bool) async throws {
        let row = ProfileWrite(id: userID, profile: profile, settings: settings, completedOnboarding: completedOnboarding)
        try await connectedClient().from("profiles").upsert(row, onConflict: "id").execute()
    }

    func join(huddleID: String) async throws {
        try await connectedClient().rpc("join_huddle", params: TargetParams(target: huddleID)).execute()
    }

    func leave(huddleID: String) async throws {
        try await connectedClient().rpc("leave_huddle", params: TargetParams(target: huddleID)).execute()
    }

    func send(_ message: DemoMessage, growth: GrowthState, in huddleID: String, userID: UUID) async throws {
        let supabase = try connectedClient()
        let row = MessageInsert(message: message, huddleID: huddleID, authorID: userID)
        try await supabase.from("messages").insert(row).execute()
        let growthRow = MembershipGrowthUpdate(points: growth.points, growth: growth)
        try await supabase
            .from("memberships")
            .update(growthRow)
            .eq("user_id", value: userID.uuidString)
            .eq("huddle_id", value: huddleID)
            .execute()
    }

    func block(userID: String, name: String, blockerID: UUID) async throws {
        guard let blockedID = UUID(uuidString: userID) else { return }
        let row = BlockInsert(blockerId: blockerID, blockedId: blockedID, blockedName: name)
        try await connectedClient().from("blocks").insert(row).execute()
    }

    func unblock(userID: String, blockerID: UUID) async throws {
        try await connectedClient()
            .from("blocks")
            .delete()
            .eq("blocker_id", value: blockerID.uuidString)
            .eq("blocked_id", value: userID)
            .execute()
    }

    func submitReport(_ report: LocalReport, userID: UUID) async throws {
        let row = ReportInsert(id: report.id, reporterId: userID, subject: report.subject, reason: report.reason)
        try await connectedClient().from("reports").insert(row).execute()
    }

    func openReports() async throws -> [ReviewReport] {
        let rows: [ReportRow] = try await connectedClient()
            .from("reports")
            .select()
            .order("created_at", ascending: false)
            .execute()
            .value
        return rows.map { row in
            ReviewReport(id: row.id, subject: row.subject, reason: row.reason, date: parseDate(row.createdAt), status: row.status)
        }
    }

    func resolveReport(id: UUID) async throws {
        try await connectedClient()
            .from("reports")
            .update(ReportStatusUpdate(status: "resolved"))
            .eq("id", value: id.uuidString)
            .execute()
    }

    func registerDevice(token: String, timezoneOffsetMinutes: Int) async throws {
        let params = DeviceParams(deviceToken: token, offsetMinutes: timezoneOffsetMinutes)
        try await connectedClient().rpc("register_device", params: params).execute()
    }

    func observeMessages(_ onInsert: @escaping (DemoMessage, String) -> Void) async {
        listenTask?.cancel()
        let supabase: SupabaseClient
        do {
            supabase = try connectedClient()
        } catch {
            repositoryLog.error("Realtime did not start: \(error.localizedDescription, privacy: .public)")
            return
        }
        listenTask = Task {
            let userID = try? await supabase.auth.session.user.id
            guard !Task.isCancelled else { return }

            // A replacement listener must not reuse a subscribed channel while the old one closes.
            let channel = supabase.channel("huddle-messages-\(UUID().uuidString)")
            let stream = channel.postgresChange(InsertAction.self, schema: "public", table: "messages")
            do {
                try Task.checkCancellation()
                try await channel.subscribeWithError()
            } catch {
                if !Task.isCancelled {
                    repositoryLog.error("Message subscription failed: \(error.localizedDescription, privacy: .public)")
                }
                await supabase.removeChannel(channel)
                return
            }
            for await insert in stream {
                if Task.isCancelled { break }
                do {
                    let row: MessageRow = try insert.record.decode(as: MessageRow.self)
                    let message = row.demoMessage(currentUserID: userID)
                    onInsert(message, row.huddleId)
                } catch {
                    repositoryLog.error("A message arrived that could not be read: \(error.localizedDescription, privacy: .public)")
                }
            }
            await supabase.removeChannel(channel)
        }
    }

    private func connectedClient() throws -> SupabaseClient {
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

    private func loadMessages(_ huddleIDs: Set<String>, userID: UUID, client: SupabaseClient) async throws -> [MessageRow] {
        guard !huddleIDs.isEmpty else { return [] }
        let rows: [MessageRow] = try await client
            .from("messages")
            .select()
            .in("huddle_id", values: Array(huddleIDs))
            .order("created_at")
            .execute()
            .value
        return rows
    }

    private func loadVisibleProfiles(client: SupabaseClient) async throws -> [ProfileRow] {
        try await client.from("profiles").select().execute().value
    }

    private func makeSnapshot(
        userID: UUID,
        profile: ProfileRow,
        memberships: [MembershipRow],
        messages: [MessageRow],
        blocks: [BlockRow],
        reports: [ReportRow],
        counts: [CountRow],
        visibleProfiles: [ProfileRow]
    ) -> AccountSnapshot {
        var data = LocalData()
        data.profile = profile.userProfile
        data.settings = profile.settings
        data.completedOnboarding = profile.completedOnboarding
        data.joined = Set(memberships.filter { $0.userId == userID && $0.status == "joined" }.map(\.huddleId))
        for membership in memberships where membership.userId == userID {
            var growth = membership.growth
            growth.points = membership.points
            data.growth[membership.huddleId] = growth
        }
        var grouped: [String: [DemoMessage]] = [:]
        for row in messages {
            grouped[row.huddleId, default: []].append(row.demoMessage(currentUserID: userID))
        }
        data.messages = grouped
        data.blocked = Set(blocks.map { $0.blockedId.uuidString })
        data.blockedNames = Dictionary(uniqueKeysWithValues: blocks.map { ($0.blockedId.uuidString, $0.blockedName) })
        data.reports = reports.map { row in
            LocalReport(id: row.id, subject: row.subject, reason: row.reason, date: parseDate(row.createdAt))
        }
        for huddle in Huddle.samples {
            data.memberCounts[huddle.id] = counts.first { $0.huddleId == huddle.id }?.memberCount ?? 0
        }
        let profilesByID = Dictionary(uniqueKeysWithValues: visibleProfiles.map { ($0.id, $0) })
        let weekID = GrowthRules.weekID()
        var members: [String: [PublicMember]] = [:]
        for huddleID in data.joined {
            let people = memberships
                .filter { $0.huddleId == huddleID && $0.status == "joined" }
                .compactMap { membership -> PublicMember? in
                    guard let visible = profilesByID[membership.userId] else { return nil }
                    let contributed = !(membership.growth.weeks[weekID]?.challenges.isEmpty ?? true)
                    return PublicMember(
                        id: membership.userId.uuidString,
                        username: visible.username,
                        avatar: visible.avatar ?? 0,
                        contributedThisWeek: contributed
                    )
                }
            members[huddleID] = people
        }
        return AccountSnapshot(data: data, role: profile.role, membersByHuddle: members)
    }

    private func cache(_ snapshot: AccountSnapshot, userID: UUID) {
        let cache = AccountCache(userID: userID.uuidString, data: snapshot.data, role: snapshot.role, membersByHuddle: snapshot.membersByHuddle)
        guard let encoded = try? JSONEncoder().encode(cache) else {
            repositoryLog.error("The account cache could not be encoded.")
            return
        }
        defaults.set(encoded, forKey: cacheKey)
    }

    private func parseDate(_ value: String) -> Date {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: value) ?? ISO8601DateFormatter().date(from: value) {
            return date
        }
        repositoryLog.error("A report date could not be read: \(value, privacy: .public)")
        return Date()
    }
}

private struct AccountCache: Codable {
    var userID: String
    var data: LocalData
    var role: String
    var membersByHuddle: [String: [PublicMember]]
}

private struct ProfileRow: Decodable {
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
    let role: String
    let completedOnboarding: Bool

    enum CodingKeys: String, CodingKey {
        case id, username, bio, avatar, interests, goals, role
        case profileVisibility = "profile_visibility"
        case messagesFrom = "messages_from"
        case messageUpdates = "message_updates"
        case quietHours = "quiet_hours"
        case quietStart = "quiet_start"
        case quietEnd = "quiet_end"
        case completedOnboarding = "completed_onboarding"
    }

    var userProfile: UserProfile {
        var profile = UserProfile()
        profile.username = username
        profile.bio = bio
        profile.avatar = avatar
        profile.interests = Set(interests)
        profile.goals = Set(goals)
        return profile
    }

    var settings: DemoSettings {
        var settings = DemoSettings()
        settings.profileVisibility = profileVisibility
        settings.messagesFrom = messagesFrom
        settings.messageUpdates = messageUpdates
        settings.quietHours = quietHours
        settings.quietStart = quietStart
        settings.quietEnd = quietEnd
        return settings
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

    init(id: UUID, profile: UserProfile, settings: DemoSettings, completedOnboarding: Bool) {
        self.id = id
        username = profile.username
        bio = profile.bio
        avatar = profile.avatar
        interests = profile.interests.sorted()
        goals = profile.goals.sorted()
        profileVisibility = settings.profileVisibility
        messagesFrom = settings.messagesFrom
        messageUpdates = settings.messageUpdates
        quietHours = settings.quietHours
        quietStart = settings.quietStart
        quietEnd = settings.quietEnd
        self.completedOnboarding = completedOnboarding
    }
}

private struct MembershipRow: Decodable {
    let userId: UUID
    let huddleId: String
    let status: String
    let points: Int
    let growth: GrowthState

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case huddleId = "huddle_id"
        case status, points, growth
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        userId = try container.decode(UUID.self, forKey: .userId)
        huddleId = try container.decode(String.self, forKey: .huddleId)
        status = try container.decode(String.self, forKey: .status)
        points = try container.decode(Int.self, forKey: .points)
        growth = (try? container.decode(GrowthState.self, forKey: .growth)) ?? GrowthState()
    }
}

private struct MembershipGrowthUpdate: Encodable {
    let points: Int
    let growth: GrowthState
}

private struct MessageRow: Decodable {
    let id: UUID
    let huddleId: String
    let authorId: UUID?
    let authorName: String
    let text: String
    let replyTo: UUID?

    enum CodingKeys: String, CodingKey {
        case id, text
        case huddleId = "huddle_id"
        case authorId = "author_id"
        case authorName = "author_name"
        case replyTo = "reply_to"
    }

    func demoMessage(currentUserID: UUID?) -> DemoMessage {
        DemoMessage(
            id: id,
            author: authorName,
            text: text,
            isMine: authorId != nil && authorId == currentUserID,
            authorID: authorId?.uuidString,
            replyTo: replyTo
        )
    }
}

private struct MessageInsert: Encodable {
    let id: UUID
    let huddleId: String
    let authorId: UUID
    let authorName: String
    let text: String
    let replyTo: UUID?

    enum CodingKeys: String, CodingKey {
        case id, text
        case huddleId = "huddle_id"
        case authorId = "author_id"
        case authorName = "author_name"
        case replyTo = "reply_to"
    }

    init(message: DemoMessage, huddleID: String, authorID: UUID) {
        id = message.id
        huddleId = huddleID
        authorId = authorID
        authorName = message.author
        text = message.text
        replyTo = message.replyTo
    }
}

private struct BlockRow: Decodable {
    let blockedId: UUID
    let blockedName: String

    enum CodingKeys: String, CodingKey {
        case blockedId = "blocked_id"
        case blockedName = "blocked_name"
    }
}

private struct BlockInsert: Encodable {
    let blockerId: UUID
    let blockedId: UUID
    let blockedName: String

    enum CodingKeys: String, CodingKey {
        case blockerId = "blocker_id"
        case blockedId = "blocked_id"
        case blockedName = "blocked_name"
    }
}

private struct ReportRow: Decodable {
    let id: UUID
    let subject: String
    let reason: String
    let status: String
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, subject, reason, status
        case createdAt = "created_at"
    }
}

private struct ReportInsert: Encodable {
    let id: UUID
    let reporterId: UUID
    let subject: String
    let reason: String

    enum CodingKeys: String, CodingKey {
        case id, subject, reason
        case reporterId = "reporter_id"
    }
}

private struct ReportStatusUpdate: Encodable {
    let status: String
}

private struct CountRow: Decodable {
    let huddleId: String
    let memberCount: Int

    enum CodingKeys: String, CodingKey {
        case huddleId = "huddle_id"
        case memberCount = "member_count"
    }
}

private struct TargetParams: Encodable {
    let target: String
}

private struct DeviceParams: Encodable {
    let deviceToken: String
    let offsetMinutes: Int

    enum CodingKeys: String, CodingKey {
        case deviceToken = "device_token"
        case offsetMinutes = "offset_minutes"
    }
}
