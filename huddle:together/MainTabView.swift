import PhotosUI
import SwiftUI

/// Home, Discover, Huddles, and Profile.
struct MainTabView: View {
    @EnvironmentObject private var communities: CommunityDirectory
    @StateObject private var tabs = TabRouter()

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch tabs.tab {
                case .home:
                    HomeView()
                case .discover:
                    DiscoverView()
                case .huddles:
                    HuddlesView()
                case .profile:
                    ProfileView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            HuddleTabBar(tab: $tabs.tab)
        }
        .background(HuddleTheme.cream)
        .environmentObject(tabs)
        .task { await communities.refresh() }
        .onChange(of: communities.pendingInviteID) { _, huddleID in
            if huddleID != nil {
                tabs.tab = .huddles
            }
        }
    }
}

/// The bottom bar from the screen designs. The selected tab sits in a beige capsule.
struct HuddleTabBar: View {
    @Binding var tab: AppTab

    var body: some View {
        HStack(spacing: 0) {
            item(.home, title: "Home", symbol: "house")
            item(.discover, title: "Discover", symbol: "safari")
            item(.huddles, title: "Huddles", symbol: "bubble.left.and.bubble.right")
            item(.profile, title: "Profile", symbol: "person")
        }
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background(HuddleTheme.cream.ignoresSafeArea(edges: .bottom))
    }

    private func item(_ value: AppTab, title: String, symbol: String) -> some View {
        let selected = tab == value
        return Button {
            tab = value
        } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .regular))
                    .frame(width: 58, height: 34)
                    .background(selected ? HuddleTheme.beige : Color.clear, in: Capsule())
                Text(title)
                    .font(.system(size: 11))
            }
            .foregroundStyle(HuddleTheme.ink.opacity(selected ? 1 : 0.45))
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

/// Shows the saved profile, editing, sign-out, and account deletion.
struct ProfileView: View {
    @EnvironmentObject private var session: HuddleSession
    @EnvironmentObject private var communities: CommunityDirectory
    @State private var draft = StudentProfile()
    @State private var photoItem: PhotosPickerItem?
    @State private var photoData: Data?
    @State private var photoError: String?
    @State private var showsName = true
    @State private var notices = HuddleNotificationPrefs()
    @State private var confirmDelete = false
    @State private var showingPrivacy = false
    @State private var status = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Profile")
                    .font(HuddleTheme.title)
                if !draft.firstName.isEmpty {
                    Text(draft.firstName)
                        .font(.title3)
                }
                HStack(spacing: 16) {
                    profilePhoto
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Text("Change photo")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(HuddleTheme.orange)
                            .foregroundStyle(Color.white)
                            .clipShape(Capsule())
                    }
                }
                if let photoError {
                    Text(photoError)
                        .font(.caption)
                        .foregroundStyle(HuddleTheme.orange)
                }
                TextField("Username", text: $draft.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .huddleField()
                TextField("First name", text: $draft.firstName)
                    .huddleField()
                TextField("Bio", text: $draft.bio, axis: .vertical)
                    .lineLimit(2...4)
                    .huddleField()
                chipChoices(interestOptions, selection: $draft.interests)
                Toggle("Show my name inside Huddles", isOn: $showsName)
                    .tint(HuddleTheme.orange)
                Text("Notifications")
                    .font(HuddleTheme.section)
                    .padding(.top, 4)
                Text("These choices stay on this phone. Huddle does not send phone alerts.")
                    .font(.caption)
                    .foregroundStyle(HuddleTheme.muted)
                noticeToggle("Comments and replies", isOn: $notices.comments)
                noticeToggle("Huddle activity", isOn: $notices.huddleActivity)
                noticeToggle("Daily prompts", isOn: $notices.dailyPrompts)
                noticeToggle("Invitations", isOn: $notices.invitations)
                noticeToggle("Community updates", isOn: $notices.community)
                noticeToggle("Quiet-huddle reminders", isOn: $notices.quietReminders)
                HuddleButton(title: "Save") {
                    Task { await save() }
                }
                .disabled(!draft.isUsernameValid || draft.firstName.trimmingCharacters(in: .whitespaces).isEmpty)
                if !status.isEmpty {
                    Text(status)
                        .font(.subheadline)
                        .foregroundStyle(HuddleTheme.orange)
                }
                profileGroup("Forums you created", detail: "Forums you create on Discover show up here.")
                profileGroup("Reports to review", detail: "Reports on forums you created show up here.")
                profileGroup("Joined forums", names: communities.joinedForums.map(\.name))
                profileGroup("Joined huddles", names: communities.joinedHuddles.map(\.name))
                Button("Privacy") { showingPrivacy = true }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(HuddleTheme.ink)
                Button("Sign out") { Task { await session.signOut() } }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color(red: 0.62, green: 0.28, blue: 0.18))
                Button("Delete Account", role: .destructive) { confirmDelete = true }
            }
            .padding(24)
        }
        .huddleScreen()
        .onAppear(perform: loadDraft)
        .onChange(of: photoItem) { _, item in
            Task { await loadPhoto(item) }
        }
        .sheet(isPresented: $showingPrivacy) {
            PrivacyPolicyView()
        }
        .alert("Delete Account", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete Account", role: .destructive) {
                Task { await session.deleteAccount() }
            }
        } message: {
            Text("This permanently deletes your account and the messages you sent. This cannot be undone.")
        }
    }

    private var profilePhoto: some View {
        Group {
            if let photoData, let image = UIImage(data: photoData) {
                Image(uiImage: image).resizable().scaledToFill()
            } else if let accountID = session.accountID, let image = ProfileExtrasStore.photo(for: accountID) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .foregroundStyle(HuddleTheme.orange)
            }
        }
        .frame(width: 72, height: 72)
        .clipShape(Circle())
    }

    /// Interest and goal chips in the profile design.
    /// - Parameters:
    ///   - options: The choices to show.
    ///   - selection: The values currently chosen.
    /// - Returns: Wrapping capsule buttons.
    private var interestOptions: [String] {
        HuddleInterest.all + draft.interests.filter { !HuddleInterest.all.contains($0) }.sorted()
    }

    private func chipChoices(_ options: [String], selection: Binding<Set<String>>) -> some View {
        ChipFlow(spacing: 8) {
            ForEach(options, id: \.self) { option in
                let selected = selection.wrappedValue.contains(option)
                Button(option) {
                    if selected {
                        selection.wrappedValue.remove(option)
                    } else {
                        selection.wrappedValue.insert(option)
                    }
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(selected ? HuddleTheme.orange : HuddleTheme.beige)
                .foregroundStyle(selected ? Color.white : HuddleTheme.ink)
                .clipShape(Capsule())
                .buttonStyle(.plain)
            }
        }
    }

    private func noticeToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn)
            .tint(Color(red: 0.35, green: 0.75, blue: 0.38))
    }

    /// A profile section with real names, or a short empty explanation.
    /// - Parameters:
    ///   - title: The section title.
    ///   - detail: Text used when there are no names.
    ///   - names: Saved community names.
    /// - Returns: The titled section.
    private func profileGroup(_ title: String, detail: String? = nil, names: [String] = []) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(HuddleTheme.section)
            if names.isEmpty, let detail {
                Text(detail)
                    .foregroundStyle(HuddleTheme.muted)
            } else if !names.isEmpty {
                Text(names.sorted().joined(separator: ", "))
                    .foregroundStyle(HuddleTheme.muted)
            }
        }
    }

    private func loadDraft() {
        draft = session.profile
        guard let accountID = session.accountID else { return }
        showsName = ProfileExtrasStore.showsNameInHuddles(for: accountID)
        notices = ProfileExtrasStore.notificationPrefs(for: accountID)
    }

    /// Reads a replacement profile photo.
    /// - Parameter item: The photo picker selection.
    private func loadPhoto(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                photoError = "That photo could not be opened. Try another one."
                return
            }
            photoData = data
            photoError = nil
        } catch {
            photoError = "That photo could not be opened. Try another one."
        }
    }

    private func save() async {
        let saved = await session.saveProfile(draft, photoData: photoData)
        guard saved, let accountID = session.accountID else {
            status = "That profile could not be saved."
            return
        }
        ProfileExtrasStore.setShowsNameInHuddles(showsName, userID: accountID)
        ProfileExtrasStore.saveNotificationPrefs(notices, userID: accountID)
        status = "Saved."
        photoData = nil
    }
}

/// Edits the saved profile and writes it back to Supabase.
struct ProfileEditor: View {
    @EnvironmentObject private var session: HuddleSession
    @Environment(\.dismiss) private var dismiss
    @State private var draft = StudentProfile()
    @State private var photoItem: PhotosPickerItem?
    @State private var photoData: Data?
    @State private var photoError: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Text("Change photo")
                            .font(.headline)
                            .foregroundStyle(HuddleTheme.orange)
                    }
                    if let photoError {
                        Text(photoError)
                            .font(.caption)
                            .foregroundStyle(HuddleTheme.orange)
                    }
                    TextField("First name", text: $draft.firstName)
                        .huddleField()
                    TextField("Username", text: $draft.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .huddleField()
                    TextField("Bio", text: $draft.bio, axis: .vertical)
                        .lineLimit(3...5)
                        .huddleField()
                    Text("Interests")
                        .font(.headline)
                    choiceList(HuddleInterest.all, selection: $draft.interests)
                    Text("Here for")
                        .font(.headline)
                    choiceList(ConnectionGoal.all, selection: $draft.goals)
                    HuddleButton(title: "Save") {
                        Task {
                            let saved = await session.saveProfile(draft, photoData: photoData)
                            if saved { dismiss() }
                        }
                    }
                    .disabled(!draft.isUsernameValid || draft.firstName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .padding(24)
            }
            .huddleScreen()
            .navigationTitle("Edit Profile")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .onAppear { draft = session.profile }
        .onChange(of: photoItem) { _, item in
            Task { await loadPhoto(item) }
        }
    }

    /// Reads a replacement profile photo.
    /// - Parameter item: The photo picker selection.
    private func loadPhoto(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                photoError = "That photo could not be opened. Try another one."
                return
            }
            photoData = data
            photoError = nil
        } catch {
            photoError = "That photo could not be opened. Try another one."
        }
    }

    private func choiceList(_ options: [String], selection: Binding<Set<String>>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(options, id: \.self) { option in
                Button(option) {
                    if selection.wrappedValue.contains(option) {
                        selection.wrappedValue.remove(option)
                    } else {
                        selection.wrappedValue.insert(option)
                    }
                }
                .buttonStyle(.bordered)
                .tint(selection.wrappedValue.contains(option) ? HuddleTheme.orange : HuddleTheme.muted)
            }
        }
    }
}

/// The privacy explanation a student can open from Profile.
struct PrivacyPolicyView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Huddle: Together stores your account email, profile, posts, and photos so the campus features work. Forum posts are shown without your name. Reports are saved and emailed to the Huddle review inbox. If you block someone, their posts are hidden from you and they are not told.")
                    Text("Notification choices stay on this phone. The app does not send phone alerts.")
                    Text("Delete Account removes your account and the messages you sent. Photos you pick stay with your profile until you delete the account or change the photo.")
                }
                .font(HuddleTheme.body)
                .foregroundStyle(HuddleTheme.ink)
                .padding(24)
            }
            .huddleScreen()
            .navigationTitle("Privacy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}
