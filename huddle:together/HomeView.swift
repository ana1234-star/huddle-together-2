import SwiftUI

/// Shows real activity from Huddles the student has joined.
struct HomeView: View {
    @EnvironmentObject private var session: HuddleSession
    @EnvironmentObject private var communities: CommunityDirectory
    @EnvironmentObject private var tabs: TabRouter
    @State private var openPromptID: String?

    private var greetingName: String {
        session.profile.firstName.isEmpty ? session.profile.username : session.profile.firstName
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Home")
                    .font(HuddleTheme.title)
                Text("Hi \(greetingName). Start with a question from Huddle, or catch up on Huddles you have joined.")
                    .font(HuddleTheme.body)
                    .foregroundStyle(HuddleTheme.muted)
                starterSection
                HuddleSectionHeader(
                    title: "Huddle updates",
                    detail: "Messages from Huddles you belong to."
                )
                if let statusMessage = communities.statusMessage {
                    Text(statusMessage)
                        .font(.subheadline)
                        .foregroundStyle(HuddleTheme.orange)
                }
                if communities.updates.isEmpty {
                    HuddleEmptyState(
                        title: "Nothing here yet",
                        message: "Join a Huddle and the conversation will show up on this feed. Huddle will not add sample posts.",
                        buttonTitle: "Browse Huddles"
                    ) {
                        tabs.tab = .huddles
                    }
                } else {
                    ForEach(communities.updates) { update in
                        updateCard(update)
                    }
                }
                HuddleSectionHeader(
                    title: "Forum posts",
                    detail: "Anonymous posts from forums you have joined."
                )
                if communities.homeForumPosts.isEmpty {
                    HuddleEmptyState(
                        title: "No forum posts yet",
                        message: "Join a forum and the conversation will show here. Huddle does not add sample posts."
                    )
                } else {
                    ForEach(communities.homeForumPosts) { post in
                        ForumPostCard(post: post)
                    }
                }
            }
            .padding(24)
        }
        .huddleScreen()
        .refreshable { await communities.refresh() }
        .sheet(isPresented: promptSheetPresented) {
            if let openPromptID {
                StarterPromptDetail(promptID: openPromptID)
            }
        }
    }

    private var promptSheetPresented: Binding<Bool> {
        Binding(
            get: { openPromptID != nil },
            set: { if !$0 { openPromptID = nil } }
        )
    }

    @ViewBuilder
    private var starterSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HuddleSectionHeader(
                title: "Conversation starters",
                detail: "Written by Huddle. There are no sample replies."
            )
            if communities.prompts.isEmpty {
                HuddleEmptyState(
                    title: communities.promptStatus ?? "No starters right now",
                    message: "Prompts can be updated or hidden in Supabase. Hidden prompts disappear from this list."
                )
            } else {
                ForEach(communities.prompts) { prompt in
                    StarterPromptCard(prompt: prompt) {
                        openPromptID = prompt.id
                    }
                }
            }
        }
    }

    /// One real Huddle message.
    /// - Parameter update: The message loaded from Supabase.
    /// - Returns: A rounded card.
    private func updateCard(_ update: HuddleUpdate) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(update.huddleName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(HuddleTheme.orange)
            Text(update.text)
                .font(HuddleTheme.body)
            HStack {
                if !update.authorName.isEmpty {
                    Text(update.authorName)
                }
                Spacer()
                if let createdAt = update.createdAt {
                    Text(createdAt, style: .relative)
                }
            }
            .font(.caption)
            .foregroundStyle(HuddleTheme.muted)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HuddleTheme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
