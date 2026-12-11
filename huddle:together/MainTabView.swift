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
        .environmentObject(tabs)
        .safeAreaInset(edge: .top, spacing: 0) {
            if tabs.tab != .profile {
                HStack {
                    Spacer()
                    ProfileCornerButton()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(HuddleTheme.cream)
            }
        }
        .task { await communities.refresh() }
    }
}

/// Shows the saved profile, editing, sign-out, and account deletion.
struct ProfileView: View {
    @EnvironmentObject private var session: HuddleSession
    @EnvironmentObject private var communities: CommunityDirectory
    @State private var editing = false
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                profilePhoto
                if !session.profile.firstName.isEmpty {
                    Text(session.profile.firstName)
                        .font(HuddleTheme.title)
                }
                Text("@\(session.profile.username)")
                    .foregroundStyle(HuddleTheme.orange)
                if !session.profile.bio.isEmpty {
                    Text(session.profile.bio)
                }
                chipSection("Interests", values: session.profile.interests)
                chipSection("Here for", values: session.profile.goals)
                communitySection("Joined Huddles", names: communities.joinedHuddles.map(\.name))
                communitySection("Joined Forums", names: communities.joinedForums.map(\.name))
                HuddleButton(title: "Edit Profile", filled: false) { editing = true }
                Button("Sign out") { Task { await session.signOut() } }
                    .foregroundStyle(HuddleTheme.muted)
                Button("Delete Account", role: .destructive) { confirmDelete = true }
            }
            .padding(24)
        }
        .huddleScreen()
        .sheet(isPresented: $editing) {
            ProfileEditor()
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
            if let accountID = session.accountID, let image = ProfileExtrasStore.photo(for: accountID) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .foregroundStyle(HuddleTheme.orange)
            }
        }
        .frame(width: 96, height: 96)
        .clipShape(Circle())
    }

    /// Lists one set of saved profile choices.
    /// - Parameters:
    ///   - title: The section title.
    ///   - values: The chosen words.
    /// - Returns: A titled group of chips.
    private func chipSection(_ title: String, values: Set<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
            Text(values.isEmpty ? "None yet" : values.sorted().joined(separator: ", "))
                .foregroundStyle(HuddleTheme.muted)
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
            Text(names.isEmpty ? "None yet" : names.sorted().joined(separator: ", "))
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
