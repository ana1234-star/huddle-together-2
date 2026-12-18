import Foundation

/// Failures the account screens can show without exposing database details.
enum HuddleRepositoryError: LocalizedError, Equatable {
    case missingConfiguration
    case confirmationRequired
    case notSignedIn

    var errorDescription: String? {
        switch self {
        case .missingConfiguration:
            "Add your Supabase project URL and anon key to Supabase.plist before signing in."
        case .confirmationRequired:
            "Confirm the email, then sign in."
        case .notSignedIn:
            "Sign in before continuing."
        }
    }
}

/// Signs in and deletes an account. Screens never talk to Supabase directly.
protocol HuddleRepository: AnyObject {
    /// The signed-in user, or nil when nobody is signed in.
    /// - Returns: The auth user id, or nil when the session is missing.
    /// - Throws: `HuddleRepositoryError.missingConfiguration` when Supabase.plist is still a placeholder.
    func currentUserID() async throws -> UUID?

    /// Creates an account and signs it in.
    /// - Parameters:
    ///   - email: The email address for the new account.
    ///   - password: The password for the new account.
    /// - Returns: The new user's id.
    /// - Throws: A sign-up error, or `HuddleRepositoryError.confirmationRequired` when email confirmation is still on.
    func signUp(email: String, password: String) async throws -> UUID

    /// Signs in an existing account.
    /// - Parameters:
    ///   - email: The account email.
    ///   - password: The account password.
    /// - Returns: The signed-in user's id.
    /// - Throws: An authentication error when the credentials are rejected.
    func signIn(email: String, password: String) async throws -> UUID

    /// Ends the session on this device.
    /// - Throws: An error when the server cannot end the session.
    func signOut() async throws

    /// Permanently deletes the signed-in account through the delete-account function.
    /// - Throws: An error when deletion is rejected. The caller keeps the person signed in.
    func deleteAccount() async throws

    /// Loads the signed-in student's profile.
    /// - Parameter userID: The Supabase user id.
    /// - Returns: The stored profile, or an empty profile when the row is missing.
    /// - Throws: A database error when the profile cannot be read.
    func loadProfile(userID: UUID) async throws -> StudentProfile

    /// Writes the profile and whether onboarding is finished.
    /// - Parameters:
    ///   - profile: The name, username, bio, interests, and goals to store.
    ///   - userID: The Supabase user id.
    ///   - completedOnboarding: Whether the student finished onboarding.
    /// - Throws: A database error when the profile cannot be saved.
    func saveProfile(_ profile: StudentProfile, userID: UUID, completedOnboarding: Bool) async throws

    /// Loads every Huddle with a real member count and whether the student has joined.
    /// - Returns: The Huddles stored in Supabase.
    /// - Throws: A database error when the list cannot be read.
    func loadCampusHuddles() async throws -> [CampusHuddle]

    /// Loads recent messages from Huddles the student has joined.
    /// - Returns: Updates newest first. An empty list means there is no activity yet.
    /// - Throws: A database error when messages cannot be read.
    func loadHuddleUpdates() async throws -> [HuddleUpdate]

    /// Joins a Huddle through the existing database function.
    /// - Parameter id: The Huddle id.
    /// - Throws: An error when the Huddle is missing or already at its saved capacity.
    func joinHuddle(id: String) async throws

    /// Marks the student's membership as left.
    /// - Parameter id: The Huddle id.
    /// - Throws: A database error when the membership cannot be updated.
    func leaveHuddle(id: String) async throws

    /// Loads active editorial prompts and the real replies saved under them.
    /// - Returns: Prompts in display order. An empty list means none are active.
    /// - Throws: A database error when the prompts cannot be read.
    func loadStarterPrompts() async throws -> [StarterPrompt]

    /// Saves the signed-in student's reply to an editorial prompt.
    /// - Parameters:
    ///   - promptID: The prompt being answered.
    ///   - body: The reply text.
    /// - Throws: A database error when the reply cannot be saved.
    func addStarterResponse(promptID: String, body: String) async throws

    /// Deletes one of the signed-in student's replies.
    /// - Parameter id: The reply id.
    /// - Throws: A database error when the reply cannot be deleted.
    func deleteStarterResponse(id: UUID) async throws

    /// Loads forums with real member counts and whether the student has joined.
    /// - Returns: Every forum, including app-provided ones that have no posts yet.
    /// - Throws: A database error when forums cannot be read.
    func loadForums() async throws -> [CampusForum]

    /// Loads anonymous posts from forums the student has joined.
    /// - Returns: Recent posts. An empty list means there is no forum activity yet.
    /// - Throws: A database error when the feed cannot be read.
    func loadForumHome() async throws -> [ForumPost]

    /// Loads anonymous posts inside one forum.
    /// - Parameter forumID: The forum to open.
    /// - Returns: Posts newest first.
    /// - Throws: A database error when the posts cannot be read.
    func loadForumPosts(forumID: UUID) async throws -> [ForumPost]

    /// Loads anonymous comments and replies on one post.
    /// - Parameter postID: The post to open.
    /// - Returns: Comments in chronological order.
    /// - Throws: A database error when comments cannot be read.
    func loadForumComments(postID: UUID) async throws -> [ForumComment]

    /// Publishes a forum and joins the creator to it.
    /// - Parameters:
    ///   - name: The forum name.
    ///   - description: What the forum is for.
    ///   - category: The chosen category.
    ///   - openingQuestion: The first question shown on the card. Empty when there is none.
    ///   - coverData: Optional JPEG cover. The forum is still created when the upload fails.
    /// - Returns: The new forum id.
    /// - Throws: A database error when the forum cannot be created.
    func createForum(name: String, description: String, category: String, openingQuestion: String, coverData: Data?) async throws -> UUID

    /// Joins a forum immediately.
    /// - Parameter id: The forum id.
    /// - Throws: A database error when the membership cannot be saved.
    func joinForum(id: UUID) async throws

    /// Leaves a forum.
    /// - Parameter id: The forum id.
    /// - Throws: A database error when the membership cannot be updated.
    func leaveForum(id: UUID) async throws

    /// Publishes an anonymous forum post for the signed-in member.
    /// - Parameters:
    ///   - forumID: The forum that will contain the post.
    ///   - body: The post text.
    /// - Throws: A database error when the student has not joined or the post is rejected.
    func createForumPost(forumID: UUID, body: String) async throws

    /// Updates a post the signed-in student wrote.
    /// - Parameters:
    ///   - id: The post id.
    ///   - body: The replacement text.
    /// - Throws: A database error when the student does not own the post.
    func updateForumPost(id: UUID, body: String) async throws

    /// Deletes a post the signed-in student wrote.
    /// - Parameter id: The post id.
    /// - Throws: A database error when the student does not own the post.
    func deleteForumPost(id: UUID) async throws

    /// Adds or removes the signed-in student's like.
    /// - Parameters:
    ///   - postID: The post to like.
    ///   - liked: True to like, false to remove the like.
    /// - Throws: A database error when the like cannot be saved.
    func setForumPostLiked(postID: UUID, liked: Bool) async throws

    /// Adds an anonymous comment or reply.
    /// - Parameters:
    ///   - postID: The post being discussed.
    ///   - parentID: The comment being replied to, or nil for a new comment.
    ///   - body: The comment text.
    /// - Throws: A database error when the student has not joined the forum.
    func addForumComment(postID: UUID, parentID: UUID?, body: String) async throws

    /// Deletes a comment the signed-in student wrote.
    /// - Parameter id: The comment id.
    /// - Throws: A database error when the student does not own the comment.
    func deleteForumComment(id: UUID) async throws

    /// Updates a comment the signed-in student wrote.
    /// - Parameters:
    ///   - id: The comment id.
    ///   - body: The replacement text.
    /// - Throws: A database error when the student does not own the comment.
    func updateForumComment(id: UUID, body: String) async throws

    /// Loads messages in one joined Huddle.
    /// - Parameter huddleID: The Huddle id.
    /// - Returns: Messages in the order they were sent.
    /// - Throws: A database error when the student has not joined.
    func loadHuddleMessages(huddleID: String) async throws -> [HuddleMessage]

    /// Sends a message in a joined Huddle.
    /// - Parameters:
    ///   - huddleID: The Huddle id.
    ///   - text: The message text.
    /// - Throws: A database error when the student has not joined.
    func sendHuddleMessage(huddleID: String, text: String) async throws

    /// Updates a Huddle message the signed-in student wrote.
    /// - Parameters:
    ///   - id: The message id.
    ///   - text: The replacement text.
    /// - Throws: A database error when the student does not own the message.
    func updateHuddleMessage(id: UUID, text: String) async throws

    /// Deletes a Huddle message the signed-in student wrote.
    /// - Parameter id: The message id.
    /// - Throws: A database error when the student does not own the message.
    func deleteHuddleMessage(id: UUID) async throws

    /// Loads prompt answers that are old enough to show on Home.
    /// - Returns: Anonymous responses from previous days.
    /// - Throws: A database error when the responses cannot be read.
    func loadReleasedPromptResponses() async throws -> [HuddlePromptResponse]

    /// Loads the signed-in student's answer to today's Huddle question.
    /// - Parameter huddleID: The Huddle id.
    /// - Returns: The answer, or nil when they have not answered today.
    /// - Throws: A database error when the answer cannot be read.
    func myPromptResponse(huddleID: String) async throws -> HuddlePromptResponse?

    /// Saves today's answer for a joined Huddle.
    /// - Parameters:
    ///   - huddleID: The Huddle id.
    ///   - promptText: The question being answered.
    ///   - body: The student's answer.
    /// - Throws: A database error when the student has not joined.
    func savePromptResponse(huddleID: String, promptText: String, body: String) async throws

    /// Updates an answer the signed-in student wrote.
    /// - Parameters:
    ///   - id: The response id.
    ///   - body: The replacement text.
    /// - Throws: A database error when the student does not own the answer.
    func updatePromptResponse(id: UUID, body: String) async throws

    /// Deletes an answer the signed-in student wrote.
    /// - Parameter id: The response id.
    /// - Throws: A database error when the student does not own the answer.
    func deletePromptResponse(id: UUID) async throws

    /// Adds or removes a like on a released Huddle response.
    /// - Parameters:
    ///   - id: The response id.
    ///   - liked: True to like, false to remove the like.
    /// - Throws: A database error when the like cannot be saved.
    func setPromptResponseLiked(id: UUID, liked: Bool) async throws

    /// Loads replies on one released Huddle response.
    /// - Parameter responseID: The response id.
    /// - Returns: Replies in the order they were sent.
    /// - Throws: A database error when the replies cannot be read.
    func loadPromptReplies(responseID: UUID) async throws -> [HuddlePromptReply]

    /// Adds a reply on a released Huddle response.
    /// - Parameters:
    ///   - responseID: The response id.
    ///   - body: The reply text.
    /// - Throws: A database error when the reply cannot be saved.
    func addPromptReply(responseID: UUID, body: String) async throws

    /// Updates a reply the signed-in student wrote.
    /// - Parameters:
    ///   - id: The reply id.
    ///   - body: The replacement text.
    /// - Throws: A database error when the student does not own the reply.
    func updatePromptReply(id: UUID, body: String) async throws

    /// Deletes a reply the signed-in student wrote.
    /// - Parameter id: The reply id.
    /// - Throws: A database error when the student does not own the reply.
    func deletePromptReply(id: UUID) async throws

    /// Loads this week's real Huddle vote totals.
    /// - Returns: One total for each Huddle that has a vote.
    /// - Throws: A database error when the totals cannot be read.
    func loadWeekVotes() async throws -> [HuddleVoteTotal]

    /// Casts the student's one vote for this week.
    /// - Parameter id: The Huddle id.
    /// - Throws: A database error when the student has not joined that Huddle.
    func voteForHuddle(id: String) async throws

    /// Saves a report for later review.
    /// - Parameters:
    ///   - subject: What was reported, such as a post or comment id.
    ///   - reason: The selected reason and any extra detail.
    /// - Returns: The saved report id.
    /// - Throws: A database error when the report cannot be saved.
    func submitReport(subject: String, reason: String) async throws -> UUID

    /// Emails one saved report to the Huddle review inbox.
    /// - Parameters:
    ///   - id: The report id returned by ``submitReport(subject:reason:)``.
    ///   - subject: What was reported.
    ///   - reason: The selected reason and any extra detail.
    /// - Throws: An error when the review email cannot be sent.
    func emailReport(id: UUID, subject: String, reason: String) async throws

    /// People the signed-in student has blocked.
    /// - Returns: Author ids whose posts should stay hidden.
    /// - Throws: A database error when the block list cannot be read.
    func blockedAuthorIDs() async throws -> Set<UUID>

    /// Hides future posts from one person. They are not notified.
    /// - Parameter userID: The author to block.
    /// - Throws: A database error when the block cannot be saved.
    func block(userID: UUID) async throws

    /// Blocks the author of one saved post, comment, message, or reply.
    /// - Parameter subject: A kind and id, such as `forum_post:<uuid>`.
    /// - Throws: A database error when that author cannot be blocked.
    func blockAuthor(subject: String) async throws
}
