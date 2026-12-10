import CryptoKit
import Foundation
import Observation
import UserNotifications

protocol CampusRepository {
    /// Returns the saved campus, or nil on a first launch.
    func load() throws -> CommunitySnapshot?
    /// Writes the campus graph.
    func save(_ snapshot: CommunitySnapshot) throws
}

struct FileCampusRepository: CampusRepository {
    func load() throws -> CommunitySnapshot? {
        let url = try fileURL()
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(CommunitySnapshot.self, from: Data(contentsOf: url))
    }

    func save(_ snapshot: CommunitySnapshot) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(snapshot).write(to: try fileURL(), options: .atomic)
    }

    private func fileURL() throws -> URL {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let folder = base.appendingPathComponent("huddle-together", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("campus.json")
    }
}

final class MemoryCampusRepository: CampusRepository {
    private var snapshot: CommunitySnapshot?
    func load() throws -> CommunitySnapshot? { snapshot }
    func save(_ snapshot: CommunitySnapshot) throws { self.snapshot = snapshot }
}

/// Campus accounts, forums, and huddles. Screens share this store so a database can replace the repository later.
@Observable
final class CampusStore {
    @ObservationIgnored private let repository: any CampusRepository

    var lastError: String?
    var selectedTab: AppTab
    var sessionStudentID: UUID?
    var universities: [University]
    var students: [StudentAccount]
    var forums: [CampusForum]
    var huddles: [HuddleGroup]
    var forumMemberships: [ForumMembership]
    var huddleMemberships: [HuddleMembership]
    var posts: [CommunityPost]
    var likes: [PostLike]
    var comments: [PostComment]
    var prompts: [DailyPrompt]
    var promptResponses: [PromptResponse]
    var challenges: [WeeklyChallenge]
    var challengeResponses: [ChallengeResponse]
    var invites: [HuddleInvite]
    var notices: [CampusNotice]
    var reports: [ContentReport]

    init(repository: any CampusRepository = FileCampusRepository()) {
        self.repository = repository
        let seeded = CommunitySnapshot.sample
        selectedTab = seeded.selectedTab
        sessionStudentID = seeded.sessionStudentID
        universities = seeded.universities
        students = seeded.students
        forums = seeded.forums
        huddles = seeded.huddles
        forumMemberships = seeded.forumMemberships
        huddleMemberships = seeded.huddleMemberships
        posts = seeded.posts
        likes = seeded.likes
        comments = seeded.comments
        prompts = seeded.prompts
        promptResponses = seeded.promptResponses
        challenges = seeded.challenges
        challengeResponses = seeded.challengeResponses
        invites = seeded.invites
        notices = seeded.notices
        reports = seeded.reports
        do {
            if let saved = try repository.load(), saved.schemaVersion == CommunitySnapshot.currentSchema {
                apply(saved)
            } else {
                try persist()
            }
        } catch {
            do {
                try persist()
            } catch {
                lastError = error.localizedDescription
            }
        }
        refreshStarterCatalog()
        storeSnapshot()
        releasePromptResponses()
    }

    var currentStudent: StudentAccount? {
        students.first { $0.id == sessionStudentID }
    }

    func clearError() { lastError = nil }

    func select(tab: AppTab) {
        selectedTab = tab
        storeSnapshot()
    }

    /// Creates an unverified account. Going back and submitting the same email reuses that account.
    /// - Returns: The verification code for this device.
    @discardableResult
    func signUp(email: String, password: String) throws -> String {
        let normalized = try normalizeEmail(email)
        guard password.count >= 8 else { throw CampusStoreError.weakPassword }
        if let existing = students.firstIndex(where: { $0.email == normalized }) {
            guard students[existing].isEmailVerified == false else { throw CampusStoreError.emailTaken }
            students[existing].passwordHash = Self.hash(password)
            if students[existing].verificationCode == nil {
                students[existing].verificationCode = String(format: "%06d", Int.random(in: 0...999_999))
            }
            storeSnapshot()
            return students[existing].verificationCode ?? ""
        }
        let code = String(format: "%06d", Int.random(in: 0...999_999))
        let account = StudentAccount(
            id: UUID(),
            email: normalized,
            passwordHash: Self.hash(password),
            isEmailVerified: false,
            verificationCode: code,
            universityID: try universityID(for: normalized),
            firstName: "",
            username: "",
            bio: "",
            interests: [],
            profileImageData: nil,
            answers: [:],
            hasFinishedOnboarding: false,
            huddleNameVisible: true,
            noticeSettings: NoticeSettings(),
            createdAt: Date()
        )
        students.append(account)
        storeSnapshot()
        return code
    }

    /// Drops an account that has not been verified, so the student can correct the email.
    /// - Parameter email: The address from the earlier create step.
    func discardUnverifiedAccount(email: String) {
        let normalized = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let removedIDs = students.filter { $0.email == normalized && $0.isEmailVerified == false }.map(\.id)
        guard removedIDs.isEmpty == false else { return }
        students.removeAll { removedIDs.contains($0.id) }
        if let sessionStudentID, removedIDs.contains(sessionStudentID) {
            self.sessionStudentID = nil
        }
        storeSnapshot()
    }

    /// Marks the email verified and starts a session.
    func verify(email: String, code: String) throws {
        let normalized = try normalizeEmail(email)
        guard let index = students.firstIndex(where: { $0.email == normalized }) else { throw CampusStoreError.badLogin }
        guard students[index].verificationCode == code.trimmingCharacters(in: .whitespaces) else { throw CampusStoreError.badCode }
        students[index].isEmailVerified = true
        students[index].verificationCode = nil
        sessionStudentID = students[index].id
        storeSnapshot()
    }

    func signIn(email: String, password: String) throws {
        let normalized = try normalizeEmail(email)
        guard let account = students.first(where: { $0.email == normalized }), account.passwordHash == Self.hash(password) else {
            throw CampusStoreError.badLogin
        }
        guard account.isEmailVerified else { throw CampusStoreError.unverified }
        sessionStudentID = account.id
        storeSnapshot()
    }

    func signOut() {
        sessionStudentID = nil
        selectedTab = .home
        storeSnapshot()
    }

    /// Attaches the campus to the Supabase account so posts belong to the signed-in person.
    /// - Parameters:
    ///   - id: The Supabase user id.
    ///   - username: The Huddle Together username.
    ///   - bio: The profile bio.
    ///   - interests: Interests chosen during onboarding.
    func adoptAccount(id: UUID, username: String, bio: String, interests: [String]) {
        let trimmed = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseName = trimmed.isEmpty ? "member" : trimmed.lowercased()
        sessionStudentID = id
        if let index = students.firstIndex(where: { $0.id == id }) {
            students[index].username = baseName
            students[index].firstName = trimmed.isEmpty ? "Member" : trimmed
            students[index].bio = bio
            students[index].interests = interests
            students[index].isEmailVerified = true
            students[index].hasFinishedOnboarding = true
            storeSnapshot()
            return
        }
        if universities.isEmpty {
            universities.append(University(id: StarterCatalog.universityID, name: "Bradley University", emailDomain: "bradley.edu"))
        }
        var uniqueName = baseName
        if students.contains(where: { $0.username == uniqueName }) {
            uniqueName = "\(baseName)\(id.uuidString.prefix(4).lowercased())"
        }
        students.append(StudentAccount(
            id: id,
            email: "\(id.uuidString.lowercased())@members.huddle",
            passwordHash: "supabase",
            isEmailVerified: true,
            verificationCode: nil,
            universityID: universities[0].id,
            firstName: trimmed.isEmpty ? "Member" : trimmed,
            username: uniqueName,
            bio: bio,
            interests: interests,
            profileImageData: nil,
            answers: [:],
            hasFinishedOnboarding: true,
            huddleNameVisible: true,
            noticeSettings: NoticeSettings(),
            createdAt: Date()
        ))
        storeSnapshot()
    }

    /// Saves onboarding and unlocks the campus.
    func finishOnboarding(firstName: String, username: String, bio: String, interests: [String], answers: [String: String], imageData: Data?) throws {
        let trimmedName = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedUser = username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard trimmedName.isEmpty == false, trimmedUser.isEmpty == false else { throw CampusStoreError.missingName }
        guard students.contains(where: { $0.username == trimmedUser && $0.id != sessionStudentID }) == false else {
            throw CampusStoreError.usernameTaken
        }
        try mutateCurrent { student in
            student.firstName = trimmedName
            student.username = trimmedUser
            student.bio = bio.trimmingCharacters(in: .whitespacesAndNewlines)
            student.interests = interests
            student.answers = answers
            student.profileImageData = imageData
            student.hasFinishedOnboarding = true
        }
    }

    /// Saves a new profile photo without changing the rest of the profile.
    /// - Parameter imageData: The photo chosen from the library.
    func updateProfileImage(_ imageData: Data) throws {
        guard imageData.isEmpty == false else { return }
        try mutateCurrent { student in
            student.profileImageData = imageData
        }
    }

    func updateProfile(firstName: String, username: String, bio: String, interests: [String], imageData: Data?, huddleNameVisible: Bool, settings: NoticeSettings) throws {
        let trimmedName = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedUser = username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard trimmedName.isEmpty == false, trimmedUser.isEmpty == false else { throw CampusStoreError.missingName }
        guard students.contains(where: { $0.username == trimmedUser && $0.id != sessionStudentID }) == false else {
            throw CampusStoreError.usernameTaken
        }
        try mutateCurrent { student in
            student.firstName = trimmedName
            student.username = trimmedUser
            student.bio = bio.trimmingCharacters(in: .whitespacesAndNewlines)
            student.interests = interests
            student.profileImageData = imageData
            student.huddleNameVisible = huddleNameVisible
            student.noticeSettings = settings
        }
    }

    func universityName(for student: StudentAccount) -> String {
        universities.first { $0.id == student.universityID }?.name ?? "Campus"
    }

    func joinedForums() -> [CampusForum] {
        guard let studentID = sessionStudentID else { return [] }
        let ids = Set(forumMemberships.filter { $0.studentID == studentID }.map(\.forumID))
        return forums.filter { ids.contains($0.id) }.sorted { $0.name < $1.name }
    }

    func joinedHuddles() -> [HuddleGroup] {
        guard let studentID = sessionStudentID else { return [] }
        let ids = Set(huddleMemberships.filter { $0.studentID == studentID }.map(\.huddleID))
        return huddles.filter { ids.contains($0.id) }.sorted { $0.name < $1.name }
    }

    func isForumMember(_ forumID: UUID) -> Bool {
        guard let studentID = sessionStudentID else { return false }
        return forumMemberships.contains { $0.forumID == forumID && $0.studentID == studentID }
    }

    func isHuddleMember(_ huddleID: UUID) -> Bool {
        guard let studentID = sessionStudentID else { return false }
        return huddleMemberships.contains { $0.huddleID == huddleID && $0.studentID == studentID }
    }

    func memberCount(forumID: UUID) -> Int {
        forumMemberships.filter { $0.forumID == forumID }.count
    }

    func memberCount(huddleID: UUID) -> Int {
        huddleMemberships.filter { $0.huddleID == huddleID }.count
    }

    func recommendedForums() -> [CampusForum] {
        let interests = Set(currentStudent?.interests ?? [])
        return forums
            .filter { isForumMember($0.id) == false }
            .sorted { score($0.category, interests: interests) > score($1.category, interests: interests) }
    }

    func popularForums() -> [CampusForum] {
        forums.sorted { memberCount(forumID: $0.id) > memberCount(forumID: $1.id) }
    }

    func recentForums() -> [CampusForum] {
        forums.sorted { latestActivity($0.id) > latestActivity($1.id) }
    }

    func searchForums(_ query: String) -> [CampusForum] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard trimmed.isEmpty == false else { return forums.sorted { $0.name < $1.name } }
        return forums.filter {
            $0.name.lowercased().contains(trimmed)
                || $0.hashtag.lowercased().contains(trimmed)
                || $0.summary.lowercased().contains(trimmed)
                || $0.category.lowercased().contains(trimmed)
        }
    }

    /// Huddles the student has not joined and that are not already in the interest suggestions.
    /// - Returns: The remaining open huddles, by name.
    func discoverableHuddles() -> [HuddleGroup] {
        let suggested = Set(recommendedHuddles().map(\.id))
        return huddles
            .filter { isHuddleMember($0.id) == false && suggested.contains($0.id) == false }
            .sorted { $0.name < $1.name }
    }

    func recommendedHuddles() -> [HuddleGroup] {
        let interests = Set(currentStudent?.interests ?? [])
        let open = huddles.filter { isHuddleMember($0.id) == false }
        let matched = open.filter { $0.tags.contains { interests.contains($0) } }
        let day = Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 0
        let randomPool = open.filter { huddle in matched.contains { $0.id == huddle.id } == false }
        let random = randomPool.isEmpty ? nil : randomPool[day % randomPool.count]
        var ordered = matched
        if let random, ordered.contains(where: { $0.id == random.id }) == false {
            ordered.append(random)
        }
        return ordered
    }

    func joinForum(_ forumID: UUID) throws {
        guard let studentID = sessionStudentID else { throw CampusStoreError.badLogin }
        guard isForumMember(forumID) == false else { throw CampusStoreError.alreadyJoined }
        forumMemberships.append(ForumMembership(id: UUID(), forumID: forumID, studentID: studentID, isCreator: false, joinedAt: Date()))
        storeSnapshot()
    }

    func leaveForum(_ forumID: UUID) {
        guard let studentID = sessionStudentID else { return }
        forumMemberships.removeAll { $0.forumID == forumID && $0.studentID == studentID }
        storeSnapshot()
    }

    func createForum(name: String, summary: String, category: String, imageData: Data?) throws -> CampusForum {
        guard let student = currentStudent else { throw CampusStoreError.badLogin }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { throw CampusStoreError.missingName }
        let slug = category.lowercased().replacingOccurrences(of: " ", with: "")
        let forum = CampusForum(
            id: UUID(),
            universityID: student.universityID,
            name: trimmed,
            summary: summary.trimmingCharacters(in: .whitespacesAndNewlines),
            category: category,
            hashtag: "huddle:\(slug)",
            creatorID: student.id,
            coverImageData: imageData,
            coverAssetName: nil,
            createdAt: Date()
        )
        forums.append(forum)
        forumMemberships.append(ForumMembership(id: UUID(), forumID: forum.id, studentID: student.id, isCreator: true, joinedAt: Date()))
        storeSnapshot()
        return forum
    }

    /// Forums this student created, including ones they later left.
    func createdForums() -> [CampusForum] {
        guard let studentID = sessionStudentID else { return [] }
        return forums.filter { $0.creatorID == studentID }.sorted { $0.createdAt > $1.createdAt }
    }

    /// Updates a forum only when the signed-in student created it.
    func updateForum(id: UUID, name: String, summary: String, category: String, imageData: Data?) throws {
        guard let studentID = sessionStudentID else { throw CampusStoreError.badLogin }
        guard let index = forums.firstIndex(where: { $0.id == id }) else { return }
        guard forums[index].creatorID == studentID else { throw CampusStoreError.notYourPost }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { throw CampusStoreError.missingName }
        let slug = category.lowercased().replacingOccurrences(of: " ", with: "")
        forums[index].name = trimmed
        forums[index].summary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        forums[index].category = category
        forums[index].hashtag = "huddle:\(slug)"
        if let imageData {
            forums[index].coverImageData = imageData
            forums[index].coverAssetName = nil
        }
        storeSnapshot()
    }

    /// Deletes a forum the student created, along with its posts and memberships.
    func deleteForum(id: UUID) throws {
        guard let studentID = sessionStudentID else { throw CampusStoreError.badLogin }
        guard let forum = forums.first(where: { $0.id == id }), forum.creatorID == studentID else {
            throw CampusStoreError.notYourPost
        }
        let postIDs = Set(posts.filter { $0.forumID == id }.map(\.id))
        forums.removeAll { $0.id == id }
        forumMemberships.removeAll { $0.forumID == id }
        posts.removeAll { $0.forumID == id }
        comments.removeAll { postIDs.contains($0.postID) }
        likes.removeAll { postIDs.contains($0.postID) }
        storeSnapshot()
    }

    /// Whether this post can still be rewritten. Forum text stays open. Huddle notes close after 15 minutes.
    /// - Parameter post: The post the author wants to change.
    /// - Returns: True when the edit is still allowed.
    func canEditPost(_ post: CommunityPost) -> Bool {
        if post.origin == .huddle {
            return Date().timeIntervalSince(post.createdAt) <= CampusEditing.window
        }
        return true
    }

    /// Whether this comment can still be rewritten. Comments on huddle notes use the same 15-minute window.
    /// - Parameter comment: The comment the author wants to change.
    /// - Returns: True when the edit is still allowed.
    func canEditComment(_ comment: PostComment) -> Bool {
        guard let post = posts.first(where: { $0.id == comment.postID }) else { return false }
        if post.origin == .huddle {
            return Date().timeIntervalSince(comment.createdAt) <= CampusEditing.window
        }
        return true
    }

    /// Rewrites a post the student wrote. Huddle notes must still be inside the edit window.
    /// - Parameters:
    ///   - id: The post to change.
    ///   - body: The replacement text.
    func updateOwnPost(id: UUID, body: String) throws {
        guard let index = posts.firstIndex(where: { $0.id == id }) else { return }
        guard posts[index].authorID == sessionStudentID else { throw CampusStoreError.notYourPost }
        guard canEditPost(posts[index]) else { throw CampusStoreError.editWindowClosed }
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { throw CampusStoreError.missingPost }
        posts[index].body = trimmed
        storeSnapshot()
    }

    /// Rewrites a comment the student wrote. Comments on huddle notes must still be inside the edit window.
    /// - Parameters:
    ///   - id: The comment to change.
    ///   - body: The replacement text.
    func updateOwnComment(id: UUID, body: String) throws {
        guard let index = comments.firstIndex(where: { $0.id == id }) else { return }
        guard comments[index].authorID == sessionStudentID else { throw CampusStoreError.notYourPost }
        guard canEditComment(comments[index]) else { throw CampusStoreError.editWindowClosed }
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { throw CampusStoreError.missingPost }
        comments[index].body = trimmed
        storeSnapshot()
    }

    func joinHuddle(_ huddleID: UUID) throws {
        guard let studentID = sessionStudentID else { throw CampusStoreError.badLogin }
        guard let huddle = huddles.first(where: { $0.id == huddleID }) else { return }
        guard isHuddleMember(huddleID) == false else { throw CampusStoreError.alreadyJoined }
        guard memberCount(huddleID: huddleID) < huddle.memberLimit else { throw CampusStoreError.huddleFull }
        huddleMemberships.append(HuddleMembership(id: UUID(), huddleID: huddleID, studentID: studentID, joinedAt: Date()))
        notifyMembers(of: huddleID, except: studentID, title: huddle.name, body: "Someone joined \(huddle.name).", kind: .huddle)
        storeSnapshot()
    }

    func leaveHuddle(_ huddleID: UUID) {
        guard let studentID = sessionStudentID else { return }
        huddleMemberships.removeAll { $0.huddleID == huddleID && $0.studentID == studentID }
        storeSnapshot()
    }

    func publishPost(body: String, imageData: Data?, forumID: UUID?, huddleID: UUID?) throws {
        guard let studentID = sessionStudentID else { throw CampusStoreError.badLogin }
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { throw CampusStoreError.missingPost }
        if let forumID {
            guard isForumMember(forumID) else { throw CampusStoreError.notMember }
        }
        if let huddleID {
            guard isHuddleMember(huddleID) else { throw CampusStoreError.notMember }
        }
        let post = CommunityPost(
            id: UUID(),
            authorID: studentID,
            origin: forumID == nil ? .huddle : .forum,
            forumID: forumID,
            huddleID: huddleID,
            promptResponseID: nil,
            body: trimmed,
            imageData: imageData,
            imageAssetName: nil,
            isAnonymous: forumID != nil,
            isAnnouncement: false,
            createdAt: Date()
        )
        posts.append(post)
        storeSnapshot()
    }

    func toggleLike(postID: UUID) {
        guard let studentID = sessionStudentID else { return }
        if let index = likes.firstIndex(where: { $0.postID == postID && $0.studentID == studentID }) {
            likes.remove(at: index)
        } else {
            likes.append(PostLike(id: UUID(), postID: postID, studentID: studentID))
        }
        storeSnapshot()
    }

    func liked(_ postID: UUID) -> Bool {
        guard let studentID = sessionStudentID else { return false }
        return likes.contains { $0.postID == postID && $0.studentID == studentID }
    }

    func likeCount(_ postID: UUID) -> Int {
        likes.filter { $0.postID == postID }.count
    }

    func addComment(postID: UUID, parentID: UUID?, body: String) throws {
        guard let studentID = sessionStudentID else { throw CampusStoreError.badLogin }
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { throw CampusStoreError.missingPost }
        guard let post = posts.first(where: { $0.id == postID }) else { return }
        if let forumID = post.forumID, isForumMember(forumID) == false, post.origin == .forum {
            throw CampusStoreError.notMember
        }
        let anonymous = post.origin != .huddle
        comments.append(PostComment(id: UUID(), postID: postID, parentID: parentID, authorID: studentID, body: trimmed, isAnonymous: anonymous, createdAt: Date()))
        if post.authorID != studentID, studentAllows(post.authorID, \.comments) {
            notices.append(CampusNotice(id: UUID(), studentID: post.authorID, kind: .comment, title: "New reply", body: "Someone replied in a campus conversation.", isRead: false, createdAt: Date()))
        }
        storeSnapshot()
    }

    func deleteOwnPost(_ postID: UUID) throws {
        guard let post = posts.first(where: { $0.id == postID }) else { return }
        guard post.authorID == sessionStudentID else { throw CampusStoreError.notYourPost }
        posts.removeAll { $0.id == postID }
        comments.removeAll { $0.postID == postID }
        likes.removeAll { $0.postID == postID }
        storeSnapshot()
    }

    func deleteOwnComment(_ commentID: UUID) throws {
        guard let comment = comments.first(where: { $0.id == commentID }) else { return }
        guard comment.authorID == sessionStudentID else { throw CampusStoreError.notYourPost }
        let childIDs = Set(comments.filter { $0.parentID == commentID }.map(\.id))
        comments.removeAll { $0.id == commentID || childIDs.contains($0.id) || $0.parentID == commentID }
        storeSnapshot()
    }

    /// Saves a report and tells the reporter. Forum creators also get a notice.
    /// - Parameters:
    ///   - target: Whether the report is a post, comment, forum, or huddle.
    ///   - targetID: The id of that post, comment, forum, or huddle.
    ///   - reason: Why the student is reporting it.
    func report(target: ReportTarget, targetID: UUID, reason: String) throws {
        guard let studentID = sessionStudentID else { throw CampusStoreError.badLogin }
        let trimmed = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { throw CampusStoreError.missingPost }
        let filed = ContentReport(id: UUID(), reporterID: studentID, target: target, targetID: targetID, reason: trimmed, createdAt: Date())
        reports.append(filed)
        let receipt = target == .huddle
            ? "Your report was saved on this device."
            : "Your report was saved. The student who created the forum can review it."
        notices.append(CampusNotice(
            id: UUID(),
            studentID: studentID,
            kind: .update,
            title: "Report sent",
            body: receipt,
            isRead: false,
            createdAt: Date()
        ))
        if let forumID = forumID(for: filed),
           let creatorID = forums.first(where: { $0.id == forumID })?.creatorID,
           creatorID != studentID,
           studentAllows(creatorID, \.communityUpdates) {
            let place = forums.first { $0.id == forumID }?.name ?? "your forum"
            notices.append(CampusNotice(
                id: UUID(),
                studentID: creatorID,
                kind: .update,
                title: "New report",
                body: "Someone reported something in \(place). Review it from your profile.",
                isRead: false,
                createdAt: Date()
            ))
        }
        storeSnapshot()
    }

    /// Reports still waiting on forums this student created.
    /// - Returns: Newest reports whose post or comment is still up.
    func reportsForMyForums() -> [ContentReport] {
        guard let studentID = sessionStudentID else { return [] }
        return reports.filter { report in
            guard let forumID = forumID(for: report) else { return false }
            guard forums.first(where: { $0.id == forumID })?.creatorID == studentID else { return false }
            return reportedContentExists(report)
        }
        .sorted { $0.createdAt > $1.createdAt }
    }

    /// The forum name tied to a report.
    /// - Parameter report: A saved report.
    /// - Returns: The forum name, or "Campus" when the forum is gone.
    func reportPlaceName(_ report: ContentReport) -> String {
        guard let forumID = forumID(for: report),
              let forum = forums.first(where: { $0.id == forumID }) else { return "Campus" }
        return forum.name
    }

    /// The words that were reported.
    /// - Parameter report: A saved report.
    /// - Returns: The post or comment text.
    func reportExcerpt(_ report: ContentReport) -> String {
        switch report.target {
        case .post:
            posts.first { $0.id == report.targetID }?.body ?? "Post already removed"
        case .comment:
            comments.first { $0.id == report.targetID }?.body ?? "Comment already removed"
        case .forum:
            "This report is about the whole forum."
        case .huddle:
            "This report is about a huddle."
        }
    }

    /// Removes a reported post or comment when this student created the forum.
    /// - Parameter reportID: The report whose content should come down.
    func removeReportedContent(reportID: UUID) throws {
        guard let studentID = sessionStudentID else { throw CampusStoreError.badLogin }
        guard let report = reports.first(where: { $0.id == reportID }) else { return }
        guard let forumID = forumID(for: report),
              forums.first(where: { $0.id == forumID })?.creatorID == studentID else {
            throw CampusStoreError.notForumCreator
        }
        switch report.target {
        case .post:
            posts.removeAll { $0.id == report.targetID }
            comments.removeAll { $0.postID == report.targetID }
            likes.removeAll { $0.postID == report.targetID }
        case .comment:
            comments.removeAll { $0.id == report.targetID || $0.parentID == report.targetID }
        case .forum, .huddle:
            throw CampusStoreError.notForumCreator
        }
        if studentAllows(report.reporterID, \.communityUpdates) {
            notices.append(CampusNotice(
                id: UUID(),
                studentID: report.reporterID,
                kind: .update,
                title: "Report reviewed",
                body: "A post you reported was removed from the forum.",
                isRead: false,
                createdAt: Date()
            ))
        }
        storeSnapshot()
    }

    /// Copies a post into a huddle the student has joined. Anonymous campus posts stay anonymous there.
    /// - Parameters:
    ///   - postID: The post to copy.
    ///   - huddleID: A huddle the student already belongs to.
    func sharePost(_ postID: UUID, to huddleID: UUID) throws {
        guard let studentID = sessionStudentID else { throw CampusStoreError.badLogin }
        guard isHuddleMember(huddleID) else { throw CampusStoreError.notMember }
        guard let original = posts.first(where: { $0.id == postID }) else { return }
        let staysAnonymous = original.isAnonymous || original.origin != .huddle
        posts.append(CommunityPost(
            id: UUID(),
            authorID: studentID,
            origin: .huddle,
            forumID: nil,
            huddleID: huddleID,
            promptResponseID: nil,
            body: staysAnonymous ? "Shared anonymously from campus: \(original.body)" : "Shared from campus: \(original.body)",
            imageData: original.imageData,
            imageAssetName: original.imageAssetName,
            isAnonymous: staysAnonymous,
            isAnnouncement: false,
            createdAt: Date()
        ))
        storeSnapshot()
    }

    func todayPrompt(for huddleID: UUID) -> DailyPrompt? {
        let today = Calendar.current.startOfDay(for: Date())
        return prompts.first { $0.huddleID == huddleID && Calendar.current.isDate($0.day, inSameDayAs: today) }
    }

    func submitPrompt(huddleID: UUID, body: String) throws {
        guard let studentID = sessionStudentID else { throw CampusStoreError.badLogin }
        guard isHuddleMember(huddleID) else { throw CampusStoreError.notMember }
        guard let prompt = todayPrompt(for: huddleID) else { return }
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { throw CampusStoreError.missingPost }
        promptResponses.removeAll { $0.promptID == prompt.id && $0.authorID == studentID }
        promptResponses.append(PromptResponse(id: UUID(), promptID: prompt.id, authorID: studentID, body: trimmed, createdAt: Date()))
        storeSnapshot()
    }

    func myPromptResponse(for promptID: UUID) -> PromptResponse? {
        promptResponses.first { $0.promptID == promptID && $0.authorID == sessionStudentID }
    }

    /// Turns yesterday's huddle answers into anonymous Home posts.
    func releasePromptResponses() {
        let today = Calendar.current.startOfDay(for: Date())
        var changed = false
        for response in promptResponses {
            guard let prompt = prompts.first(where: { $0.id == response.promptID }), prompt.day < today else { continue }
            guard posts.contains(where: { $0.promptResponseID == response.id }) == false else { continue }
            posts.append(CommunityPost(
                id: UUID(),
                authorID: response.authorID,
                origin: .promptShare,
                forumID: nil,
                huddleID: prompt.huddleID,
                promptResponseID: response.id,
                body: response.body,
                imageData: nil,
                imageAssetName: nil,
                isAnonymous: true,
                isAnnouncement: false,
                createdAt: response.createdAt
            ))
            changed = true
        }
        if changed { storeSnapshot() }
    }

    func homePosts() -> [CommunityPost] {
        let forumIDs = Set(joinedForums().map(\.id))
        let huddleIDs = Set(joinedHuddles().map(\.id))
        return posts
            .filter { post in
                if post.isEditorial && post.origin == .forum { return true }
                if post.origin == .promptShare { return true }
                if let forumID = post.forumID, forumIDs.contains(forumID) { return true }
                if let huddleID = post.huddleID, huddleIDs.contains(huddleID), post.origin == .huddle { return true }
                return false
            }
            .sorted { $0.createdAt > $1.createdAt }
    }

    func posts(in forumID: UUID) -> [CommunityPost] {
        posts.filter { $0.forumID == forumID && $0.origin == .forum }.sorted { $0.createdAt > $1.createdAt }
    }

    func huddleNotes(in huddleID: UUID) -> [CommunityPost] {
        posts.filter { $0.huddleID == huddleID && $0.origin == .huddle }.sorted { $0.createdAt > $1.createdAt }
    }

    func comments(on postID: UUID, parentID: UUID?) -> [PostComment] {
        comments.filter { $0.postID == postID && $0.parentID == parentID }.sorted { $0.createdAt < $1.createdAt }
    }

    /// The name shown on a post. Campus prompts are not students.
    /// - Parameter post: The post being labeled.
    /// - Returns: "Campus" for a starter prompt, otherwise the usual name.
    func displayName(for post: CommunityPost) -> String {
        if post.isEditorial { return "Campus" }
        return displayName(for: post.authorID, anonymous: post.isAnonymous)
    }

    func displayName(for authorID: UUID, anonymous: Bool) -> String {
        if anonymous { return "Anonymous student" }
        guard let student = students.first(where: { $0.id == authorID }) else { return "Huddle member" }
        if student.huddleNameVisible == false { return "Huddle member" }
        return student.firstName.isEmpty ? student.username : student.firstName
    }

    func challenge(for huddleID: UUID) -> WeeklyChallenge? {
        challenges.first { $0.huddleIDs.contains(huddleID) }
    }

    func vote(responseID: UUID) {
        guard let studentID = sessionStudentID else { return }
        guard let index = challengeResponses.firstIndex(where: { $0.id == responseID }) else { return }
        if challengeResponses[index].voterIDs.contains(studentID) {
            challengeResponses[index].voterIDs.removeAll { $0 == studentID }
        } else {
            challengeResponses[index].voterIDs.append(studentID)
        }
        storeSnapshot()
    }

    func createInvite(for huddleID: UUID) throws -> HuddleInvite {
        guard let studentID = sessionStudentID else { throw CampusStoreError.badLogin }
        guard isHuddleMember(huddleID) else { throw CampusStoreError.notMember }
        if let existing = invites.first(where: { $0.huddleID == huddleID && $0.createdBy == studentID }) {
            return existing
        }
        let code = "huddle-" + UUID().uuidString.prefix(6).lowercased()
        let invite = HuddleInvite(id: UUID(), huddleID: huddleID, code: String(code), createdBy: studentID, createdAt: Date())
        invites.append(invite)
        if currentStudent?.noticeSettings.invitations == true {
            notices.append(CampusNotice(id: UUID(), studentID: studentID, kind: .invitation, title: "Invitation ready", body: "Share \(invite.code) with someone you want in this huddle.", isRead: false, createdAt: Date()))
        }
        storeSnapshot()
        return invite
    }

    func join(inviteCode: String) throws {
        let trimmed = inviteCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let invite = invites.first(where: { $0.code == trimmed }) else { throw CampusStoreError.badInvite }
        try joinHuddle(invite.huddleID)
    }

    func members(of huddleID: UUID) -> [StudentAccount] {
        let ids = Set(huddleMemberships.filter { $0.huddleID == huddleID }.map(\.studentID))
        return students.filter { ids.contains($0.id) }
    }

    func myNotices() -> [CampusNotice] {
        guard let studentID = sessionStudentID else { return [] }
        return notices.filter { $0.studentID == studentID }.sorted { $0.createdAt > $1.createdAt }
    }

    func markNoticesRead() {
        guard let studentID = sessionStudentID else { return }
        for index in notices.indices where notices[index].studentID == studentID {
            notices[index].isRead = true
        }
        storeSnapshot()
    }

    func refreshReminders() {
        guard let student = currentStudent, student.noticeSettings.inactivityReminders else { return }
        let cutoff = Date().addingTimeInterval(-5 * 86_400)
        for huddle in joinedHuddles() {
            let latest = huddleNotes(in: huddle.id).map(\.createdAt).max() ?? huddle.createdAt
            guard latest < cutoff else { continue }
            let already = notices.contains { $0.studentID == student.id && $0.kind == .inactivity && $0.body.contains(huddle.name) }
            if already == false {
                notices.append(CampusNotice(id: UUID(), studentID: student.id, kind: .inactivity, title: "Quiet huddle", body: "\(huddle.name) has been quiet. A short note brings it back.", isRead: false, createdAt: Date()))
            }
        }
        storeSnapshot()
    }

    /// Asks the system for permission and schedules a local daily prompt reminder.
    func scheduleDailyPromptReminder() async {
        let center = UNUserNotificationCenter.current()
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound])
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "Today's huddle question"
            content.body = "Your huddle left a prompt for today."
            var components = DateComponents()
            components.hour = 9
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            try await center.add(UNNotificationRequest(identifier: "testrun.daily-prompt", content: content, trigger: trigger))
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Copies starter forums, huddles, and prompts into the saved campus.
    /// Retiring a topic in `StarterCatalog` removes that prompt. Student posts, comments, and memberships stay.
    func refreshStarterCatalog() {
        let now = Date()
        let today = Calendar.current.startOfDay(for: now)
        if universities.contains(where: { $0.id == StarterCatalog.universityID }) == false {
            universities.append(University(id: StarterCatalog.universityID, name: "Bradley University", emailDomain: "bradley.edu"))
        }
        for topic in StarterCatalog.forums {
            let seeded = StarterCatalog.forum(topic, now: now)
            if let index = forums.firstIndex(where: { $0.id == topic.id }) {
                forums[index].name = seeded.name
                forums[index].summary = seeded.summary
                forums[index].category = seeded.category
                forums[index].hashtag = seeded.hashtag
                if forums[index].coverImageData == nil {
                    forums[index].coverAssetName = seeded.coverAssetName
                }
            } else {
                forums.append(seeded)
            }
            let seededPost = StarterCatalog.post(topic, now: now)
            if let index = posts.firstIndex(where: { $0.id == topic.postID }) {
                posts[index].body = seededPost.body
                posts[index].forumID = topic.id
                posts[index].isEditorial = true
                posts[index].imageAssetName = seededPost.imageAssetName
            } else {
                posts.append(seededPost)
            }
        }
        let retiredPosts = posts.filter { $0.isEditorial && StarterCatalog.editorialPostIDs.contains($0.id) == false }
        let retiredIDs = Set(retiredPosts.map(\.id))
        if retiredIDs.isEmpty == false {
            posts.removeAll { retiredIDs.contains($0.id) }
            comments.removeAll { retiredIDs.contains($0.postID) }
            likes.removeAll { retiredIDs.contains($0.postID) }
        }
        let catalogHuddleIDs = Set(StarterCatalog.huddles.map(\.id))
        for topic in StarterCatalog.huddles {
            let seeded = StarterCatalog.huddle(topic, now: now)
            if let index = huddles.firstIndex(where: { $0.id == topic.id }) {
                huddles[index].name = seeded.name
                huddles[index].summary = seeded.summary
                huddles[index].category = seeded.category
                huddles[index].tags = seeded.tags
            } else {
                huddles.append(seeded)
            }
            if let index = prompts.firstIndex(where: { $0.huddleID == topic.id && Calendar.current.isDate($0.day, inSameDayAs: today) }) {
                prompts[index].question = topic.dailyQuestion
            } else {
                prompts.append(StarterCatalog.prompt(topic, day: today))
            }
        }
        let removableHuddles = huddles.filter { catalogHuddleIDs.contains($0.id) == false && memberCount(huddleID: $0.id) == 0 }
        let removableIDs = Set(removableHuddles.map(\.id))
        if removableIDs.isEmpty == false {
            huddles.removeAll { removableIDs.contains($0.id) }
            prompts.removeAll { removableIDs.contains($0.huddleID) }
        }
        let challenge = StarterCatalog.weeklyChallenge(weekOf: today)
        if let index = challenges.firstIndex(where: { $0.id == StarterCatalog.challengeID }) {
            challenges[index].title = challenge.title
            challenges[index].question = challenge.question
            challenges[index].huddleIDs = challenge.huddleIDs
        } else {
            challenges.append(challenge)
        }
    }

    private func latestActivity(_ forumID: UUID) -> Date {
        posts.filter { $0.forumID == forumID }.map(\.createdAt).max() ?? .distantPast
    }

    private func score(_ category: String, interests: Set<String>) -> Int {
        interests.contains(category) ? 1 : 0
    }

    /// The forum a report belongs to, when the target is a forum, post, or comment.
    private func forumID(for report: ContentReport) -> UUID? {
        switch report.target {
        case .forum:
            return report.targetID
        case .post:
            return posts.first { $0.id == report.targetID }?.forumID
        case .comment:
            guard let postID = comments.first(where: { $0.id == report.targetID })?.postID else { return nil }
            return posts.first { $0.id == postID }?.forumID
        case .huddle:
            return nil
        }
    }

    /// Whether the reported post, comment, or forum is still on campus.
    private func reportedContentExists(_ report: ContentReport) -> Bool {
        switch report.target {
        case .post:
            posts.contains { $0.id == report.targetID }
        case .comment:
            comments.contains { $0.id == report.targetID }
        case .forum:
            forums.contains { $0.id == report.targetID }
        case .huddle:
            huddles.contains { $0.id == report.targetID }
        }
    }

    private func studentAllows(_ studentID: UUID, _ keyPath: KeyPath<NoticeSettings, Bool>) -> Bool {
        students.first { $0.id == studentID }?.noticeSettings[keyPath: keyPath] ?? false
    }

    private func notifyMembers(of huddleID: UUID, except studentID: UUID, title: String, body: String, kind: NoticeKind) {
        for member in huddleMemberships where member.huddleID == huddleID && member.studentID != studentID {
            guard studentAllows(member.studentID, \.huddleActivity) else { continue }
            notices.append(CampusNotice(id: UUID(), studentID: member.studentID, kind: kind, title: title, body: body, isRead: false, createdAt: Date()))
        }
    }

    private func normalizeEmail(_ email: String) throws -> String {
        let normalized = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard normalized.contains("@"), normalized.hasSuffix(".edu") else { throw CampusStoreError.invalidEmail }
        return normalized
    }

    private func universityID(for email: String) throws -> UUID {
        let domain = String(email.split(separator: "@").last ?? "")
        if let existing = universities.first(where: { $0.emailDomain == domain }) {
            return existing.id
        }
        let name = domain.replacingOccurrences(of: ".edu", with: "").capitalized
        let created = University(id: UUID(), name: name.isEmpty ? "Campus" : name, emailDomain: domain)
        universities.append(created)
        return created.id
    }

    private func mutateCurrent(_ body: (inout StudentAccount) -> Void) throws {
        guard let index = students.firstIndex(where: { $0.id == sessionStudentID }) else { throw CampusStoreError.badLogin }
        body(&students[index])
        storeSnapshot()
    }

    private static func hash(_ password: String) -> String {
        SHA256.hash(data: Data(password.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func apply(_ snapshot: CommunitySnapshot) {
        selectedTab = snapshot.selectedTab
        sessionStudentID = snapshot.sessionStudentID
        universities = snapshot.universities
        students = snapshot.students
        forums = snapshot.forums
        huddles = snapshot.huddles
        forumMemberships = snapshot.forumMemberships
        huddleMemberships = snapshot.huddleMemberships
        posts = snapshot.posts
        likes = snapshot.likes
        comments = snapshot.comments
        prompts = snapshot.prompts
        promptResponses = snapshot.promptResponses
        challenges = snapshot.challenges
        challengeResponses = snapshot.challengeResponses
        invites = snapshot.invites
        notices = snapshot.notices
        reports = snapshot.reports
    }

    private func storeSnapshot() {
        do {
            try persist()
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func persist() throws {
        try repository.save(CommunitySnapshot(
            schemaVersion: CommunitySnapshot.currentSchema,
            selectedTab: selectedTab,
            sessionStudentID: sessionStudentID,
            universities: universities,
            students: students,
            forums: forums,
            huddles: huddles,
            forumMemberships: forumMemberships,
            huddleMemberships: huddleMemberships,
            posts: posts,
            likes: likes,
            comments: comments,
            prompts: prompts,
            promptResponses: promptResponses,
            challenges: challenges,
            challengeResponses: challengeResponses,
            invites: invites,
            notices: notices,
            reports: reports
        ))
    }
}
