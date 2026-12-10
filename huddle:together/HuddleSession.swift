import Combine
import Foundation
import os
import UserNotifications
#if os(iOS)
import UIKit
#endif

private let sessionLog = Logger(subsystem: "Anayeli.huddle-together", category: "session")

/// Which screen the root view should show.
enum HuddlePhase {
    case loading
    case signedOut
    case onboarding
    case ready
}

/// The screens' single place to read the account and ask the repository to change it.
@MainActor
final class HuddleSession: ObservableObject {
    @Published var data = LocalData()
    @Published var phase: HuddlePhase = .loading
    @Published var errorMessage: String?
    @Published var role = "member"
    @Published var pendingHuddleID: String?
    @Published private(set) var membersByHuddle: [String: [PublicMember]] = [:]

    private let repository: HuddleRepository
    private var userID: UUID?
    /// The Supabase account id, used to attach campus posts to the signed-in person.
    var accountID: UUID? { userID }
    private var savedProfile = UserProfile()
    private var savedSettings = DemoSettings()
    private let pushAskedKey = "huddle.didAskForPush"

    init(repository: HuddleRepository = SupabaseHuddleRepository()) {
        self.repository = repository
        PushBridge.shared.onToken = { [weak self] token in
            Task { await self?.registerDevice(token: token) }
        }
        PushBridge.shared.onOpen = { [weak self] huddleID in
            self?.pendingHuddleID = huddleID
        }
    }

    /// Members of a huddle the signed-in person is allowed to see.
    /// - Parameter huddleID: The huddle whose member list is needed.
    /// - Returns: Visible members. Profiles set to "Only me" are omitted for everyone else.
    func members(for huddleID: String) -> [PublicMember] {
        membersByHuddle[huddleID] ?? []
    }

    /// Restores the session and keeps the last good account when a refresh fails.
    func restore() async {
        do {
            guard let userID = try await repository.currentUserID() else {
                phase = .signedOut
                return
            }
            try await refresh(userID: userID, showLoading: phase == .loading)
            await listen()
            await registerIfAuthorized()
        } catch {
            phase = .signedOut
            errorMessage = error.localizedDescription
        }
    }

    /// Creates an account, then continues into onboarding.
    /// - Parameters:
    ///   - email: The email address to register.
    ///   - password: The password to register.
    func createAccount(email: String, password: String) async {
        await authenticate {
            try await self.repository.signUp(email: email, password: password)
        }
    }

    /// Signs in and opens onboarding or the main tabs.
    /// - Parameters:
    ///   - email: The account email.
    ///   - password: The account password.
    func signIn(email: String, password: String) async {
        await authenticate {
            try await self.repository.signIn(email: email, password: password)
        }
    }

    /// Deletes the signed-in account and returns to the sign-in screen.
    /// - Returns: Nothing. On failure the person stays signed in and `errorMessage` is set.
    func deleteAccount() async {
        do {
            try await repository.deleteAccount()
            userID = nil
            data = LocalData()
            membersByHuddle = [:]
            role = "member"
            phase = .signedOut
            errorMessage = nil
        } catch {
            sessionLog.error("Account deletion failed: \(error.localizedDescription, privacy: .public)")
            errorMessage = "Account deletion failed. You are still signed in."
        }
    }

    /// Signs out and returns to the sign-in screen.
    func signOut() async {
        do {
            try await repository.signOut()
            userID = nil
            data = LocalData()
            membersByHuddle = [:]
            role = "member"
            phase = .signedOut
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Saves the finished profile. The app stays on onboarding when the save fails.
    func completeOnboarding() async {
        data.profile.username = data.profile.username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard data.profile.isValid else { return }
        data.completedOnboarding = true
        await saveAccount(successPhase: .ready, failurePhase: .onboarding)
    }

    /// Saves profile edits and restores the previous profile when the save fails.
    func saveProfile() async {
        data.profile.username = data.profile.username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard data.profile != savedProfile || data.settings != savedSettings else { return }
        await saveAccount(successPhase: phase, failurePhase: phase, restoreProfileOnFailure: true)
    }

    /// Saves privacy and notification choices.
    func persistSettings() async {
        guard data.settings != savedSettings else { return }
        await saveAccount(successPhase: phase, failurePhase: phase, restoreSettingsOnFailure: true)
    }

    /// Joins a huddle on the server.
    /// - Parameter huddle: The huddle to join.
    /// - Returns: True when the membership is active.
    func join(_ huddle: Huddle) async -> Bool {
        if data.joined.contains(huddle.id) { return true }
        if data.displayedCount(for: huddle) >= huddle.capacity {
            errorMessage = "This huddle is full."
            return false
        }
        do {
            try await repository.join(huddleID: huddle.id)
            data.joined.insert(huddle.id)
            data.memberCounts[huddle.id, default: 0] += 1
            errorMessage = nil
            await refreshQuietly()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// Leaves a huddle without erasing its growth.
    /// - Parameter huddle: The huddle to leave.
    func leave(_ huddle: Huddle) async {
        do {
            try await repository.leave(huddleID: huddle.id)
            data.joined.remove(huddle.id)
            data.memberCounts[huddle.id] = max(0, (data.memberCounts[huddle.id] ?? 1) - 1)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Sends a message after the growth rules run, then stores the message and the points.
    /// - Parameters:
    ///   - text: The message body.
    ///   - huddle: The huddle that receives it.
    ///   - replyTo: The message being answered, if any.
    /// - Returns: Growth points earned. Zero means the message was saved without points, or it was refused.
    func send(_ text: String, in huddle: Huddle, replyTo: UUID?) async -> Int {
        guard data.settings.messagesFrom != "Nobody" else {
            errorMessage = "New messages are turned off in Settings."
            return 0
        }
        let snapshot = data
        let earned = data.sendMessage(text, in: huddle, replyTo: replyTo)
        guard let message = data.messages[huddle.id]?.last, message.text == text.trimmingCharacters(in: .whitespacesAndNewlines) else {
            return earned
        }
        guard let userID else {
            data = snapshot
            errorMessage = HuddleRepositoryError.notSignedIn.localizedDescription
            return 0
        }
        do {
            try await repository.send(message, growth: data.growth[huddle.id] ?? GrowthState(), in: huddle.id, userID: userID)
            errorMessage = nil
            return earned
        } catch {
            data = snapshot
            errorMessage = error.localizedDescription
            return 0
        }
    }

    /// Records a weekly contribution and stores the points on the membership.
    /// - Parameters:
    ///   - text: The contribution text.
    ///   - huddle: The huddle receiving it.
    ///   - challenge: True for the weekly challenge, false for the smaller activity.
    /// - Returns: The points earned, or zero when the rules or the server refuse it.
    func contribute(_ text: String, in huddle: Huddle, challenge: Bool) async -> Int {
        let snapshot = data
        let earned = data.contribute(text, in: huddle, challenge: challenge)
        guard earned > 0, let message = data.messages[huddle.id]?.last else { return earned }
        guard let userID else {
            data = snapshot
            errorMessage = HuddleRepositoryError.notSignedIn.localizedDescription
            return 0
        }
        do {
            try await repository.send(message, growth: data.growth[huddle.id] ?? GrowthState(), in: huddle.id, userID: userID)
            errorMessage = nil
            await refreshQuietly()
            return earned
        } catch {
            data = snapshot
            errorMessage = error.localizedDescription
            return 0
        }
    }

    /// Blocks a member on this device and on the server.
    /// - Parameters:
    ///   - userID: The member to block.
    ///   - name: The name shown in the blocked list.
    func block(userID: String, name: String) async {
        guard let blockerID = self.userID else { return }
        do {
            try await repository.block(userID: userID, name: name, blockerID: blockerID)
            data.blocked.insert(userID)
            data.blockedNames[userID] = name
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Removes a block.
    /// - Parameter userID: The member to unblock.
    func unblock(userID: String) async {
        guard let blockerID = self.userID else { return }
        do {
            try await repository.unblock(userID: userID, blockerID: blockerID)
            data.blocked.remove(userID)
            data.blockedNames.removeValue(forKey: userID)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Uploads a concern. The local list updates only after the server accepts it.
    /// - Parameters:
    ///   - subject: What the report is about.
    ///   - reason: The description, without contact details.
    /// - Returns: True when the report is stored.
    func submitReport(subject: String, reason: String) async -> Bool {
        let trimmed = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let userID else { return false }
        let report = LocalReport(subject: subject, reason: trimmed)
        do {
            try await repository.submitReport(report, userID: userID)
            data.reports.append(report)
            errorMessage = nil
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// Loads the moderator queue.
    /// - Returns: Reports the signed-in moderator can read, or an empty list when the load fails.
    func loadOpenReports() async -> [ReviewReport] {
        do {
            return try await repository.openReports()
        } catch {
            errorMessage = error.localizedDescription
            return []
        }
    }

    /// Resolves a report without deleting messages.
    /// - Parameter report: The report to close.
    /// - Returns: True when the status is saved.
    func resolve(_ report: ReviewReport) async -> Bool {
        do {
            try await repository.resolveReport(id: report.id)
            errorMessage = nil
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// Opens a conversation from `huddle://conversation/<id>`.
    /// - Parameter url: The URL the system delivered.
    func open(url: URL) {
        guard url.scheme == "huddle", url.host == "conversation" else { return }
        let huddleID = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard Huddle.samples.contains(where: { $0.id == huddleID }) else { return }
        pendingHuddleID = huddleID
    }

    /// Clears the banner.
    func dismissError() {
        errorMessage = nil
    }

    private func authenticate(_ action: () async throws -> UUID) async {
        do {
            let userID = try await action()
            try await refresh(userID: userID, showLoading: true)
            await listen()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func refresh(userID: UUID, showLoading: Bool) async throws {
        if showLoading { phase = .loading }
        self.userID = userID
        LocalData.localMemberID = userID.uuidString
        do {
            apply(try await repository.loadAccount())
        } catch {
            if let cached = repository.cachedAccount(for: userID) {
                apply(cached)
                errorMessage = "Couldn't refresh. Showing the last saved account."
                sessionLog.error("Account refresh failed: \(error.localizedDescription, privacy: .public)")
            } else {
                throw error
            }
        }
    }

    private func refreshQuietly() async {
        guard let userID else { return }
        do {
            apply(try await repository.loadAccount())
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func apply(_ snapshot: AccountSnapshot) {
        data = snapshot.data
        data.migrateInterests()
        role = snapshot.role
        membersByHuddle = snapshot.membersByHuddle
        savedProfile = data.profile
        savedSettings = data.settings
        phase = data.completedOnboarding && data.profile.isValid ? .ready : .onboarding
    }

    private func saveAccount(successPhase: HuddlePhase, failurePhase: HuddlePhase, restoreProfileOnFailure: Bool = false, restoreSettingsOnFailure: Bool = false) async {
        guard let userID else {
            errorMessage = HuddleRepositoryError.notSignedIn.localizedDescription
            return
        }
        let previousProfile = savedProfile
        let previousSettings = savedSettings
        do {
            try await repository.saveProfile(data.profile, settings: data.settings, userID: userID, completedOnboarding: data.completedOnboarding)
            savedProfile = data.profile
            savedSettings = data.settings
            phase = successPhase
            errorMessage = nil
        } catch {
            if restoreProfileOnFailure { data.profile = previousProfile }
            if restoreSettingsOnFailure { data.settings = previousSettings }
            if failurePhase == .onboarding { data.completedOnboarding = false }
            phase = failurePhase
            errorMessage = error.localizedDescription
        }
    }

    private func listen() async {
        await repository.observeMessages { [weak self] message, huddleID in
            Task { @MainActor in
                self?.receive(message, in: huddleID)
            }
        }
    }

    private func receive(_ message: DemoMessage, in huddleID: String) {
        var list = data.messages[huddleID] ?? []
        guard !list.contains(where: { $0.id == message.id }) else { return }
        list.append(message)
        data.messages[huddleID] = list
        guard message.authorID != userID?.uuidString else { return }
        Task { await requestPushPermissionIfNeeded() }
    }

    private func requestPushPermissionIfNeeded() async {
        guard !UserDefaults.standard.bool(forKey: pushAskedKey) else { return }
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
            UserDefaults.standard.set(true, forKey: pushAskedKey)
            if granted { registerForRemoteNotifications() }
        } catch {
            errorMessage = "Notifications could not be requested. \(error.localizedDescription)"
        }
    }

    private func registerIfAuthorized() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        guard settings.authorizationStatus == .authorized else { return }
        registerForRemoteNotifications()
    }

    private func registerForRemoteNotifications() {
        #if os(iOS)
        UIApplication.shared.registerForRemoteNotifications()
        #endif
    }

    private func registerDevice(token: String) async {
        let offset = TimeZone.current.secondsFromGMT() / 60
        do {
            try await repository.registerDevice(token: token, timezoneOffsetMinutes: offset)
        } catch {
            errorMessage = "This phone could not be registered for notifications. \(error.localizedDescription)"
        }
    }
}

/// Receives the push token and notification taps for `HuddleSession`.
@MainActor
final class PushBridge {
    static let shared = PushBridge()
    var onToken: ((String) -> Void)?
    var onOpen: ((String) -> Void)?
}
