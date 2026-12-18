import SwiftUI

/// The conversation, daily question, and invite link for one joined Huddle.
struct HuddleConversationView: View {
    @EnvironmentObject private var communities: CommunityDirectory
    let huddleID: String
    @State private var messages: [HuddleMessage] = []
    @State private var draft = ""
    @State private var answer = ""
    @State private var today: HuddlePromptResponse?
    @State private var errorMessage: String?
    @State private var showingShare = false
    @State private var reporting = false
    @State private var reportingMessage: HuddleMessage?
    @State private var blockingMessage: HuddleMessage?
    @State private var editingMessage: HuddleMessage?

    private var huddle: CampusHuddle? {
        communities.huddles.first { $0.id == huddleID }
    }

    private var question: String {
        HuddleDailyPrompt.question(for: huddleID)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let huddle {
                    Text(huddle.description)
                        .foregroundStyle(HuddleTheme.muted)
                    Text(huddle.memberLabel)
                        .font(.caption)
                        .foregroundStyle(HuddleTheme.muted)
                }
                promptCard
                HStack {
                    Button("Invite") { showingShare = true }
                        .font(.subheadline.weight(.semibold))
                    Button("Report Huddle") { reporting = true }
                        .font(.subheadline)
                        .foregroundStyle(HuddleTheme.muted)
                }
                HuddleSectionHeader(title: "Conversation", detail: "Only members of this Huddle can see these messages.")
                if messages.isEmpty {
                    HuddleEmptyState(
                        title: "No messages yet",
                        message: "Say hello. This stays with the people who joined."
                    )
                } else {
                    ForEach(messages) { message in
                        messageCard(message)
                    }
                }
                TextField("Write a message", text: $draft, axis: .vertical)
                    .lineLimit(2...5)
                    .huddleField()
                if let errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(HuddleTheme.orange)
                }
                HuddleButton(title: "Send") {
                    Task { await send() }
                }
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(24)
        }
        .huddleScreen()
        .navigationTitle(huddle?.name ?? "Huddle")
        .navigationBarTitleDisplayMode(.inline)
        .task { await reload() }
        .onChange(of: communities.blockRevision) { _, _ in
            Task { await reload() }
        }
        .blockConfirmation(
            isPresented: Binding(
                get: { blockingMessage != nil },
                set: { if !$0 { blockingMessage = nil } }
            ),
            userID: blockingMessage?.authorID,
            subject: "huddle_message:\(blockingMessage?.id.uuidString ?? "")"
        )
        .sheet(isPresented: $showingShare) {
            ActivityShare(text: inviteText)
        }
        .sheet(isPresented: $reporting) {
            ReportSheet(subject: "huddle:\(huddleID)", title: "Report Huddle")
        }
        .sheet(item: $reportingMessage) { message in
            ReportSheet(subject: "huddle_message:\(message.id.uuidString)", title: "Report message")
        }
        .sheet(item: $editingMessage) { message in
            HuddleTextEditor(title: "Edit message", text: message.text) { body in
                await communities.editMessage(id: message.id, text: body)
            } onSaved: {
                Task { await reload() }
            }
        }
    }

    private var inviteText: String {
        let name = huddle?.name ?? "a Huddle"
        return "Join \(name) in Huddle Together.\n\(HuddleInvite.link(for: huddleID))"
    }

    private var promptCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Today's question")
                .font(.caption.weight(.semibold))
                .foregroundStyle(HuddleTheme.orange)
            Text(question)
                .font(.headline)
            if let today {
                Text(today.body)
                Text("Saved. Tomorrow it can show on Home without your name.")
                    .font(.caption)
                    .foregroundStyle(HuddleTheme.muted)
            } else {
                Text("Your answer stays in this Huddle today. Tomorrow it can appear on Home as an anonymous response.")
                    .font(.caption)
                    .foregroundStyle(HuddleTheme.muted)
                TextField("Your answer", text: $answer, axis: .vertical)
                    .lineLimit(2...5)
                    .huddleField()
                HuddleButton(title: "Save answer", filled: false) {
                    Task { await saveAnswer() }
                }
                .disabled(answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HuddleTheme.beige, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func messageCard(_ message: HuddleMessage) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(message.authorName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(HuddleTheme.orange)
                Spacer()
                if message.isMine {
                    Button("Edit") { editingMessage = message }
                    Button("Delete") {
                        Task {
                            if await communities.deleteMessage(id: message.id) {
                                await reload()
                            }
                        }
                    }
                }
                Button("Report") { reportingMessage = message }
                if !message.isMine {
                    Button("Block") { blockingMessage = message }
                }
            }
            .font(.caption.weight(.semibold))
            Text(message.text)
            if let createdAt = message.createdAt {
                Text(createdAt, style: .relative)
                    .font(.caption)
                    .foregroundStyle(HuddleTheme.muted)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HuddleTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func reload() async {
        do {
            messages = try await communities.messages(in: huddleID)
            today = try await communities.todayResponse(huddleID: huddleID)
            errorMessage = nil
        } catch {
            errorMessage = "This conversation could not be loaded."
        }
    }

    private func send() async {
        let saved = await communities.sendMessage(huddleID: huddleID, text: draft)
        if saved {
            draft = ""
            await reload()
        } else {
            errorMessage = "That message could not be sent. Join this Huddle first."
        }
    }

    private func saveAnswer() async {
        let saved = await communities.answerPrompt(huddleID: huddleID, promptText: question, body: answer)
        if saved {
            answer = ""
            await reload()
        } else {
            errorMessage = "That answer could not be saved."
        }
    }
}

/// An anonymous Huddle answer on Home, with like and reply.
struct ReleasedResponseCard: View {
    @EnvironmentObject private var communities: CommunityDirectory
    let response: HuddlePromptResponse
    @State private var showingReplies = false
    @State private var showingMenu = false
    @State private var showingReport = false
    @State private var showingEdit = false
    @State private var confirmDelete = false
    @State private var confirmBlock = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Anonymous Huddle response")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(HuddleTheme.orange)
                Spacer()
                Button {
                    showingMenu = true
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundStyle(HuddleTheme.ink)
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel("Response menu")
            }
            Text(response.huddleName)
                .font(.caption)
                .foregroundStyle(HuddleTheme.muted)
            Text(response.promptText)
                .font(.subheadline.weight(.semibold))
            Text(response.body)
            HStack(spacing: 18) {
                Button {
                    Task { await communities.likeReleased(!response.likedByMe, id: response.id) }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: response.likedByMe ? "heart.fill" : "heart")
                        if response.likeCount > 0 {
                            Text("\(response.likeCount)").font(.caption.weight(.semibold))
                        }
                    }
                }
                .accessibilityLabel(response.likedByMe ? "Unlike" : "Like")
                Button {
                    showingReplies = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "bubble.right")
                        if response.replyCount > 0 {
                            Text("\(response.replyCount)").font(.caption.weight(.semibold))
                        }
                    }
                }
                .accessibilityLabel("Replies")
            }
            .foregroundStyle(response.likedByMe ? HuddleTheme.orange : HuddleTheme.muted)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HuddleTheme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .blockConfirmation(
            isPresented: $confirmBlock,
            userID: response.authorID,
            subject: "huddle_response:\(response.id.uuidString)"
        )
        .confirmationDialog("Response", isPresented: $showingMenu, titleVisibility: .hidden) {
            Button("Report response") { showingReport = true }
            if !response.isMine {
                Button("Block") { confirmBlock = true }
            }
            if response.isMine {
                Button("Edit response") { showingEdit = true }
                Button("Delete response", role: .destructive) { confirmDelete = true }
            }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $showingReplies) {
            PromptRepliesView(response: response)
        }
        .sheet(isPresented: $showingReport) {
            ReportSheet(subject: "huddle_response:\(response.id.uuidString)", title: "Report response")
        }
        .sheet(isPresented: $showingEdit) {
            HuddleTextEditor(title: "Edit response", text: response.body) { body in
                await communities.editReleased(id: response.id, body: body)
            }
        }
        .alert("Delete response", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete response", role: .destructive) {
                Task { await communities.deleteReleased(id: response.id) }
            }
        } message: {
            Text("This removes your anonymous response from Home.")
        }
    }
}

/// Replies on one anonymous Huddle response.
struct PromptRepliesView: View {
    @EnvironmentObject private var communities: CommunityDirectory
    let response: HuddlePromptResponse
    @State private var replies: [HuddlePromptReply] = []
    @State private var draft = ""
    @State private var errorMessage: String?
    @State private var editing: HuddlePromptReply?
    @State private var reportingReply: HuddlePromptReply?
    @State private var blockingReply: HuddlePromptReply?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Replies stay anonymous. You can edit or delete one you wrote.")
                        .font(.caption)
                        .foregroundStyle(HuddleTheme.muted)
                    Text(response.body)
                    if replies.isEmpty {
                        HuddleEmptyState(title: "No replies yet", message: "Start the thread. Nobody's name is shown.")
                    }
                    ForEach(replies) { reply in
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Anonymous student")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(HuddleTheme.orange)
                            Text(reply.body)
                            if reply.isMine {
                                HStack {
                                    Button("Edit") { editing = reply }
                                    Button("Delete") {
                                        Task {
                                            if await communities.deleteReply(id: reply.id) {
                                                await reload()
                                            }
                                        }
                                    }
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(HuddleTheme.muted)
                            } else {
                                Button("Report") { reportingReply = reply }
                                Button("Block") { blockingReply = reply }
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(HuddleTheme.muted)
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(HuddleTheme.beige, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    TextField("Write a reply", text: $draft, axis: .vertical)
                        .lineLimit(2...5)
                        .huddleField()
                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(HuddleTheme.orange)
                    }
                    HuddleButton(title: "Post") {
                        Task { await send() }
                    }
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(24)
            }
            .huddleScreen()
            .navigationTitle("Replies")
            .task { await reload() }
            .onChange(of: communities.blockRevision) { _, _ in
                Task { await reload() }
            }
            .blockConfirmation(
                isPresented: Binding(
                    get: { blockingReply != nil },
                    set: { if !$0 { blockingReply = nil } }
                ),
                userID: blockingReply?.authorID,
                subject: "huddle_reply:\(blockingReply?.id.uuidString ?? "")"
            )
            .sheet(item: $reportingReply) { reply in
                ReportSheet(subject: "huddle_reply:\(reply.id.uuidString)", title: "Report reply")
            }
        }
        .sheet(item: $editing) { reply in
            HuddleTextEditor(title: "Edit reply", text: reply.body) { body in
                await communities.editReply(id: reply.id, body: body)
            } onSaved: {
                Task { await reload() }
            }
        }
    }

    private func reload() async {
        do {
            replies = try await communities.replies(on: response.id)
            errorMessage = nil
        } catch {
            errorMessage = "Replies could not be loaded."
        }
    }

    private func send() async {
        let saved = await communities.addReply(responseID: response.id, body: draft)
        if saved {
            draft = ""
            await reload()
        } else {
            errorMessage = "That reply could not be posted."
        }
    }
}

/// Edits one piece of the student's own writing.
struct HuddleTextEditor: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let text: String
    let save: (String) async -> Bool
    var onSaved: () -> Void = {}
    @State private var draft = ""
    @State private var sending = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                TextField(title, text: $draft, axis: .vertical)
                    .lineLimit(3...8)
                    .huddleField()
                HuddleButton(title: "Save") {
                    sending = true
                    Task {
                        let saved = await save(draft)
                        sending = false
                        if saved {
                            onSaved()
                            dismiss()
                        }
                    }
                }
                .disabled(sending || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Spacer()
            }
            .padding(24)
            .huddleScreen()
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .onAppear { draft = text }
    }
}
