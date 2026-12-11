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
    /// True when prompts are the built-in copy because the Supabase table is not installed yet.
    @Published var promptsAreLocal = false
    @Published var highlightedHuddleID: String?
    @Published var discoverableHuddleIDs: [String] = []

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
            homeForumPosts = try await repository.loadForumHome()
            forumStatus = nil
        } catch {
            communityLog.error("Forums failed: \(error.localizedDescription, privacy: .public)")
            forumStatus = "Forums could not be loaded. Run the forums update in Supabase, then pull to refresh."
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
        try await repository.loadForumPosts(forumID: forumID)
    }

    /// Loads comments on one post.
    /// - Parameter postID: The post to open.
    /// - Returns: Anonymous comments in chronological order.
    /// - Throws: A database error when comments cannot be read.
    func comments(on postID: UUID) async throws -> [ForumComment] {
        try await repository.loadForumComments(postID: postID)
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

    /// Saves a report of a post, comment, or forum.
    /// - Parameters:
    ///   - subject: What was reported.
    ///   - reason: The selected reason and extra detail.
    /// - Returns: True when the report was saved.
    func report(subject: String, reason: String) async -> Bool {
        do {
            try await repository.submitReport(subject: subject, reason: reason)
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
