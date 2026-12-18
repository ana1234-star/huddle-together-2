import SwiftUI

/// Shows one editorial prompt, its real replies, and a box for a new reply.
struct StarterPromptDetail: View {
    @EnvironmentObject private var communities: CommunityDirectory
    @Environment(\.dismiss) private var dismiss
    let promptID: String
    @State private var draft = ""
    @State private var sending = false
    @State private var reportingPrompt = false
    @State private var reportingReply: StarterResponse?
    @State private var blockingReply: StarterResponse?

    private var prompt: StarterPrompt? {
        communities.prompts.first { $0.id == promptID }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let prompt {
                        Text("From Huddle")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(HuddleTheme.beige, in: Capsule())
                        Text(prompt.title)
                            .font(HuddleTheme.title)
                        Text(prompt.body)
                            .font(HuddleTheme.body)
                        Text("\(prompt.category) · \(prompt.hashtag)")
                            .font(.subheadline)
                            .foregroundStyle(HuddleTheme.orange)
                        Text("Replies come from students. Huddle does not add sample replies.")
                            .font(.caption)
                            .foregroundStyle(HuddleTheme.muted)
                        if prompt.responses.isEmpty {
                            HuddleEmptyState(
                                title: "No replies yet",
                                message: "Be the first to answer. Your name will show on your reply."
                            )
                        } else {
                            ForEach(prompt.responses) { response in
                                replyCard(response)
                            }
                        }
                        if communities.promptsAreLocal {
                            Text("You can read these questions now. Replies open after the starter prompts are saved in Supabase.")
                                .font(.subheadline)
                                .foregroundStyle(HuddleTheme.muted)
                        } else {
                            TextField("Write a reply", text: $draft, axis: .vertical)
                                .lineLimit(3...6)
                                .huddleField()
                            if let promptStatus = communities.promptStatus {
                                Text(promptStatus)
                                    .font(.caption)
                                    .foregroundStyle(HuddleTheme.orange)
                            }
                            HuddleButton(title: "Post reply") {
                                sending = true
                                let reply = draft
                                Task {
                                    await communities.respond(promptID: prompt.id, body: reply)
                                    if communities.promptStatus == nil {
                                        draft = ""
                                    }
                                    sending = false
                                }
                            }
                            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || sending)
                        }
                    } else {
                        Text("This prompt is no longer available.")
                    }
                }
                .padding(24)
            }
            .huddleScreen()
            .navigationTitle("Prompt")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Report") { reportingPrompt = true }
                }
            }
            .sheet(isPresented: $reportingPrompt) {
                ReportSheet(subject: "prompt:\(promptID)", title: "Report prompt")
            }
            .sheet(item: $reportingReply) { reply in
                ReportSheet(subject: "prompt_reply:\(reply.id.uuidString)", title: "Report reply")
            }
            .blockConfirmation(
                isPresented: Binding(
                    get: { blockingReply != nil },
                    set: { if !$0 { blockingReply = nil } }
                ),
                userID: blockingReply?.authorID,
                subject: "prompt_reply:\(blockingReply?.id.uuidString ?? "")"
            )
        }
    }

    /// One saved student reply.
    /// - Parameter response: The reply loaded from Supabase.
    /// - Returns: A card with a delete button for the author.
    private func replyCard(_ response: StarterResponse) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(response.authorName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(HuddleTheme.orange)
            Text(response.body)
            if response.isMine {
                Button("Delete reply") {
                    Task { await communities.deleteResponse(id: response.id) }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(HuddleTheme.muted)
            } else {
                Button("Report") { reportingReply = response }
                Button("Block") { blockingReply = response }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(HuddleTheme.muted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HuddleTheme.beige, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
