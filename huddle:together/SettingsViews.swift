import SwiftUI

struct SettingsView: View {
    @Binding var data: LocalData

    var body: some View {
        Form {
            Section {
                Text("Demo settings · Preferences are saved only on this device. There are no real accounts, direct messages, notifications, or moderation service yet.")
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
                Text("These choices preview future account controls. All profiles and messages in this prototype are already local and private to this device.")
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
                Text("Demo preferences only. No notifications are scheduled or sent. Quiet hours use the device’s local time.")
                    .font(.caption)
            }
            Section("Safety") {
                NavigationLink("Blocked accounts") { BlockedAccountsView(data: $data) }
                NavigationLink("Report a concern") { ReportConcernView(subject: "General concern", data: $data) }
                NavigationLink("Community guidelines") {
                    ScrollView { GuidelinesView().padding(24) }
                        .navigationTitle("Community guidelines").huddleScreen()
                }
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("Settings").huddleScreen()
    }
}

struct BlockedAccountsView: View {
    @Binding var data: LocalData
    var blockedMembers: [DemoMember] { DemoMember.all.filter { data.blocked.contains($0.id) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                NoteView(text: "Local blocking hides a sample member’s messages and prevents their simulated contributions on this device. It does not contact a server or remove earned community growth.")
                if blockedMembers.isEmpty { Text("No blocked sample accounts.").font(.subheadline) }
                ForEach(blockedMembers) { member in
                    HStack {
                        AvatarView(index: member.avatar, size: 36)
                        Text(member.name)
                        Spacer()
                        Button("Unblock") { data.blocked.remove(member.id) }
                    }.huddleCard()
                }
            }.padding(24)
        }.navigationTitle("Blocked accounts").huddleScreen()
    }
}

struct ReportConcernView: View {
    let subject: String
    @Binding var data: LocalData
    @State private var reason = ""
    @State private var saved = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Report a concern").font(.title2)
                Text(subject).font(.subheadline)
                NoteView(text: "Demo only: this report is saved on this device. It is not sent to a moderator, and no one will review or respond to it.")
                if saved {
                    Label("Saved locally · not submitted", systemImage: "checkmark.circle")
                    Text("You can also block a sample member from their message menu.").font(.subheadline)
                } else {
                    TextField("Describe your concern without personal contact details…", text: $reason, axis: .vertical)
                        .lineLimit(5...10).padding(16)
                        .background(.white, in: RoundedRectangle(cornerRadius: 18))
                        .onChange(of: reason) { _, value in
                            if value.count > 2000 { reason = String(value.prefix(2000)) }
                        }
                    Button {
                        data.reports.append(LocalReport(subject: subject, reason: reason.trimmingCharacters(in: .whitespacesAndNewlines)))
                        saved = true
                    } label: { PrimaryLabel(title: "Save demo report", icon: "flag") }
                        .disabled(reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if !data.reports.isEmpty {
                    Text("Saved demo reports").font(.headline)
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
