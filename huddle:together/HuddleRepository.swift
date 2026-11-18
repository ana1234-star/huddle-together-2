import Foundation

/// A person visible inside a huddle the signed-in member has joined.
struct PublicMember: Identifiable, Codable, Equatable {
    let id: String
    let username: String
    let avatar: Int
    var contributedThisWeek: Bool
}

/// A report a moderator can open or resolve.
struct ReviewReport: Identifiable, Equatable {
    let id: UUID
    let subject: String
    let reason: String
    let date: Date
    var status: String
}

/// The account the screens draw, loaded from the database.
struct AccountSnapshot: Equatable {
    var data: LocalData
    var role: String
    var membersByHuddle: [String: [PublicMember]]
}

/// Failures the account screens can show without exposing database details.
enum HuddleRepositoryError: LocalizedError {
    case missingConfiguration
    case confirmationRequired
    case notSignedIn
    case accountDeletionFailed

    var errorDescription: String? {
        switch self {
        case .missingConfiguration:
            "Add your Supabase project URL and anon key to Supabase.plist before signing in."
        case .confirmationRequired:
            "Confirm the email, then sign in. For this prototype, turn off email confirmation in the Supabase Auth settings."
        case .notSignedIn:
            "Sign in before continuing."
        case .accountDeletionFailed:
            "Account deletion failed. You are still signed in."
        }
    }
}

/// Reads and writes the account. Screens never talk to the database directly.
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

    /// Ends the session and forgets the cached account.
    /// - Throws: An error when the server cannot end the session.
    func signOut() async throws

    /// Permanently deletes the signed-in account through the delete-account function.
    /// - Throws: `HuddleRepositoryError.accountDeletionFailed` when the server refuses the deletion. The session stays signed in.
    func deleteAccount() async throws

    /// Loads the profile, memberships, messages, blocks, and reports for the signed-in user.
    /// - Returns: The snapshot the screens display.
    /// - Throws: A load error. The caller keeps the last good snapshot.
    func loadAccount() async throws -> AccountSnapshot

    /// The last snapshot stored on this device for the signed-in user.
    /// - Parameter userID: The user whose cache should be read.
    /// - Returns: The cached snapshot, or nil when this device has none.
    func cachedAccount(for userID: UUID) -> AccountSnapshot?

    /// Writes the profile and the privacy settings.
    /// - Parameters:
    ///   - profile: The username, avatar, interests, and goals to store.
    ///   - settings: The visibility, messaging, and quiet-hour choices.
    ///   - userID: The signed-in user.
    ///   - completedOnboarding: Whether the profile is finished.
    /// - Throws: A save error. The caller keeps the previous profile on screen.
    func saveProfile(_ profile: UserProfile, settings: DemoSettings, userID: UUID, completedOnboarding: Bool) async throws

    /// Joins a huddle when it still has room. Rejoining keeps growth.
    /// - Parameter huddleID: The huddle to join.
    /// - Throws: An error when the huddle is full or the user is signed out.
    func join(huddleID: String) async throws

    /// Marks the membership as left without deleting growth.
    /// - Parameter huddleID: The huddle to leave.
    /// - Throws: An error when the membership cannot be updated.
    func leave(huddleID: String) async throws

    /// Stores one message and that member's growth for the huddle.
    /// - Parameters:
    ///   - message: The message to insert. Its id is kept so a realtime echo can be ignored.
    ///   - growth: The growth state after the local rules run.
    ///   - huddleID: The huddle that owns the message.
    ///   - userID: The author.
    /// - Throws: An error when the author is blocked, not a member, or has messages turned off.
    func send(_ message: DemoMessage, growth: GrowthState, in huddleID: String, userID: UUID) async throws

    /// Hides a member and records the block for every device.
    /// - Parameters:
    ///   - userID: The member to block.
    ///   - name: The name to show in the blocked list.
    ///   - blockerID: The signed-in user.
    /// - Throws: An error when the block cannot be saved.
    func block(userID: String, name: String, blockerID: UUID) async throws

    /// Removes a block.
    /// - Parameters:
    ///   - userID: The member to unblock.
    ///   - blockerID: The signed-in user.
    /// - Throws: An error when the block cannot be removed.
    func unblock(userID: String, blockerID: UUID) async throws

    /// Uploads a concern for a moderator.
    /// - Parameters:
    ///   - report: The concern to store.
    ///   - userID: The person filing it.
    /// - Throws: An error when the report cannot be saved.
    func submitReport(_ report: LocalReport, userID: UUID) async throws

    /// Open and resolved reports a moderator is allowed to read.
    /// - Returns: The queue, newest first.
    /// - Throws: An error when the user is not allowed to read the queue.
    func openReports() async throws -> [ReviewReport]

    /// Marks a report resolved without deleting the conversation.
    /// - Parameter id: The report to resolve.
    /// - Throws: An error when the user is not a moderator.
    func resolveReport(id: UUID) async throws

    /// Saves this device so a new message can send a push.
    /// - Parameters:
    ///   - token: The Apple push token.
    ///   - timezoneOffsetMinutes: The device offset used for quiet hours.
    /// - Throws: An error when the token cannot be saved.
    func registerDevice(token: String, timezoneOffsetMinutes: Int) async throws

    /// Listens for new messages and forwards each insert.
    /// - Parameter onInsert: Called with the message and its huddle id.
    func observeMessages(_ onInsert: @escaping (DemoMessage, String) -> Void) async
}
