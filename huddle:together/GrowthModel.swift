import Foundation

// Adjust these values to tune the prototype. No timer ever awards or removes points.
enum GrowthRules {
    static let messagePoints = 2
    static let newParticipantPoints = 3
    static let replyPoints = 1
    static let challengePoints = 5
    static let activityPoints = 3
    static let messagesPerMemberPerWeek = 3
    static let thresholds = [0, 12, 30, 55, 85]
    static let stages = ["Seedling", "Budding", "Growing", "Blooming", "Thriving"]

    static func normalized(_ text: String) -> String {
        text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }.joined(separator: " ")
    }

    // A transparent demo heuristic, not a claim that software understands meaning.
    static func qualifies(_ text: String) -> Bool {
        let normalized = normalized(text)
        return normalized.count >= 12 && Set(normalized.split(separator: " ")).count >= 3
    }

    // ISO weeks start Monday. UTC makes the same demo week stable across time zones.
    static func weekID(at date: Date = Date()) -> String {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let parts = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return "\(parts.yearForWeekOfYear ?? 0)-\(parts.weekOfYear ?? 0)"
    }
}

struct GrowthState: Codable, Equatable {
    var points = 0
    var weeks: [String: WeeklyParticipation] = [:]
    // Persist duplicate protection even when somebody leaves, rejoins, or edits a username.
    var rewardedTexts: Set<String> = []

    var level: Int { GrowthRules.thresholds.filter { points >= $0 }.count }
    var stage: String { GrowthRules.stages[max(0, min(level - 1, 4))] }
    var nextThreshold: Int? { level < 5 ? GrowthRules.thresholds[level] : nil }
    var progress: Double {
        guard let nextThreshold else { return 1 }
        let floor = GrowthRules.thresholds[max(0, level - 1)]
        return Double(points - floor) / Double(nextThreshold - floor)
    }
}

struct WeeklyParticipation: Codable, Equatable {
    var messageCounts: [String: Int] = [:]
    var participants: Set<String> = []
    var repliedToMembers: Set<String> = []
    var challenges: [String: String] = [:]
    var activities: [String: String] = [:]
}

struct DemoMember: Identifiable {
    let id: String
    let name: String
    let avatar: Int

    static let all = [
        DemoMember(id: "demo-moss", name: "MossOtter", avatar: 0),
        DemoMember(id: "demo-orbit", name: "OrbitFern", avatar: 1),
        DemoMember(id: "demo-pebble", name: "PebbleFox", avatar: 2),
        DemoMember(id: "demo-kiwi", name: "KiwiSprout", avatar: 3),
        DemoMember(id: "demo-echo", name: "EchoLeaf", avatar: 0)
    ]
}

struct DemoSettings: Codable, Equatable {
    var profileVisibility = "Joined Huddles"
    var messagesFrom = "Group conversations only"
    var messageUpdates = true
    var quietHours = false
    var quietStart = 22
    var quietEnd = 8
}

struct LocalReport: Identifiable, Codable, Equatable {
    var id = UUID()
    let subject: String
    let reason: String
    var date = Date()
}

extension LocalData {
    static let localMemberID = "local-user"

    mutating func join(_ huddle: Huddle) {
        joined.insert(huddle.id)
        if messages[huddle.id] == nil {
            // This is sample content; merely opening or joining never awards growth.
            messages[huddle.id] = [
                DemoMessage(author: "MossOtter", text: "Welcome! What do you enjoy about \(huddle.name.lowercased())?",
                            isMine: false, authorID: "demo-moss")
            ]
        }
    }

    func weeklyParticipation(in huddleID: String, at date: Date = Date()) -> WeeklyParticipation {
        growth[huddleID]?.weeks[GrowthRules.weekID(at: date)] ?? WeeklyParticipation()
    }

    @discardableResult
    mutating func sendMessage(_ text: String, in huddle: Huddle, replyTo: UUID? = nil,
                              member: DemoMember? = nil, at date: Date = Date()) -> Int {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard joined.contains(huddle.id), !trimmed.isEmpty, trimmed.count <= 2000 else { return 0 }
        let memberID = member?.id ?? Self.localMemberID
        guard !blocked.contains(memberID) else { return 0 }
        let parent = messages[huddle.id]?.first(where: { $0.id == replyTo })
        messages[huddle.id, default: []].append(
            DemoMessage(author: member?.name ?? profile.username, text: trimmed,
                        isMine: member == nil, authorID: memberID, replyTo: parent?.id)
        )
        var plant = growth[huddle.id] ?? GrowthState()
        let fingerprint = GrowthRules.normalized(trimmed)
        guard GrowthRules.qualifies(trimmed), !plant.rewardedTexts.contains(fingerprint) else { return 0 }
        let weekID = GrowthRules.weekID(at: date)
        var week = plant.weeks[weekID] ?? WeeklyParticipation()
        guard week.messageCounts[memberID, default: 0] < GrowthRules.messagesPerMemberPerWeek else { return 0 }

        var earned = GrowthRules.messagePoints
        if !week.participants.contains(memberID), !week.participants.isEmpty {
            earned += GrowthRules.newParticipantPoints
        }
        week.participants.insert(memberID)
        week.messageCounts[memberID, default: 0] += 1

        if let parent, let otherID = parent.authorID, otherID != memberID,
           !blocked.contains(otherID) {
            let replyKey = memberID + ":" + otherID
            if week.repliedToMembers.insert(replyKey).inserted {
                earned += GrowthRules.replyPoints
            }
        }
        plant.rewardedTexts.insert(fingerprint)
        plant.weeks[weekID] = week
        plant.points += earned
        growth[huddle.id] = plant
        return earned
    }

    @discardableResult
    mutating func contribute(_ text: String, in huddle: Huddle, challenge: Bool,
                             at date: Date = Date()) -> Int {
        guard joined.contains(huddle.id), GrowthRules.qualifies(text), text.count <= 2000 else { return 0 }
        var plant = growth[huddle.id] ?? GrowthState()
        let weekID = GrowthRules.weekID(at: date)
        var week = plant.weeks[weekID] ?? WeeklyParticipation()
        let memberID = Self.localMemberID
        let fingerprint = GrowthRules.normalized(text)
        guard !plant.rewardedTexts.contains(fingerprint) else { return 0 }
        if challenge {
            guard week.challenges[memberID] == nil else { return 0 }
            week.challenges[memberID] = text
        } else {
            guard week.activities[memberID] == nil else { return 0 }
            week.activities[memberID] = text
        }
        let earned = challenge ? GrowthRules.challengePoints : GrowthRules.activityPoints
        plant.points += earned
        plant.rewardedTexts.insert(fingerprint)
        plant.weeks[weekID] = week
        growth[huddle.id] = plant
        // Contributions are visible in the conversation, without a second message reward.
        messages[huddle.id, default: []].append(
            DemoMessage(author: profile.username,
                        text: "\(challenge ? "Weekly challenge" : "Huddle activity"): \(text)",
                        authorID: memberID)
        )
        return earned
    }

    mutating func simulateNextMember(in huddle: Huddle, at date: Date = Date()) -> Bool {
        let week = weeklyParticipation(in: huddle.id, at: date)
        guard let member = DemoMember.all.first(where: {
            !week.participants.contains($0.id) && !blocked.contains($0.id)
        }), joined.contains(huddle.id) else { return false }
        let ideas = [
            "I enjoy sharing little discoveries and hearing everyone's stories.",
            "Trying something new with friends helps me feel more confident.",
            "My favorite moments are when we learn something together.",
            "I would love to hear what inspired your latest experience.",
            "This week I made time for a hobby that brings me joy."
        ]
        let index = DemoMember.all.firstIndex(where: { $0.id == member.id }) ?? 0
        // One distinct, explicitly simulated participant per tap; not automatic incoming chat.
        sendMessage(ideas[index] + " Demo week \(GrowthRules.weekID(at: date)).",
                    in: huddle, member: member, at: date)
        return true
    }
}
