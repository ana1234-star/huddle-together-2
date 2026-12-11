import PhotosUI
import SwiftUI

/// Home, Discover, Huddles, and Profile.
struct MainTabView: View {
    @EnvironmentObject private var communities: CommunityDirectory
    @StateObject private var tabs = TabRouter()

    var body: some View {
        TabView(selection: $tabs.tab) {
            HomeView()
                .tabItem { Label("Home", systemImage: "house") }
                .tag(AppTab.home)
            DiscoverView()
                .tabItem { Label("Discover", systemImage: "safari") }
                .tag(AppTab.discover)
            HuddlesView()
                .tabItem { Label("Huddles", systemImage: "bubble.left.and.bubble.right") }
                .tag(AppTab.huddles)
            ProfileView()
                .tabItem { Label("Profile", systemImage: "person") }
                .tag(AppTab.profile)
        }
        .tint(HuddleTheme.orange)
        .safeAreaInset(edge: .top, spacing: 0) {
            if tabs.tab != .profile && tabs.tab != .home {
                HStack {
                    Spacer()
                    ProfileCornerButton()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(HuddleTheme.cream)
            }
        }
        .environmentObject(tabs)
        .task { await communities.refresh() }
        .onChange(of: communities.pendingInviteID) { _, huddleID in
            if huddleID != nil {
                tabs.tab = .huddles
            }
        }
    }
}

/// Shows the saved profile, editing, sign-out, and account deletion.
struct ProfileView: View {
    @EnvironmentObject private var session: HuddleSession
    @EnvironmentObject private var communities: CommunityDirectory
    @State private var confirmDelete = false
    @State private var draft = StudentProfile()
    @State private var photoItem: PhotosPickerItem?
    @State private var photoData: Data?
    @State private var showName = true
    @State private var notifyComments = true
    @State private var notifyHuddles = true
    @State private var notifyPrompts = true
    @State private var notifyInvites = true
    @State private var notifyCommunity = true
    @State private var quietReminders = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Profile")
                    .font(HuddleTheme.title)
                if let errorMessage = session.errorMessage {
                    Text(errorMessage)
                        .font(.subheadline)
                        .foregroundStyle(HuddleTheme.orange)
                }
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
                TextField("Username", text: $draft.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .huddleField()
                TextField("First name", text: $draft.firstName)
                    .huddleField()
                TextField("Bio", text: $draft.bio, axis: .vertical)
                    .lineLimit(2...4)
                    .huddleField()
                interestChips
                Text("Here for")
                    .font(.headline)
                goalChips
                Toggle("Show my name inside Huddles", isOn: $showName)
                    .tint(HuddleTheme.orange)
                Text("Notifications")
                    .font(.title3.weight(.semibold))
                preferenceToggle("Comments and replies", isOn: $notifyComments)
                preferenceToggle("Huddle activity", isOn: $notifyHuddles)
                preferenceToggle("Daily prompts", isOn: $notifyPrompts)
                preferenceToggle("Invitations", isOn: $notifyInvites)
                preferenceToggle("Community updates", isOn: $notifyCommunity)
                preferenceToggle("Quiet-huddle reminders", isOn: $quietReminders)
                HuddleButton(title: "Save") {
                    Task { await saveProfile() }
                }
                .disabled(!draft.isUsernameValid || draft.firstName.trimmingCharacters(in: .whitespaces).isEmpty)
                communitySection("Forums you created", names: [])
                communitySection("Reports to review", names: [])
                communitySection("Joined forums", names: communities.joinedForums.map(\.name))
                communitySection("Joined huddles", names: communities.joinedHuddles.map(\.name))
                Button("Sign out") { Task { await session.signOut() } }
                    .foregroundStyle(Color(red: 0.62, green: 0.22, blue: 0.15))
                Button("Delete Account", role: .destructive) { confirmDelete = true }
            }
            .padding(24)
        }
        .huddleScreen()
        .onAppear { loadDraft() }
        .onChange(of: photoItem) { _, item in
            Task { await loadPhoto(item) }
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

    private var interestChips: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 8)], spacing: 8) {
            ForEach(HuddleInterest.all, id: \.self) { option in
                choiceChip(option, selected: draft.interests.contains(option)) {
                    toggle(option, in: &draft.interests)
                }
            }
        }
    }

    private var goalChips: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], spacing: 8) {
            ForEach(ConnectionGoal.all, id: \.self) { option in
                choiceChip(option, selected: draft.goals.contains(option)) {
                    toggle(option, in: &draft.goals)
                }
            }
        }
    }

    /// Loads the saved profile into the form.
    private func loadDraft() {
        draft = session.profile
        guard let accountID = session.accountID else { return }
        let prefs = ProfileExtrasStore.preferences(for: accountID)
        showName = prefs.showName
        notifyComments = prefs.comments
        notifyHuddles = prefs.huddles
        notifyPrompts = prefs.prompts
        notifyInvites = prefs.invites
        notifyCommunity = prefs.community
        quietReminders = prefs.quietReminders
    }

    /// Writes the form back to Supabase and keeps the switches on this device.
    private func saveProfile() async {
        let saved = await session.saveProfile(draft, photoData: photoData)
        guard saved, let accountID = session.accountID else { return }
        ProfileExtrasStore.savePreferences(
            ProfilePreferences(
                showName: showName,
                comments: notifyComments,
                huddles: notifyHuddles,
                prompts: notifyPrompts,
                invites: notifyInvites,
                community: notifyCommunity,
                quietReminders: quietReminders
            ),
            userID: accountID
        )
        photoData = nil
    }

    /// Reads a replacement profile photo.
    /// - Parameter item: The photo picker selection.
    private func loadPhoto(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        do {
            photoData = try await item.loadTransferable(type: Data.self)
        } catch {
            photoData = nil
            session.errorMessage = "That photo could not be opened."
        }
    }

    private func toggle(_ option: String, in selection: inout Set<String>) {
        if selection.contains(option) {
            selection.remove(option)
        } else {
            selection.insert(option)
        }
    }

    private func choiceChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(selected ? HuddleTheme.orange : HuddleTheme.beige)
            .foregroundStyle(selected ? Color.white : HuddleTheme.ink)
            .clipShape(Capsule())
    }

    private func preferenceToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn)
            .tint(Color(red: 0.35, green: 0.72, blue: 0.38))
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

    private func emptyCommunityCopy(_ title: String) -> String {
        switch title {
        case "Forums you created": "Created forums are not listed on this screen yet."
        case "Reports to review": "Reports are saved, and this screen does not list them yet."
        default: "None yet"
        }
    }

    /// Lists communities the student has joined.
    /// - Parameters:
    ///   - title: The section title.
    ///   - names: Community names from Supabase. An empty list is shown as none yet.
    /// - Returns: A titled list.
    private func communitySection(_ title: String, names: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
            Text(names.isEmpty ? emptyCommunityCopy(title) : names.sorted().joined(separator: ", "))
                .foregroundStyle(HuddleTheme.muted)
        }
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
