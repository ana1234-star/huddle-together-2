import Combine
import Foundation
import os

private let sessionLog = Logger(subsystem: "Anayeli.huddle-together", category: "session")

/// Which screen the root view should show.
enum HuddlePhase {
    case loading
    case welcome
    case auth
    case verifyEmail
    case onboarding
    case ready
}

/// Holds the Supabase session and the account-deletion request.
@MainActor
final class HuddleSession: ObservableObject {
    @Published var phase: HuddlePhase = .loading
    @Published var errorMessage: String?
    @Published var profile = StudentProfile()
    @Published var creatingAccount = false
    @Published var pendingEmail = ""

    private let repository: HuddleRepository
    private var userID: UUID?

    /// Huddles and joined-Huddle messages for the signed-in student.
    let communities: CommunityDirectory

    /// The signed-in Supabase user, when a session exists.
    var accountID: UUID? { userID }

    init(repository: HuddleRepository? = nil) {
        let repository = repository ?? SupabaseHuddleRepository()
        self.repository = repository
        communities = CommunityDirectory(repository: repository)
    }

    /// Restores a saved Supabase session, then opens onboarding or the tabs.
    func restore() async {
        do {
            userID = try await repository.currentUserID()
            guard let userID else {
                phase = .welcome
                return
            }
            profile = try await repository.loadProfile(userID: userID)
            phase = profile.completedOnboarding ? .ready : .onboarding
        } catch {
            phase = .welcome
            errorMessage = error.localizedDescription
        }
    }

    /// Opens the create-account or sign-in form.
    /// - Parameter creating: True for a new account, false for sign-in.
    func showAuth(creating: Bool) {
        creatingAccount = creating
        errorMessage = nil
        phase = .auth
    }

    /// Returns to the welcome screen.
    func showWelcome() {
        errorMessage = nil
        phase = .welcome
    }

    /// Creates an account and signs it in.
    /// - Parameters:
    ///   - email: The email address to register.
    ///   - password: The password to register.
    func createAccount(email: String, password: String) async {
        guard UniversityEmail.isSupported(email) else {
            errorMessage = "Use a supported university email address."
            return
        }
        do {
            userID = try await repository.signUp(email: email, password: password)
            profile = StudentProfile()
            errorMessage = nil
            phase = .onboarding
        } catch let error as HuddleRepositoryError where error == .confirmationRequired {
            pendingEmail = email
            errorMessage = nil
            phase = .verifyEmail
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Signs in an existing account.
    /// - Parameters:
    ///   - email: The account email.
    ///   - password: The account password.
    func signIn(email: String, password: String) async {
        await authenticate {
            try await self.repository.signIn(email: email, password: password)
        }
    }

    /// Deletes the signed-in account and returns to the account form.
    /// On failure the person stays signed in and `errorMessage` is set.
    func deleteAccount() async {
        do {
            let deletedID = userID
            try await repository.deleteAccount()
            if let deletedID { ProfileExtrasStore.remove(userID: deletedID) }
            userID = nil
            profile = StudentProfile()
            communities.clear()
            phase = .welcome
            errorMessage = nil
        } catch {
            sessionLog.error("Account deletion failed: \(error.localizedDescription, privacy: .public)")
            errorMessage = "Account deletion failed. You are still signed in."
        }
    }

    /// Signs out and returns to the account form.
    func signOut() async {
        do {
            try await repository.signOut()
            userID = nil
            profile = StudentProfile()
            communities.clear()
            phase = .welcome
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Clears the message shown above the screen.
    func dismissError() {
        errorMessage = nil
    }

    /// Saves the profile and opens the main tabs.
    /// - Parameters:
    ///   - profile: The profile entered during onboarding or editing.
    ///   - photoData: A new profile photo, or nil when the photo is unchanged.
    /// - Returns: True when the profile and photo were saved.
    func saveProfile(_ profile: StudentProfile, photoData: Data? = nil) async -> Bool {
        guard let userID else {
            errorMessage = "Sign in before saving your profile."
            return false
        }
        do {
            try await repository.saveProfile(profile, userID: userID, completedOnboarding: true)
            if let photoData {
                try ProfileExtrasStore.savePhoto(photoData, userID: userID)
            }
            var saved = profile
            saved.completedOnboarding = true
            self.profile = saved
            phase = .ready
            errorMessage = nil
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// Signs in, then opens onboarding or the main tabs.
    /// - Parameter action: The repository call that returns the user id.
    private func authenticate(_ action: () async throws -> UUID) async {
        do {
            let id = try await action()
            userID = id
            profile = try await repository.loadProfile(userID: id)
            phase = profile.completedOnboarding ? .ready : .onboarding
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
