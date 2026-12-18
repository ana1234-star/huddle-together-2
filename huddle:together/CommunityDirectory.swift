import Combine
import Foundation
import os

private let communityLog = Logger(subsystem: "Anayeli.huddle-together", category: "communities")

/// Loads Huddles and joined-Huddle messages for the signed-in student.
@MainActor
final class CommunityDirectory: ObservableObject {
    @Published var huddles: [CampusHuddle] = []
    @Published var updates: [HuddleUpdate] = []
    @Published var prompts: [StarterPrompt] = []
    @Published var forums: [CampusForum] = []
    @Published var homeForumPosts: [ForumPost] = []
    @Published var isLoading = false
    @Published var statusMessage: String?
    @Published var promptStatus: String?
    @Published var forumStatus: String?
    @Published var lastReportEmailed = false
    /// True when prompts are the built-in copy because the Supabase table is not installed yet.
    @Published var promptsAreLocal = false
    @Published var highlightedHuddleID: String?
    @Published var discoverableHuddleIDs: [String] = []
    @Published var releasedResponses: [HuddlePromptResponse] = []
    @Published var weekVotes: [HuddleVoteTotal] = []
    @Published var pendingInviteID: String?
    /// Increases after a block so open screens can reload.
    @Published var blockRevision = 0

    private let repository: HuddleRepository

    init(repository: HuddleRepository) {
        self.repository = repository
    }

    var joinedHuddles: [CampusHuddle] {
        huddles.filter(\.joined)
    }

    /// Reloads Huddles and recent messages from Supabase.
    func refresh() async {
        isLoading = true
        defer { isLoading = false }
        do {
            huddles = try await repository.loadCampusHuddles()
            updates = try await repository.loadHuddleUpdates()
            if discoverableHuddleIDs.isEmpty {
                shuffleDiscoverableHuddles()
            }
        } catch {
            communityLog.error("Community refresh failed: \(error.localizedDescription, privacy: .public)")
            statusMessage = "Communities could not be loaded. Pull to try again."
        }
        do {
            prompts = try await repository.loadStarterPrompts()
            promptsAreLocal = false
            promptStatus = nil
        } catch {
            communityLog.error("Starter prompts failed: \(error.localizedDescription, privacy: .public)")
            let text = error.localizedDescription
            if text.localizedCaseInsensitiveContains("starter_prompts") {
                prompts = StarterPrompt.bundled
                promptsAreLocal = true
                promptStatus = nil
            } else {
                promptsAreLocal = false
                promptStatus = "Conversation starters could not be loaded."
            }
        }
        do {
            forums = try await repository.loadForums()
            forumStatus = nil
        } catch {
            communityLog.error("Forums failed: \(error.localizedDescription, privacy: .public)")
            forumStatus = "Forums could not be loaded. Pull down to try again."
        }
        do {
            homeForumPosts = await hidingBlocked(try await repository.loadForumHome(), authorID: \.authorID)
        } catch {
            communityLog.error("Forum home feed failed: \(error.localizedDescription, privacy: .public)")
            homeForumPosts = []
        }
        do {
            var responses = try await repository.loadReleasedPromptResponses()
            for index in responses.indices {
                let huddleID = responses[index].huddleID
                if let name = huddles.first(where: { $0.id == huddleID })?.name {
                    responses[index].huddleName = name
                }
            }
            releasedResponses = responses
            weekVotes = try await repository.loadWeekVotes()
        } catch {
            communityLog.error("Huddle activity failed: \(error.localizedDescription, privacy: .public)")
            releasedResponses = []
            weekVotes = []
        }
    }

    /// Huddles in the rotating discover section.
    var discoverableHuddles: [CampusHuddle] {
        discoverableHuddleIDs.compactMap { id in huddles.first { $0.id == id } }
    }

    /// Huddles that share an interest with the signed-in student.
    /// - Parameter interests: Interests saved on the profile.
    /// - Returns: Matching Huddles. An empty list means none of those interests have a Huddle.
    func recommendedHuddles(matching interests: Set<String>) -> [CampusHuddle] {
        huddles.filter { huddle in
            huddle.interests.contains { interests.contains($0) } || interests.contains(huddle.name)
        }
    }

    /// Chooses three real Huddles to feature. Member counts stay unchanged.
    func shuffleDiscoverableHuddles() {
        discoverableHuddleIDs = Array(huddles.shuffled().prefix(3)).map(\.id)
        highlightedHuddleID = discoverableHuddleIDs.first
    }

    /// Saves a reply and reloads the prompts.
    /// - Parameters:
    ///   - promptID: The editorial prompt being answered.
    ///   - body: The student's reply.
    func respond(promptID: String, body: String) async {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            try await repository.addStarterResponse(promptID: promptID, body: trimmed)
            prompts = try await repository.loadStarterPrompts()
            promptStatus = nil
        } catch {
            communityLog.error("Starter reply failed: \(error.localizedDescription, privacy: .public)")
            promptStatus = "That reply could not be saved."
        }
    }

    /// Deletes one reply written by the signed-in student.
    /// - Parameter id: The reply id.
    func deleteResponse(id: UUID) async {
        do {
            try await repository.deleteStarterResponse(id: id)
            prompts = try await repository.loadStarterPrompts()
            promptStatus = nil
        } catch {
            communityLog.error("Starter reply delete failed: \(error.localizedDescription, privacy: .public)")
            promptStatus = "That reply could not be removed."
        }
    }

    /// Joins a Huddle and reloads the list.
    /// - Parameter id: The Huddle id.
    func join(id: String) async {
        await changeMembership(id: id, joining: true)
    }

    /// Leaves a Huddle and reloads the list.
    /// - Parameter id: The Huddle id.
    func leave(id: String) async {
        await changeMembership(id: id, joining: false)
    }

    /// Picks one real Huddle the student has not joined.
    func highlightRandomHuddle() {
        guard !huddles.isEmpty else {
            statusMessage = "No Huddles are in the database yet."
            return
        }
        shuffleDiscoverableHuddles()
        statusMessage = nil
    }

    /// Removes community data after sign-out or account deletion.
    func clear() {
        huddles = []
        updates = []
        prompts = []
        forums = []
        homeForumPosts = []
        statusMessage = nil
        promptStatus = nil
        forumStatus = nil
        promptsAreLocal = false
        highlightedHuddleID = nil
        discoverableHuddleIDs = []
        releasedResponses = []
        weekVotes = []
        pendingInviteID = nil
    }

    /// Huddles whose name, description, or interests match the search and category.
    /// - Parameters:
    ///   - search: Text typed in the search bar.
    ///   - category: A category chip, or nil for every Huddle.
    /// - Returns: The matching Huddles.
    func filteredHuddles(search: String, category: String?) -> [CampusHuddle] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return huddles.filter { huddle in
            let categoryMatches = category == nil || huddle.interests.contains(category ?? "") || huddle.name == category
            let searchMatches = query.isEmpty
                || huddle.name.lowercased().contains(query)
                || huddle.description.lowercased().contains(query)
                || huddle.interests.contains { $0.lowercased().contains(query) }
            return categoryMatches && searchMatches
        }
    }

    var joinedForums: [CampusForum] {
        forums.filter(\.joined)
    }

    /// Forums whose category or name matches the student's interests.
    /// - Parameter interests: Interests saved on the profile.
    /// - Returns: Matching forums. An empty list means none of those interests have a forum.
    func recommendedForums(matching interests: Set<String>) -> [CampusForum] {
        forums.filter { forum in
            interests.contains { interest in
                forum.category.caseInsensitiveCompare(interest) == .orderedSame
                    || forum.name.caseInsensitiveCompare(interest) == .orderedSame
            }
        }
    }

    /// Joins a forum and reloads the lists.
    /// - Parameter id: The forum id.
    func joinForum(id: UUID) async {
        await changeForum(id: id, joining: true)
    }

    /// Leaves a forum and reloads the lists.
    /// - Parameter id: The forum id.
    func leaveForum(id: UUID) async {
        await changeForum(id: id, joining: false)
    }

    /// Creates a forum, then reloads Discover.
    /// - Parameters:
    ///   - name: The forum name.
    ///   - description: What the forum is for.
    ///   - category: The chosen category.
    ///   - openingQuestion: The question shown on the card.
    ///   - coverData: Optional JPEG cover.
    /// - Returns: The new forum id, or nil when creation fails.
    func createForum(name: String, description: String, category: String, openingQuestion: String, coverData: Data?) async -> UUID? {
        do {
            let id = try await repository.createForum(
                name: name,
                description: description,
                category: category,
                openingQuestion: openingQuestion,
                coverData: coverData
            )
            forums = try await repository.loadForums()
            forumStatus = nil
            return id
        } catch {
            communityLog.error("Forum create failed: \(error.localizedDescription, privacy: .public)")
            let text = error.localizedDescription
            forumStatus = text.localizedCaseInsensitiveContains("duplicate") || text.localizedCaseInsensitiveContains("slug")
                ? "A forum with that name already exists."
                : "That forum could not be created."
            return nil
        }
    }

    /// Publishes a post, then reloads forum activity.
    /// - Parameters:
    ///   - forumID: The forum that will contain the post.
    ///   - body: The post text.
    /// - Returns: True when the post was saved.
    func publishPost(forumID: UUID, body: String) async -> Bool {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        do {
            try await repository.createForumPost(forumID: forumID, body: trimmed)
            try await reloadForumActivity()
            return true
        } catch {
            communityLog.error("Forum post failed: \(error.localizedDescription, privacy: .public)")
            forumStatus = "That post could not be published. Join the forum first."
            return false
        }
    }

    /// Saves an edit to the student's own post.
    /// - Parameters:
    ///   - id: The post id.
    ///   - body: The replacement text.
    /// - Returns: True when the edit was saved.
    func editPost(id: UUID, body: String) async -> Bool {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        do {
            try await repository.updateForumPost(id: id, body: trimmed)
            try await reloadForumActivity()
            return true
        } catch {
            communityLog.error("Forum edit failed: \(error.localizedDescription, privacy: .public)")
            forumStatus = "That post could not be edited."
            return false
        }
    }

    /// Deletes the student's own post.
    /// - Parameter id: The post id.
    func deletePost(id: UUID) async {
        do {
            try await repository.deleteForumPost(id: id)
            try await reloadForumActivity()
        } catch {
            communityLog.error("Forum delete failed: \(error.localizedDescription, privacy: .public)")
            forumStatus = "That post could not be deleted."
        }
    }

    /// Likes or unlikes a post.
    /// - Parameters:
    ///   - postID: The post id.
    ///   - liked: True to like, false to remove the like.
    func setLiked(_ liked: Bool, postID: UUID) async {
        do {
            try await repository.setForumPostLiked(postID: postID, liked: liked)
            try await reloadForumActivity()
        } catch {
            communityLog.error("Forum like failed: \(error.localizedDescription, privacy: .public)")
            forumStatus = "That like could not be saved."
        }
    }

    /// Loads the posts inside one forum.
    /// - Parameter forumID: The forum to open.
    /// - Returns: Anonymous posts, newest first.
    /// - Throws: A database error when the posts cannot be read.
    func posts(in forumID: UUID) async throws -> [ForumPost] {
        await hidingBlocked(try await repository.loadForumPosts(forumID: forumID), authorID: \.authorID)
    }

    /// Loads comments on one post.
    /// - Parameter postID: The post to open.
    /// - Returns: Anonymous comments in chronological order.
    /// - Throws: A database error when comments cannot be read.
    func comments(on postID: UUID) async throws -> [ForumComment] {
        await hidingBlocked(try await repository.loadForumComments(postID: postID), authorID: \.authorID)
    }

    /// Blocks a known author and reloads the lists that show their posts.
    /// - Parameter userID: The author to hide.
    /// - Returns: True when the block was saved.
    func block(userID: UUID) async -> Bool {
        await saveBlock {
            try await repository.block(userID: userID)
        }
    }

    /// Blocks the author of one post, comment, message, or reply.
    /// - Parameter subject: A kind and id, such as `forum_post:<uuid>`.
    /// - Returns: True when the block was saved.
    func blockAuthor(subject: String) async -> Bool {
        await saveBlock {
            try await repository.blockAuthor(subject: subject)
        }
    }

    /// Drops items written by someone the student has blocked.
    /// - Parameters:
    ///   - items: The loaded rows.
    ///   - authorID: How to read the author from one row.
    /// - Returns: Rows that should still be shown.
    private func hidingBlocked<Item>(_ items: [Item], authorID: (Item) -> UUID?) async -> [Item] {
        let blocked = (try? await repository.blockedAuthorIDs()) ?? []
        guard !blocked.isEmpty else { return items }
        return items.filter { item in
            guard let authorID = authorID(item) else { return true }
            return !blocked.contains(authorID)
        }
    }

    private func saveBlock(_ action: () async throws -> Void) async -> Bool {
        do {
            try await action()
            blockRevision += 1
            await refresh()
            forumStatus = nil
            return true
        } catch {
            communityLog.error("Block failed: \(error.localizedDescription, privacy: .public)")
            forumStatus = "That person could not be blocked."
            return false
        }
    }

    /// Saves a comment or reply from a forum member.
    /// - Parameters:
    ///   - postID: The post being discussed.
    ///   - parentID: The comment being replied to, or nil.
    ///   - body: The comment text.
    /// - Returns: True when the comment was saved.
    func addComment(postID: UUID, parentID: UUID?, body: String) async -> Bool {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        do {
            try await repository.addForumComment(postID: postID, parentID: parentID, body: trimmed)
            try await reloadForumActivity()
            return true
        } catch {
            communityLog.error("Forum comment failed: \(error.localizedDescription, privacy: .public)")
            forumStatus = "That comment could not be posted. Join the forum first."
            return false
        }
    }

    /// Saves an edit to a comment the signed-in student wrote.
    /// - Parameters:
    ///   - id: The comment id.
    ///   - body: The replacement text.
    /// - Returns: True when the edit was saved.
    func editComment(id: UUID, body: String) async -> Bool {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        do {
            try await repository.updateForumComment(id: id, body: trimmed)
            return true
        } catch {
            communityLog.error("Comment edit failed: \(error.localizedDescription, privacy: .public)")
            forumStatus = "That comment could not be edited."
            return false
        }
    }

    /// Deletes a comment the signed-in student wrote.
    /// - Parameter id: The comment id.
    func deleteComment(id: UUID) async {
        do {
            try await repository.deleteForumComment(id: id)
            try await reloadForumActivity()
        } catch {
            communityLog.error("Comment delete failed: \(error.localizedDescription, privacy: .public)")
            forumStatus = "That comment could not be deleted."
        }
    }

    /// Saves a report and emails it to the Huddle review inbox.
    /// - Parameters:
    ///   - subject: What was reported.
    ///   - reason: The selected reason and extra detail.
    /// - Returns: True when the report was saved.
    func report(subject: String, reason: String) async -> Bool {
        lastReportEmailed = false
        do {
            let reportID = try await repository.submitReport(subject: subject, reason: reason)
            do {
                try await repository.emailReport(id: reportID, subject: subject, reason: reason)
                lastReportEmailed = true
                forumStatus = nil
            } catch {
                communityLog.error("Report email failed: \(error.localizedDescription, privacy: .public)")
                forumStatus = "Report saved. The review email could not be sent."
            }
            return true
        } catch {
            communityLog.error("Report failed: \(error.localizedDescription, privacy: .public)")
            forumStatus = "That report could not be saved."
            return false
        }
    }

    private func changeForum(id: UUID, joining: Bool) async {
        do {
            if joining {
                try await repository.joinForum(id: id)
            } else {
                try await repository.leaveForum(id: id)
            }
            try await reloadForumActivity()
        } catch {
            communityLog.error("Forum membership failed: \(error.localizedDescription, privacy: .public)")
            forumStatus = "That forum could not be updated."
        }
    }

    private func reloadForumActivity() async throws {
        forums = try await repository.loadForums()
        homeForumPosts = try await repository.loadForumHome()
        forumStatus = nil
    }

    private func changeMembership(id: String, joining: Bool) async {
        do {
            if joining {
                try await repository.joinHuddle(id: id)
            } else {
                try await repository.leaveHuddle(id: id)
            }
            statusMessage = nil
            await refresh()
        } catch {
            communityLog.error("Membership change failed: \(error.localizedDescription, privacy: .public)")
            let text = error.localizedDescription
            statusMessage = text.localizedCaseInsensitiveContains("full")
                ? "This Huddle is full right now."
                : "That Huddle could not be updated. Try again."
        }
    }
}

extension CommunityDirectory {
    /// Loads the conversation for one joined Huddle.
    /// - Parameter huddleID: The Huddle id.
    /// - Returns: Messages in the order they were sent.
    /// - Throws: A database error when the messages cannot be read.
    func messages(in huddleID: String) async throws -> [HuddleMessage] {
        try await repository.loadHuddleMessages(huddleID: huddleID)
    }

    /// Sends a message, then reloads the home feed.
    /// - Parameters:
    ///   - huddleID: The Huddle id.
    ///   - text: The message text.
    /// - Returns: True when the message was saved.
    func sendMessage(huddleID: String, text: String) async -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        do {
            try await repository.sendHuddleMessage(huddleID: huddleID, text: trimmed)
            updates = try await repository.loadHuddleUpdates()
            return true
        } catch {
            communityLog.error("Huddle message failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    /// Updates a message the signed-in student wrote.
    /// - Parameters:
    ///   - id: The message id.
    ///   - text: The replacement text.
    /// - Returns: True when the edit was saved.
    func editMessage(id: UUID, text: String) async -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        do {
            try await repository.updateHuddleMessage(id: id, text: trimmed)
            updates = try await repository.loadHuddleUpdates()
            return true
        } catch {
            communityLog.error("Huddle message edit failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    /// Deletes a message the signed-in student wrote.
    /// - Parameter id: The message id.
    /// - Returns: True when the message was removed.
    func deleteMessage(id: UUID) async -> Bool {
        do {
            try await repository.deleteHuddleMessage(id: id)
            updates = try await repository.loadHuddleUpdates()
            return true
        } catch {
            communityLog.error("Huddle message delete failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    /// The signed-in student's answer to today's question, if they wrote one.
    /// - Parameter huddleID: The Huddle id.
    /// - Returns: The answer, or nil when they have not answered today.
    /// - Throws: A database error when the answer cannot be read.
    func todayResponse(huddleID: String) async throws -> HuddlePromptResponse? {
        try await repository.myPromptResponse(huddleID: huddleID)
    }

    /// Saves today's Huddle answer. It stays inside the Huddle until the next day.
    /// - Parameters:
    ///   - huddleID: The Huddle id.
    ///   - promptText: The question being answered.
    ///   - body: The student's answer.
    /// - Returns: True when the answer was saved.
    func answerPrompt(huddleID: String, promptText: String, body: String) async -> Bool {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        do {
            try await repository.savePromptResponse(huddleID: huddleID, promptText: promptText, body: trimmed)
            return true
        } catch {
            communityLog.error("Prompt response failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    /// Likes or unlikes a released anonymous response.
    /// - Parameters:
    ///   - id: The response id.
    ///   - liked: True to like, false to remove the like.
    func likeReleased(_ liked: Bool, id: UUID) async {
        do {
            try await repository.setPromptResponseLiked(id: id, liked: liked)
            await reloadReleased()
        } catch {
            communityLog.error("Prompt like failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Loads replies on one anonymous response.
    /// - Parameter responseID: The response id.
    /// - Returns: Replies in the order they were sent.
    /// - Throws: A database error when the replies cannot be read.
    func replies(on responseID: UUID) async throws -> [HuddlePromptReply] {
        try await repository.loadPromptReplies(responseID: responseID)
    }

    /// Adds a reply on a released anonymous response.
    /// - Parameters:
    ///   - responseID: The response id.
    ///   - body: The reply text.
    /// - Returns: True when the reply was saved.
    func addReply(responseID: UUID, body: String) async -> Bool {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        do {
            try await repository.addPromptReply(responseID: responseID, body: trimmed)
            await reloadReleased()
            return true
        } catch {
            communityLog.error("Prompt reply failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    /// Updates a reply the signed-in student wrote.
    /// - Parameters:
    ///   - id: The reply id.
    ///   - body: The replacement text.
    /// - Returns: True when the edit was saved.
    func editReply(id: UUID, body: String) async -> Bool {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        do {
            try await repository.updatePromptReply(id: id, body: trimmed)
            return true
        } catch {
            communityLog.error("Prompt reply edit failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    /// Deletes a reply the signed-in student wrote.
    /// - Parameter id: The reply id.
    /// - Returns: True when the reply was removed.
    func deleteReply(id: UUID) async -> Bool {
        do {
            try await repository.deletePromptReply(id: id)
            await reloadReleased()
            return true
        } catch {
            communityLog.error("Prompt reply delete failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    /// Updates an anonymous response the signed-in student wrote.
    /// - Parameters:
    ///   - id: The response id.
    ///   - body: The replacement text.
    /// - Returns: True when the edit was saved.
    func editReleased(id: UUID, body: String) async -> Bool {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        do {
            try await repository.updatePromptResponse(id: id, body: trimmed)
            await reloadReleased()
            return true
        } catch {
            communityLog.error("Prompt response edit failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    /// Deletes an anonymous response the signed-in student wrote.
    /// - Parameter id: The response id.
    func deleteReleased(id: UUID) async {
        do {
            try await repository.deletePromptResponse(id: id)
            await reloadReleased()
        } catch {
            communityLog.error("Prompt response delete failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Casts this week's vote for a joined Huddle.
    /// - Parameter id: The Huddle id.
    /// - Returns: True when the vote was saved.
    func vote(for id: String) async -> Bool {
        do {
            try await repository.voteForHuddle(id: id)
            weekVotes = try await repository.loadWeekVotes()
            return true
        } catch {
            communityLog.error("Huddle vote failed: \(error.localizedDescription, privacy: .public)")
            statusMessage = "That vote could not be saved."
            return false
        }
    }

    private func reloadReleased() async {
        do {
            var responses = try await repository.loadReleasedPromptResponses()
            for index in responses.indices {
                let huddleID = responses[index].huddleID
                if let name = huddles.first(where: { $0.id == huddleID })?.name {
                    responses[index].huddleName = name
                }
            }
            releasedResponses = responses
        } catch {
            communityLog.error("Released responses failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
