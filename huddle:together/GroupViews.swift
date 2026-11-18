import SwiftUI

struct HuddleDetailView: View {
    let huddle: Huddle
    @Binding var data: LocalData
    @EnvironmentObject private var session: HuddleSession
    @State private var showChat = false
    var isJoined: Bool { data.joined.contains(huddle.id) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 14) {
                    MascotView(theme: huddle.id, level: (data.growth[huddle.id] ?? GrowthState()).level, size: 78)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(huddle.name).font(.title2)
                        Text("\(data.displayedCount(for: huddle)) of \(huddle.capacity) members · \(isJoined ? "Joined" : "Open")")
                            .font(.caption).foregroundStyle(HuddleTheme.orange)
                    }
                }
                Text(huddle.description).font(.subheadline).foregroundStyle(HuddleTheme.muted)
                InterestTags(interests: huddle.interests)
                MembersView(count: data.displayedCount(for: huddle), people: isJoined ? session.members(for: huddle.id) : [])
                GrowthCard(huddle: huddle, growth: data.growth[huddle.id] ?? GrowthState())
                ChallengePreview(huddle: huddle, data: $data)
                GuidelinesView()
                NavigationLink("Report a concern") { ReportConcernView(subject: huddle.name, data: $data) }
                Text("No approval needed · Leave anytime").font(.caption).foregroundStyle(HuddleTheme.muted)
                    .frame(maxWidth: .infinity)
                Button {
                    Task {
                        if await session.join(huddle) { showChat = true }
                    }
                } label: { PrimaryLabel(title: isJoined ? "Open conversation" : "Agree & join") }
                Text(isJoined ? "You’re part of this huddle." : "Joining means accepting these group guidelines.")
                    .font(.caption2).foregroundStyle(HuddleTheme.muted).frame(maxWidth: .infinity)
            }.padding(24)
        }
        .navigationTitle("Huddle details")
        .navigationDestination(isPresented: $showChat) { ConversationView(huddle: huddle, data: $data) }
        .huddleScreen()
    }
}

struct MembersView: View {
    let count: Int
    let people: [PublicMember]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Members").font(.headline)
            if people.isEmpty {
                Text("\(count) members. Join this huddle to see who is here.")
                    .font(.caption).foregroundStyle(HuddleTheme.muted)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 52))], spacing: 16) {
                    ForEach(people) { person in
                        VStack(spacing: 6) {
                            AvatarView(index: person.avatar, size: 42)
                            Text(person.username).font(.caption2).lineLimit(1)
                            Text(person.id == LocalData.localMemberID ? "You" : "Member")
                                .font(.system(size: 9))
                                .foregroundStyle(person.id == LocalData.localMemberID ? HuddleTheme.orange : HuddleTheme.muted)
                        }
                    }
                }
            }
        }
    }
}

struct GuidelinesView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Group guidelines", systemImage: "checkmark.shield").font(.headline)
            Label("Be respectful. Include everyone.", systemImage: "hands.sparkles")
            Label("No real names, contact info or exact locations.", systemImage: "lock")
            Label("No pressure to meet or move chats.", systemImage: "bubble.left")
            Label("Use creative usernames. Do not share private details.", systemImage: "person")
            Label("Block a member or report a concern from a message menu. A moderator can review reports.", systemImage: "flag")
        }.font(.caption).huddleCard(fill: HuddleTheme.pale)
    }
}

struct MyHuddlesView: View {
    @Binding var data: LocalData
    var joinedGroups: [Huddle] { Huddle.samples.filter { data.joined.contains($0.id) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Smaller circle. Same you.").font(.largeTitle)
                Text("Your groups, all in one cozy place.").font(.subheadline).foregroundStyle(HuddleTheme.muted)
                if joinedGroups.isEmpty {
                    ContentUnavailableView("Your circle starts here", systemImage: "person.3", description: Text("Join a huddle to see it here and open the conversation."))
                    NavigationLink { DiscoverView(data: $data) } label: {
                        PrimaryLabel(title: "Discover huddles")
                    }
                }
                ForEach(joinedGroups) { huddle in HuddleCard(huddle: huddle, data: $data) }
                NoteView(text: "Messages in a huddle are shared with the people who joined it.")
            }.padding(24)
        }.navigationTitle("My Huddles").huddleScreen()
    }
}

struct ConversationView: View {
    let huddle: Huddle
    @Binding var data: LocalData
    @EnvironmentObject private var session: HuddleSession
    @Environment(\.dismiss) private var dismiss
    @State private var message = ""
    @State private var confirmLeave = false
    @State private var replyTo: DemoMessage?
    @State private var feedback = ""
    @State private var memberToBlock: (id: String, name: String)?
    @State private var confirmBlock = false

    var messages: [DemoMessage] {
        let visible = (data.messages[huddle.id] ?? []).filter { !data.blocked.contains($0.authorID ?? "") }
        if data.settings.messagesFrom == "Nobody" {
            return visible.filter(\.isMine)
        }
        return visible
    }
    var trimmedMessage: String { message.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        NoteView(text: "Messages in this huddle are shared with members. New messages are turned off when Settings says nobody can message you.")
                        GrowthCard(huddle: huddle, growth: data.growth[huddle.id] ?? GrowthState(), compact: true)
                        ChallengePreview(huddle: huddle, data: $data)
                        ForEach(messages) { item in
                            ConversationMessageRow(item: item, data: $data, huddle: huddle) {
                                replyTo = item
                            } block: {
                                memberToBlock = (item.authorID ?? item.id.uuidString, item.author)
                                confirmBlock = true
                            }.id(item.id)
                        }
                        if !feedback.isEmpty {
                            Text(feedback).font(.caption).foregroundStyle(HuddleTheme.orange)
                        }
                        Color.clear.frame(height: 1).id("conversation-bottom")
                    }.padding(20)
                }
                .onChange(of: messages.count) { _, _ in
                    withAnimation { proxy.scrollTo("conversation-bottom", anchor: .bottom) }
                }
            }
            if let replyTo {
                HStack {
                    Text("Replying to \(replyTo.author)").font(.caption)
                    Spacer()
                    Button { self.replyTo = nil } label: { Image(systemName: "xmark.circle") }
                        .accessibilityLabel("Cancel reply")
                }.padding(.horizontal, 20).padding(.top, 8)
            }
            HStack(alignment: .bottom, spacing: 12) {
                TextField("Write a message…", text: $message, axis: .vertical)
                    .lineLimit(1...4).padding(13).background(.white, in: RoundedRectangle(cornerRadius: 16))
                    .onChange(of: message) { _, value in
                        if value.count > 2000 { message = String(value.prefix(2000)) }
                    }
                Button {
                    guard !trimmedMessage.isEmpty else { return }
                    let outgoing = trimmedMessage
                    let replyID = replyTo?.id
                    message = ""
                    replyTo = nil
                    Task {
                        let earned = await session.send(outgoing, in: huddle, replyTo: replyID)
                        feedback = earned > 0 ? "Our sprout earned \(earned) growth points."
                            : "Message sent. Short, repeated, or weekly-capped messages earn no extra points."
                    }
                } label: {
                    Image(systemName: "arrow.up").font(.headline).foregroundStyle(.white)
                        .frame(width: 46, height: 46).background(HuddleTheme.orange, in: Circle())
                }
                .disabled(trimmedMessage.isEmpty || !data.joined.contains(huddle.id))
                .opacity(trimmedMessage.isEmpty ? 0.45 : 1)
                .accessibilityLabel("Send message")
            }.padding(20)
        }
        .navigationTitle(huddle.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Leave", role: .destructive) { confirmLeave = true }.font(.caption)
            }
        }
        .confirmationDialog("Leave this huddle?", isPresented: $confirmLeave, titleVisibility: .visible) {
            Button("Leave huddle", role: .destructive) {
                Task {
                    await session.leave(huddle)
                    dismiss()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { Text("The conversation stays. Rejoining never resets growth or reward limits.") }
        .confirmationDialog("Block this member?", isPresented: $confirmBlock, titleVisibility: .visible) {
            Button("Block member", role: .destructive) {
                if let memberToBlock {
                    Task { await session.block(userID: memberToBlock.id, name: memberToBlock.name) }
                    if replyTo?.authorID == memberToBlock.id { replyTo = nil }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Their messages will be hidden, and they cannot send a new message into a huddle you share. Unblock them in Settings.") }
        .huddleScreen()
    }
}

struct ConversationMessageRow: View {
    let item: DemoMessage
    @Binding var data: LocalData
    let huddle: Huddle
    let reply: () -> Void
    let block: () -> Void

    var parent: DemoMessage? {
        (data.messages[huddle.id] ?? []).first { $0.id == item.replyTo && !data.blocked.contains($0.authorID ?? "") }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(item.isMine ? data.profile.username + " · You" : item.author)
                    .font(.caption.bold()).foregroundStyle(HuddleTheme.orange)
                Spacer()
                Menu {
                    Button("Reply", action: reply)
                    NavigationLink("Report a concern") {
                        ReportConcernView(subject: "\(huddle.name) · \(item.author)", data: $data)
                    }
                    if !item.isMine { Button("Block member", role: .destructive, action: block) }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 36, height: 30).contentShape(Rectangle())
                }.accessibilityLabel("Message options for \(item.author)")
            }
            if let parent {
                Text("Reply to \(parent.isMine ? data.profile.username : parent.author): \(parent.text)")
                    .font(.caption).lineLimit(2).foregroundStyle(HuddleTheme.muted)
                    .padding(8).background(HuddleTheme.cream, in: RoundedRectangle(cornerRadius: 8))
            }
            Text(item.text).font(.body).textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .huddleCard()
    }
}
