import PhotosUI
import SwiftUI

/// Small interest groups, daily prompts, invites, and a weekly vote.
struct HuddlesView: View {
    @Environment(CampusStore.self) private var store
    @State private var openedHuddleID: UUID?
    @State private var inviteCode = ""
    @State private var formError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Huddles")
                    .font(CampusTheme.screenTitle)
                    .foregroundStyle(CampusTheme.ink)
                Text("Smaller than a forum. Suggestions stay suggestions until you join.")
                    .foregroundStyle(CampusTheme.secondary)
                TextField("", text: $inviteCode, prompt: Text("Invitation code").foregroundStyle(CampusTheme.secondary))
                    .textInputAutocapitalization(.never)
                    .beigeField()
                Button("Join with code") {
                    do { try store.join(inviteCode: inviteCode); inviteCode = ""; formError = nil }
                    catch { formError = error.localizedDescription }
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(CampusTheme.ink)
                .buttonStyle(.plain)
                if let formError { Text(formError).foregroundStyle(CampusTheme.danger) }
                section("Your huddles", huddles: store.joinedHuddles(), joining: false)
                section("Suggested for you", huddles: store.recommendedHuddles(), joining: true)
                if store.discoverableHuddles().isEmpty == false {
                    section("Open huddles", huddles: store.discoverableHuddles(), joining: true)
                }
            }
            .padding(20)
        }
        .background(CampusTheme.background)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $openedHuddleID) { huddleID in
            CampusHuddleDetailView(huddleID: huddleID)
        }
    }

    private func section(_ title: String, huddles: [HuddleGroup], joining: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.system(size: 22, weight: .medium, design: .serif)).foregroundStyle(CampusTheme.ink)
            if huddles.isEmpty {
                Text(joining ? "Tell us your interests to see more." : "You have not joined a huddle yet.")
                    .foregroundStyle(CampusTheme.secondary)
            }
            ForEach(huddles) { huddle in
                VStack(alignment: .leading, spacing: 6) {
                    Text(huddle.name).font(CampusTheme.forumTitle).foregroundStyle(CampusTheme.ink)
                    Text(store.memberCount(huddleID: huddle.id) == 0
                         ? "\(huddle.tags.joined(separator: " · ")) · Open to join"
                         : "\(huddle.tags.joined(separator: " · ")) · \(store.memberCount(huddleID: huddle.id)) of \(huddle.memberLimit)")
                        .font(.system(size: 13)).foregroundStyle(CampusTheme.secondary)
                    Text(huddle.summary).foregroundStyle(CampusTheme.ink)
                    HStack {
                        Button("Open") { openedHuddleID = huddle.id }.buttonStyle(.plain)
                        if joining && store.isHuddleMember(huddle.id) == false {
                            Button("Join") {
                                do { try store.joinHuddle(huddle.id); formError = nil } catch { formError = error.localizedDescription }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(CampusTheme.orange)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(CampusTheme.card)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
        }
    }
}

struct CampusHuddleDetailView: View {
    @Environment(CampusStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var huddleID: UUID
    @State private var promptDraft = ""
    @State private var note = ""
    @State private var editingNoteID: UUID?
    @State private var invite: HuddleInvite?
    @State private var formError: String?
    @State private var reportHuddle = false

    private var huddle: HuddleGroup? { store.huddles.first { $0.id == huddleID } }

    var body: some View {
        ScrollView {
            if let huddle {
                VStack(alignment: .leading, spacing: 14) {
                    Text(huddle.name).font(CampusTheme.screenTitle).foregroundStyle(CampusTheme.ink)
                    Text(store.memberCount(huddleID: huddle.id) == 0
                         ? "Open to join · \(huddle.summary)"
                         : "\(store.memberCount(huddleID: huddle.id)) of \(huddle.memberLimit) · \(huddle.summary)")
                        .foregroundStyle(CampusTheme.secondary)
                    Text("Names show here when members allow it. Forum posts stay anonymous.")
                        .font(.system(size: 13)).foregroundStyle(CampusTheme.secondary)
                    HStack {
                        if store.isHuddleMember(huddle.id) {
                            Button("Leave") { store.leaveHuddle(huddle.id); dismiss() }
                            Button("Invite link") {
                                do { invite = try store.createInvite(for: huddle.id) } catch { formError = error.localizedDescription }
                            }
                        } else {
                            Button("Join") {
                                do { try store.joinHuddle(huddle.id) } catch { formError = error.localizedDescription }
                            }
                        }
                        Button("Report") { reportHuddle = true }
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .buttonStyle(.plain)
                    .foregroundStyle(CampusTheme.ink)
                    if let invite {
                        ShareLink(item: "Join my huddle with \(invite.code)") {
                            Text("Share \(invite.code)").font(.system(size: 15, weight: .semibold))
                        }
                    }
                    memberRow(huddle)
                    if let prompt = store.todayPrompt(for: huddle.id), store.isHuddleMember(huddle.id) {
                        promptCard(prompt)
                    }
                    if let challenge = store.challenge(for: huddle.id) {
                        challengeCard(challenge)
                    }
                    if store.isHuddleMember(huddle.id) {
                        Text("You can edit a message for 15 minutes after you send it. You can delete it anytime.")
                            .font(.system(size: 13))
                            .foregroundStyle(CampusTheme.secondary)
                        TextField("", text: $note, prompt: Text("Say something to the huddle").foregroundStyle(CampusTheme.secondary)).beigeField()
                        Button(editingNoteID == nil ? "Post" : "Save edit") {
                            do {
                                if let editingNoteID {
                                    try store.updateOwnPost(id: editingNoteID, body: note)
                                    self.editingNoteID = nil
                                } else {
                                    try store.publishPost(body: note, imageData: nil, forumID: nil, huddleID: huddle.id)
                                }
                                note = ""
                                formError = nil
                            } catch { formError = error.localizedDescription }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(CampusTheme.orange)
                    }
                    if let formError { Text(formError).foregroundStyle(CampusTheme.danger) }
                    ForEach(store.huddleNotes(in: huddle.id)) { post in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(store.displayName(for: post.authorID, anonymous: post.isAnonymous))
                                .font(.system(size: 12)).foregroundStyle(CampusTheme.secondary)
                            Text(post.body).foregroundStyle(CampusTheme.ink)
                            if post.authorID == store.sessionStudentID {
                                HStack {
                                    if store.canEditPost(post) {
                                        Button("Edit") { note = post.body; editingNoteID = post.id }
                                    }
                                    Button("Delete") {
                                        do { try store.deleteOwnPost(post.id) } catch { formError = error.localizedDescription }
                                    }
                                    .foregroundStyle(CampusTheme.danger)
                                }
                                .font(.system(size: 13, weight: .semibold))
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(CampusTheme.paper)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
                .padding(20)
            }
        }
        .background(CampusTheme.background)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $reportHuddle) {
            ReportSheet(draft: ReportDraft(target: .huddle, id: huddleID))
        }
    }

    private func memberRow(_ huddle: HuddleGroup) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Members").font(.system(size: 18, weight: .semibold, design: .serif)).foregroundStyle(CampusTheme.ink)
            ForEach(store.members(of: huddle.id)) { member in
                Text(member.huddleNameVisible ? member.firstName : "Huddle member")
                    .foregroundStyle(CampusTheme.ink)
            }
        }
    }

    private func promptCard(_ prompt: DailyPrompt) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Today's question").font(.system(size: 13, weight: .semibold)).foregroundStyle(CampusTheme.orange)
            Text(prompt.question).font(.system(size: 18, weight: .medium, design: .serif)).foregroundStyle(CampusTheme.ink)
            Text("Tomorrow this can appear anonymously on Home.").font(.system(size: 13)).foregroundStyle(CampusTheme.secondary)
            TextField("", text: $promptDraft, prompt: Text("Your answer").foregroundStyle(CampusTheme.secondary)).beigeField()
            Button("Submit") {
                do { try store.submitPrompt(huddleID: huddleID, body: promptDraft); formError = nil }
                catch { formError = error.localizedDescription }
            }
            .buttonStyle(.borderedProminent)
            .tint(CampusTheme.orange)
            if let mine = store.myPromptResponse(for: prompt.id) {
                Text("Saved: \(mine.body)").font(.system(size: 13)).foregroundStyle(CampusTheme.secondary)
            }
        }
        .padding(14)
        .background(CampusTheme.card)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func challengeCard(_ challenge: WeeklyChallenge) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(challenge.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(CampusTheme.orange)
            Text(challenge.question).foregroundStyle(CampusTheme.ink)
            ForEach(store.challengeResponses.filter { $0.challengeID == challenge.id }) { response in
                Button { store.vote(responseID: response.id) } label: {
                    HStack {
                        Text(response.body).foregroundStyle(CampusTheme.ink)
                        Spacer()
                        Text("\(response.voterIDs.count)").foregroundStyle(CampusTheme.orange)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background(CampusTheme.card)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// Profile, privacy, notification switches, and sign out.
struct CampusProfileView: View {
    @Environment(CampusStore.self) private var store
    @EnvironmentObject private var session: HuddleSession
    @State private var firstName = ""
    @State private var username = ""
    @State private var bio = ""
    @State private var interests: Set<String> = []
    @State private var nameVisible = true
    @State private var settings = NoticeSettings()
    @State private var imageData: Data?
    @State private var photoItem: PhotosPickerItem?
    @State private var formError: String?
    @State private var saved = false
    @State private var forumToEdit: CampusForum?
    @State private var forumPendingDelete: CampusForum?
    @State private var reportPendingRemoval: ContentReport?
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Profile").font(CampusTheme.screenTitle).foregroundStyle(CampusTheme.ink)
                if let student = store.currentStudent {
                    Text(store.universityName(for: student)).foregroundStyle(CampusTheme.secondary)
                }
                PhotosPicker(selection: $photoItem, matching: .images) {
                    HStack(spacing: 14) {
                        ProfileAvatar(imageData: imageData, name: firstName, size: 84)
                        Text("Change photo")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(CampusTheme.orange)
                            .clipShape(Capsule())
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Change photo")
                TextField("", text: $firstName, prompt: Text("First name").foregroundStyle(CampusTheme.secondary)).beigeField()
                TextField("", text: $username, prompt: Text("Username").foregroundStyle(CampusTheme.secondary))
                    .textInputAutocapitalization(.never)
                    .beigeField()
                TextField("", text: $bio, prompt: Text("Bio").foregroundStyle(CampusTheme.secondary), axis: .vertical)
                    .lineLimit(2...4)
                    .beigeField()
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 110))], spacing: 8) {
                    ForEach(CampusInterests.all, id: \.self) { interest in
                        Button {
                            if interests.contains(interest) { interests.remove(interest) } else { interests.insert(interest) }
                        } label: {
                            Text(interest)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(interests.contains(interest) ? Color.white : CampusTheme.ink)
                                .padding(.vertical, 8)
                                .frame(maxWidth: .infinity)
                                .background(interests.contains(interest) ? CampusTheme.orange : CampusTheme.input)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                Toggle("Show my name inside Huddles", isOn: $nameVisible).tint(CampusTheme.orange)
                Text("Notifications").font(.system(size: 22, weight: .medium, design: .serif))
                Toggle("Comments and replies", isOn: $settings.comments)
                Toggle("Huddle activity", isOn: $settings.huddleActivity)
                Toggle("Daily prompts", isOn: $settings.dailyPrompts)
                Toggle("Invitations", isOn: $settings.invitations)
                Toggle("Community updates", isOn: $settings.communityUpdates)
                Toggle("Quiet-huddle reminders", isOn: $settings.inactivityReminders)
                if let formError { Text(formError).foregroundStyle(CampusTheme.danger) }
                if saved { Text("Saved on this device.").foregroundStyle(CampusTheme.ink) }
                Button("Save") { save() }
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(CampusTheme.orange)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .buttonStyle(.plain)
                membershipLists
                Button("Sign out") {
                    Task { await session.signOut() }
                }
                .foregroundStyle(CampusTheme.ink)
                .buttonStyle(.plain)
                Button("Delete account") { confirmDelete = true }
                    .foregroundStyle(CampusTheme.danger)
                    .buttonStyle(.plain)
            }
            .padding(20)
        }
        .background(CampusTheme.background)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $forumToEdit) { forum in
            EditForumSheet(forum: forum)
        }
        .confirmationDialog(
            "Delete this forum?",
            isPresented: Binding(
                get: { forumPendingDelete != nil },
                set: { if $0 == false { forumPendingDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete forum and posts", role: .destructive) {
                if let forum = forumPendingDelete {
                    do {
                        try store.deleteForum(id: forum.id)
                        forumPendingDelete = nil
                    } catch {
                        formError = error.localizedDescription
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the forum and every post inside it, including posts and comments from other students.")
        }
        .confirmationDialog(
            "Remove this reported post?",
            isPresented: Binding(
                get: { reportPendingRemoval != nil },
                set: { if $0 == false { reportPendingRemoval = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Remove", role: .destructive) {
                if let report = reportPendingRemoval {
                    do {
                        try store.removeReportedContent(reportID: report.id)
                        reportPendingRemoval = nil
                    } catch {
                        formError = error.localizedDescription
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The post or comment comes down. The student who reported it gets a notice.")
        }
        .alert("Delete account", isPresented: $confirmDelete) {
            Button("Delete account", role: .destructive) {
                Task { await session.deleteAccount() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently deletes your account, profile, avatar, and the messages you sent. This cannot be undone.")
        }
        .onAppear(perform: load)
        .onChange(of: settings.dailyPrompts) { _, isOn in
            if isOn { Task { await store.scheduleDailyPromptReminder() } }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                do {
                    if let picked = try await item.loadTransferable(type: PickedPhoto.self) {
                        imageData = picked.data
                        try store.updateProfileImage(picked.data)
                        formError = nil
                    }
                } catch {
                    formError = error.localizedDescription
                }
            }
        }
    }

    private var membershipLists: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Forums you created").font(.system(size: 18, weight: .semibold, design: .serif))
            if store.createdForums().isEmpty {
                Text("Forums you create on Discover show up here.").foregroundStyle(CampusTheme.secondary)
            }
            ForEach(store.createdForums()) { forum in
                VStack(alignment: .leading, spacing: 6) {
                    Text(forum.name).font(.system(size: 18, weight: .semibold, design: .serif))
                    Text(forum.hashtag).font(.system(size: 13)).foregroundStyle(CampusTheme.secondary)
                    Text(forum.summary).foregroundStyle(CampusTheme.ink)
                    HStack(spacing: 16) {
                        Button("Edit") { forumToEdit = forum }.buttonStyle(.plain)
                        Button("Delete") { forumPendingDelete = forum }
                            .foregroundStyle(CampusTheme.danger)
                            .buttonStyle(.plain)
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(CampusTheme.ink)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(CampusTheme.card)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            Text("Reports to review").font(.system(size: 18, weight: .semibold, design: .serif)).padding(.top, 8)
            if store.reportsForMyForums().isEmpty {
                Text("Reports on forums you created show up here.").foregroundStyle(CampusTheme.secondary)
            }
            ForEach(store.reportsForMyForums()) { report in
                VStack(alignment: .leading, spacing: 6) {
                    Text(store.reportPlaceName(report))
                        .font(.system(size: 16, weight: .semibold, design: .serif))
                    Text(report.reason).font(.system(size: 13)).foregroundStyle(CampusTheme.secondary)
                    Text(store.reportExcerpt(report)).foregroundStyle(CampusTheme.ink).lineLimit(3)
                    if report.target == .post || report.target == .comment {
                        Button("Remove reported post") { reportPendingRemoval = report }
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(CampusTheme.danger)
                            .buttonStyle(.plain)
                    } else {
                        Text("Delete the forum above if the whole forum should come down.")
                            .font(.system(size: 13))
                            .foregroundStyle(CampusTheme.secondary)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(CampusTheme.card)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            Text("Joined forums").font(.system(size: 18, weight: .semibold, design: .serif)).padding(.top, 8)
            ForEach(store.joinedForums()) { forum in
                Text("\(forum.name) · \(forum.hashtag)").foregroundStyle(CampusTheme.ink)
            }
            Text("Joined huddles").font(.system(size: 18, weight: .semibold, design: .serif)).padding(.top, 8)
            ForEach(store.joinedHuddles()) { huddle in
                Text(huddle.name).foregroundStyle(CampusTheme.ink)
            }
        }
        .foregroundStyle(CampusTheme.ink)
    }

    private func load() {
        guard let student = store.currentStudent else { return }
        firstName = student.firstName
        username = student.username
        bio = student.bio
        interests = Set(student.interests)
        nameVisible = student.huddleNameVisible
        settings = student.noticeSettings
        imageData = student.profileImageData
    }

    private func save() {
        do {
            try store.updateProfile(
                firstName: firstName,
                username: username,
                bio: bio,
                interests: interests.sorted(),
                imageData: imageData,
                huddleNameVisible: nameVisible,
                settings: settings
            )
            formError = nil
            saved = true
        } catch {
            saved = false
            formError = error.localizedDescription
        }
    }
}

/// Edits a forum the signed-in student created.
struct EditForumSheet: View {
    @Environment(CampusStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var forum: CampusForum

    @State private var name = ""
    @State private var summary = ""
    @State private var category = ""
    @State private var imageData: Data?
    @State private var photoItem: PhotosPickerItem?
    @State private var formError: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Edit forum")
                        .font(CampusTheme.forumTitle)
                        .foregroundStyle(CampusTheme.ink)
                    TextField("", text: $name, prompt: Text("Forum name").foregroundStyle(CampusTheme.secondary)).beigeField()
                    TextField("", text: $summary, prompt: Text("Description").foregroundStyle(CampusTheme.secondary), axis: .vertical)
                        .lineLimit(2...4)
                        .beigeField()
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 110))], spacing: 8) {
                        ForEach(CampusInterests.all, id: \.self) { item in
                            Button { category = item } label: {
                                Text(item)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(category == item ? Color.white : CampusTheme.ink)
                                    .padding(.vertical, 8)
                                    .frame(maxWidth: .infinity)
                                    .background(category == item ? CampusTheme.orange : CampusTheme.input)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Text(imageData == nil ? "+ cover image" : "+ cover ready")
                            .foregroundStyle(CampusTheme.secondary)
                            .beigeField()
                    }
                    .buttonStyle(.plain)
                    if let formError { Text(formError).foregroundStyle(CampusTheme.danger) }
                    Button("Save forum") { save() }
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(CampusTheme.orange)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .buttonStyle(.plain)
                }
                .padding(20)
            }
            .background(CampusTheme.background)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .presentationBackground(CampusTheme.background)
        .onAppear {
            name = forum.name
            summary = forum.summary
            category = forum.category
            imageData = forum.coverImageData
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                do {
                    if let picked = try await item.loadTransferable(type: PickedPhoto.self) {
                        imageData = picked.data
                    }
                } catch {
                    formError = error.localizedDescription
                }
            }
        }
    }

    /// Saves the creator's forum details.
    private func save() {
        do {
            try store.updateForum(id: forum.id, name: name, summary: summary, category: category, imageData: imageData)
            dismiss()
        } catch {
            formError = error.localizedDescription
        }
    }
}
