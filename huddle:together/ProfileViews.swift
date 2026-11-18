import SwiftUI

struct ProfileView: View {
    @Binding var data: LocalData
    @EnvironmentObject private var session: HuddleSession
    @State private var editing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(spacing: 14) {
                    AvatarView(index: data.profile.avatar ?? 0, size: 90)
                    Text(data.profile.username).font(.title2.bold())
                    Text(data.profile.bio.isEmpty ? "A little mystery, a lot of possibility." : data.profile.bio)
                        .font(.subheadline).multilineTextAlignment(.center).foregroundStyle(HuddleTheme.muted)
                }.frame(maxWidth: .infinity).padding(.vertical, 20)
                VStack(alignment: .leading, spacing: 14) {
                    Text("Your interests").font(.headline)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 120))], alignment: .leading, spacing: 10) {
                        ForEach(data.profile.interests.sorted(), id: \.self) { interest in
                            Text(interest).font(.subheadline).padding(12)
                                .frame(maxWidth: .infinity)
                                .background(HuddleTheme.pale, in: RoundedRectangle(cornerRadius: 14))
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 14) {
                    Text("Here to…").font(.headline)
                    ForEach(data.profile.goals.sorted(), id: \.self) { goal in
                        Label(goal, systemImage: "checkmark.circle.fill").font(.subheadline)
                            .foregroundStyle(HuddleTheme.orange)
                    }
                }
                Button { editing = true } label: { PrimaryLabel(title: "Edit profile", icon: "pencil") }
                NavigationLink { SettingsView(data: $data) } label: {
                    Label("Settings, privacy & safety", systemImage: "gearshape")
                        .font(.subheadline).frame(maxWidth: .infinity, alignment: .leading).huddleCard()
                }
                NoteView(text: "Your profile, huddles, and messages are saved to your account.")
            }.padding(24)
        }
        .navigationTitle("My Profile")
        .sheet(isPresented: $editing, onDismiss: {
            Task { await session.saveProfile() }
        }) {
            EditProfileView(profile: $data.profile)
        }
        .huddleScreen()
    }
}

struct EditProfileView: View {
    @Binding var profile: UserProfile
    @Environment(\.dismiss) private var dismiss
    @State private var draft: UserProfile

    init(profile: Binding<UserProfile>) {
        _profile = profile
        _draft = State(initialValue: profile.wrappedValue)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ProfileFields(profile: $draft)
                    Text("Your interests · choose at least 1").font(.headline)
                    InterestPicker(selection: $draft.interests)
                    Text("Connection goals · choose at least 1").font(.headline)
                    GoalPicker(selection: $draft.goals)
                    Button {
                        draft.username = draft.username.trimmingCharacters(in: .whitespacesAndNewlines)
                        profile = draft
                        dismiss()
                    } label: {
                        PrimaryLabel(title: "Save changes", icon: "checkmark")
                            .opacity(draft.isValid ? 1 : 0.45)
                    }.disabled(!draft.isValid)
                }.padding(24)
            }
            .navigationTitle("Edit profile")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } }
            }
            .huddleScreen()
        }.tint(HuddleTheme.orange)
    }
}
