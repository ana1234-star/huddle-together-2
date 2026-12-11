import SwiftUI

/// Shows real activity from Huddles the student has joined.
struct HomeView: View {
    @EnvironmentObject private var session: HuddleSession
    @EnvironmentObject private var communities: CommunityDirectory
    @EnvironmentObject private var tabs: TabRouter
    @State private var openPromptID: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                homeHeader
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
                    title: "Anonymous Huddle responses",
                    detail: "Answers from yesterday and earlier. Names stay off these cards."
                )
                if communities.releasedResponses.isEmpty {
                    HuddleEmptyState(
                        title: "Nothing from yesterday",
                        message: "Answer today's question inside a Huddle. It can show here tomorrow, without your name."
                    )
                } else {
                    ForEach(communities.releasedResponses) { response in
                        ReleasedResponseCard(response: response)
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

    private var homeHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Text("Welcome back.")
                    .font(HuddleTheme.title)
                Spacer()
                homePhoto
                Button {
                    tabs.tab = .profile
                } label: {
                    Image(systemName: "bell")
                        .font(.title3)
                        .foregroundStyle(HuddleTheme.ink)
                }
                .accessibilityLabel("Notification preferences")
            }
            if !session.profile.username.isEmpty {
                Text(session.profile.username)
                    .font(.subheadline)
                    .foregroundStyle(HuddleTheme.muted)
            }
            Text("Posts in forums and huddles stay anonymous on Discover. Names stay inside a huddle when you allow it.")
                .font(.subheadline)
                .foregroundStyle(HuddleTheme.ink)
        }
    }

    private var homePhoto: some View {
        Button {
            tabs.tab = .profile
        } label: {
            Group {
                if let accountID = session.accountID, let image = ProfileExtrasStore.photo(for: accountID) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Image(systemName: "person.crop.circle.fill")
                        .resizable()
                        .foregroundStyle(HuddleTheme.orange)
                }
            }
            .frame(width: 36, height: 36)
            .clipShape(Circle())
        }
        .accessibilityLabel("Open profile")
    }

    @ViewBuilder
    private var starterSection: some View {
        VStack(alignment: .leading, spacing: 12) {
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
