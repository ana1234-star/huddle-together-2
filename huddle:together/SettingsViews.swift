import SwiftUI

struct SettingsView: View {
    @Binding var data: LocalData
    @EnvironmentObject private var session: HuddleSession
    @State private var confirmDelete = false
    @State private var isDeletingAccount = false

    var body: some View {
        Form {
            Section {
                Text("These choices are saved to your account. Group messages honor who can message you. Quiet hours apply to push notifications.")
                    .font(.caption).foregroundStyle(HuddleTheme.muted)
            }
            Section("Privacy") {
                Picker("Who sees my profile", selection: $data.settings.profileVisibility) {
                    Text("Joined Huddles").tag("Joined Huddles")
                    Text("Only me").tag("Only me")
                }
                Picker("Who can message me", selection: $data.settings.messagesFrom) {
                    Text("Group conversations only").tag("Group conversations only")
                    Text("Nobody").tag("Nobody")
                }
                Text("“Only me” hides your profile from people outside huddles you have joined. “Nobody” refuses new messages.")
                    .font(.caption)
            }
            Section("Notifications") {
                Toggle("Messages and updates", isOn: $data.settings.messageUpdates)
                Toggle("Quiet hours", isOn: $data.settings.quietHours)
                if data.settings.quietHours {
                    Picker("Start", selection: $data.settings.quietStart) {
                        ForEach(0..<24, id: \.self) { hour in Text(String(format: "%02d:00", hour)).tag(hour) }
                    }
                    Picker("End", selection: $data.settings.quietEnd) {
                        ForEach(0..<24, id: \.self) { hour in Text(String(format: "%02d:00", hour)).tag(hour) }
                    }
                }
                Text("A new message sends a notification when this is on and the time is outside quiet hours. Quiet hours use this device’s clock.")
                    .font(.caption)
            }
            Section("Safety") {
                NavigationLink("Blocked accounts") { BlockedAccountsView(data: $data) }
                NavigationLink("Report a concern") { ReportConcernView(subject: "General concern", data: $data) }
                NavigationLink("Community guidelines") {
                    ScrollView { GuidelinesView().padding(24) }
                        .navigationTitle("Community guidelines").huddleScreen()
                }
                if session.role == "moderator" {
                    NavigationLink("Moderator queue") { ModeratorQueueView() }
                }
            }
            Section {
                Button("Sign out", role: .destructive) {
                    Task { await session.signOut() }
                }
                Button("Delete Account", role: .destructive) {
                    confirmDelete = true
                }
                .disabled(isDeletingAccount)
            }
        }
        .alert("Delete Account", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete Account", role: .destructive) {
                isDeletingAccount = true
                Task {
                    await session.deleteAccount()
                    isDeletingAccount = false
                }
            }
        } message: {
            Text("Deleting your account is permanent. Your profile, avatar, and personal details are removed.")
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("Settings").huddleScreen()
        .onChange(of: data.settings) { _, _ in
            Task { await session.persistSettings() }
        }
    }
}

struct BlockedAccountsView: View {
    @Binding var data: LocalData
    @EnvironmentObject private var session: HuddleSession

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                NoteView(text: "Blocking hides that member’s messages and stops them from sending a new message into a huddle you share. Growth already earned stays.")
                if data.blocked.isEmpty { Text("No blocked accounts.").font(.subheadline) }
                ForEach(data.blocked.sorted(), id: \.self) { memberID in
                    HStack {
                        Text(data.blockedNames[memberID] ?? "Member")
                        Spacer()
                        Button("Unblock") { Task { await session.unblock(userID: memberID) } }
                    }.huddleCard()
                }
            }.padding(24)
        }.navigationTitle("Blocked accounts").huddleScreen()
    }
}

struct ReportConcernView: View {
    let subject: String
    @Binding var data: LocalData
    @EnvironmentObject private var session: HuddleSession
    @State private var reason = ""
    @State private var saved = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Report a concern").font(.title2)
                Text(subject).font(.subheadline)
                NoteView(text: "This report is sent to the moderator queue. It does not delete the conversation.")
                if saved {
                    Label("Submitted for review", systemImage: "checkmark.circle")
                    Text("You can also block a member from their message menu.").font(.subheadline)
                } else {
                    TextField("Describe your concern without personal contact details…", text: $reason, axis: .vertical)
                        .lineLimit(5...10).padding(16)
                        .background(.white, in: RoundedRectangle(cornerRadius: 18))
                        .onChange(of: reason) { _, value in
                            if value.count > 2000 { reason = String(value.prefix(2000)) }
                        }
                    Button {
                        let trimmed = reason.trimmingCharacters(in: .whitespacesAndNewlines)
                        Task { saved = await session.submitReport(subject: subject, reason: trimmed) }
                    } label: { PrimaryLabel(title: "Submit report", icon: "flag") }
                        .disabled(reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if !data.reports.isEmpty {
                    Text("Your reports").font(.headline)
                    ForEach(data.reports.reversed()) { report in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(report.subject).font(.subheadline.bold())
                            Text(report.reason).font(.caption)
                            Text(report.date, style: .date).font(.caption2).foregroundStyle(HuddleTheme.muted)
                        }.frame(maxWidth: .infinity, alignment: .leading).huddleCard()
                    }
                }
            }.padding(24)
        }.navigationTitle("Safety").huddleScreen()
    }
}
